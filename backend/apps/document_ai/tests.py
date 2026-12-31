import io
import sys
import tempfile
from pathlib import Path
from unittest.mock import MagicMock, Mock, patch

import numpy
from django.contrib.auth import get_user_model
from django.core.files.uploadedfile import SimpleUploadedFile
from django.db import connection
from django.test import TestCase, override_settings
from kombu.exceptions import OperationalError
from PIL import Image, ImageDraw, ImageFilter
from rest_framework.test import APIClient

from api.models import Customer
from .background import _process_scan
from services.paddleocr_service import PaddleOCRService
from .views import _reviewed_field_errors
from .models import DocumentScan
from .throttles import DocumentAIUserThrottle


class DocumentAIEndpointTests(TestCase):
    @classmethod
    def setUpClass(cls):
        cls._created_customer_table = (
            Customer._meta.db_table
            not in connection.introspection.table_names()
        )
        if cls._created_customer_table:
            with connection.schema_editor() as schema_editor:
                schema_editor.create_model(Customer)
        super().setUpClass()

    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        if cls._created_customer_table:
            with connection.schema_editor() as schema_editor:
                schema_editor.delete_model(Customer)

    def setUp(self):
        self.client = APIClient()
        self.staff = get_user_model().objects.create_user(
            username='document-manager',
            password='test-password',
            is_staff=True,
        )
        self.client.force_authenticate(self.staff)
        self.storage = tempfile.TemporaryDirectory()
        self.addCleanup(self.storage.cleanup)
        self.storage_settings = override_settings(
            AI_DOCUMENT_STORAGE_ROOT=self.storage.name,
        )
        self.storage_settings.enable()
        self.addCleanup(self.storage_settings.disable)

    @staticmethod
    def _sample_png():
        buffer = io.BytesIO()
        Image.new('RGB', (32, 24), color='white').save(buffer, format='PNG')
        return buffer.getvalue()

    @staticmethod
    def _ocr_result(confidence=0.94):
        return {
            'text': 'Acme Systems\nRavi Kumar\n9876543210',
            'lines': [
                {'text': 'Acme Systems', 'confidence': confidence, 'page': 1},
                {'text': 'Ravi Kumar', 'confidence': confidence, 'page': 1},
                {'text': '9876543210', 'confidence': confidence, 'page': 1},
            ],
            'average_confidence': confidence,
        }

    @staticmethod
    def _extracted_card():
        return {
            'company_name': 'Acme Systems',
            'contact_person': 'Ravi Kumar',
            'job_title': None,
            'phone': '9876543210',
            'whatsapp': None,
            'email': None,
            'website': None,
            'address': None,
            'city': None,
        }

    def _scan(self, image=None, content_type='image/png'):
        upload = SimpleUploadedFile(
            'visiting-card.png',
            image if image is not None else self._sample_png(),
            content_type=content_type,
        )
        return self.client.post(
            '/api/document-ai/scan/',
            {
                'document_type': 'visiting_card',
                'file': upload,
                'process_async': False,
            },
            format='multipart',
        )

    def test_visiting_card_returns_draft_without_saving_customer(self):
        with (
            patch(
                'apps.document_ai.processing.paddleocr_service.process_file',
                return_value=self._ocr_result(),
            ),
            patch(
                'apps.document_ai.processing.grok_service.extract_json',
                return_value={'ok': True, 'data': self._extracted_card()},
            ),
            patch('apps.document_ai.views.CustomerSerializer.create') as create_customer,
        ):
            response = self._scan()

        self.assertEqual(response.status_code, 201)
        scan_record = DocumentScan.objects.get(pk=response.data['scan_id'])
        self.assertEqual(scan_record.status, 'draft')
        self.assertEqual(response.data['data']['company_name'], 'Acme Systems')
        self.assertEqual(response.data['low_confidence_fields'], [])
        create_customer.assert_not_called()

    def test_labeled_phone_is_recovered_when_extractor_omits_it(self):
        ocr_result = self._ocr_result()
        ocr_result['lines'][-1]['text'] = 'Phone: 9876543210'
        ocr_result['text'] = 'Acme Systems\nRavi Kumar\nPhone: 9876543210'
        extracted = self._extracted_card()
        extracted['phone'] = None

        with (
            patch(
                'apps.document_ai.processing.paddleocr_service.process_file',
                return_value=ocr_result,
            ),
            patch(
                'apps.document_ai.processing.grok_service.extract_json',
                return_value={'ok': True, 'data': extracted},
            ),
        ):
            response = self._scan()

        self.assertEqual(response.status_code, 201)
        self.assertEqual(response.data['data']['phone'], '9876543210')

    def test_suspicious_email_is_flagged_without_modifying_it(self):
        extracted = self._extracted_card()
        extracted['email'] = 'person@example.con'

        with (
            patch(
                'apps.document_ai.processing.paddleocr_service.process_file',
                return_value=self._ocr_result(),
            ),
            patch(
                'apps.document_ai.processing.grok_service.extract_json',
                return_value={'ok': True, 'data': extracted},
            ),
        ):
            response = self._scan()

        self.assertEqual(response.status_code, 201)
        self.assertEqual(response.data['data']['email'], 'person@example.con')
        self.assertIn('email', response.data['field_warnings'])
        self.assertIn('No correction was applied', response.data['field_warnings']['email'])

    def test_async_scan_queues_and_status_is_owner_scoped(self):
        upload = SimpleUploadedFile(
            'visiting-card.png',
            self._sample_png(),
            content_type='image/png',
        )
        with patch('apps.automation.tasks.process_document_scan.delay') as enqueue:
            response = self.client.post(
                '/api/document-ai/scan/',
                {'document_type': 'visiting_card', 'file': upload},
                format='multipart',
            )

        self.assertEqual(response.status_code, 202)
        scan_record = DocumentScan.objects.get(pk=response.data['scan_id'])
        self.assertEqual(scan_record.status, 'scanning')
        self.assertTrue(scan_record.source_file)
        enqueue.assert_called_once_with(scan_record.pk)

        status_response = self.client.get(response.data['poll_url'])
        self.assertEqual(status_response.status_code, 200)
        self.assertEqual(status_response.data['status'], 'scanning')

        other = get_user_model().objects.create_user(
            username='other-document-manager',
            password='test-password',
            is_staff=True,
        )
        self.client.force_authenticate(other)
        self.assertEqual(
            self.client.get(response.data['poll_url']).status_code,
            404,
        )

    def test_async_scan_falls_back_to_local_worker_when_queue_is_unavailable(self):
        upload = SimpleUploadedFile(
            'visiting-card.png',
            self._sample_png(),
            content_type='image/png',
        )
        with (
            patch(
                'apps.automation.tasks.process_document_scan.delay',
                side_effect=OperationalError('queue down'),
            ),
            patch('apps.document_ai.views.enqueue_local_scan') as enqueue_local,
        ):
            response = self.client.post(
                '/api/document-ai/scan/',
                {
                    'document_type': 'visiting_card',
                    'file': upload,
                    'process_async': True,
                },
                format='multipart',
            )

        self.assertEqual(response.status_code, 202)
        scan_record = DocumentScan.objects.get(pk=response.data['scan_id'])
        self.assertEqual(scan_record.status, 'scanning')
        enqueue_local.assert_called_once_with(
            scan_record.pk,
            Path(scan_record.source_file),
        )

    def test_local_worker_processes_draft_and_removes_temporary_file(self):
        source_path = Path(self.storage.name) / 'queued-scan.png'
        source_path.write_bytes(self._sample_png())
        scan_record = DocumentScan.objects.create(
            user=self.staff,
            document_type='visiting_card',
            status='scanning',
            source_file=str(source_path),
        )

        def finish_scan(record):
            record.status = 'draft'
            record.extracted_json = self._extracted_card()
            record.save(update_fields=['status', 'extracted_json', 'updated_at'])

        with (
            patch('apps.document_ai.background.close_old_connections'),
            patch(
                'apps.document_ai.background.process_scan_record',
                side_effect=finish_scan,
            ),
        ):
            _process_scan(scan_record.pk, source_path)

        scan_record.refresh_from_db()
        self.assertEqual(scan_record.status, 'draft')
        self.assertEqual(scan_record.extracted_json['company_name'], 'Acme Systems')
        self.assertEqual(scan_record.source_file, '')
        self.assertFalse(source_path.exists())

    def test_polled_draft_includes_confidence_for_fields_and_ocr_lines(self):
        extracted = self._extracted_card()
        extracted['email'] = 'person@example.con'
        scan_record = DocumentScan.objects.create(
            user=self.staff,
            document_type='visiting_card',
            status='draft',
            raw_text='Acme Systems\nRavi Kumar',
            extracted_json=extracted,
            ocr_lines=[
                {'text': 'Acme Systems', 'confidence': 0.3, 'low_confidence': True},
                {'text': 'Ravi Kumar', 'confidence': 0.95, 'low_confidence': False},
            ],
            average_confidence=0.625,
        )

        response = self.client.get(
            f'/api/document-ai/scan/{scan_record.pk}/',
        )

        self.assertEqual(response.status_code, 200)
        self.assertIn('company_name', response.data['low_confidence_fields'])
        self.assertTrue(response.data['ocr']['lines'][0]['low_confidence'])
        self.assertFalse(response.data['ocr']['lines'][1]['low_confidence'])
        self.assertIn('email', response.data['field_warnings'])

    def test_low_confidence_fields_are_flagged(self):
        with (
            patch(
                'apps.document_ai.processing.paddleocr_service.process_file',
                return_value=self._ocr_result(confidence=0.35),
            ),
            patch(
                'apps.document_ai.processing.grok_service.extract_json',
                return_value={'ok': True, 'data': self._extracted_card()},
            ),
        ):
            response = self._scan()

        self.assertEqual(response.status_code, 201)
        self.assertIn('company_name', response.data['low_confidence_fields'])
        self.assertIn('blurry_or_low_quality_image', response.data['warnings'])
        self.assertTrue(response.data['ocr']['lines'][0]['low_confidence'])

    def test_bad_extension_and_mime_mismatch_are_rejected(self):
        invalid = SimpleUploadedFile('card.txt', b'not an image', content_type='text/plain')
        response = self.client.post(
            '/api/document-ai/scan/',
            {'document_type': 'visiting_card', 'file': invalid},
            format='multipart',
        )
        self.assertEqual(response.status_code, 400)
        self.assertIn('JPG, JPEG, PNG, or PDF', str(response.data))

        mismatch = self._scan(content_type='image/jpeg')
        self.assertEqual(mismatch.status_code, 400)
        self.assertIn('MIME type', str(mismatch.data))

    def test_image_bytes_must_match_declared_format(self):
        response = self._scan(image=b'not a png image')
        self.assertEqual(response.status_code, 400)
        self.assertIn('invalid or damaged', str(response.data))

    def test_oversized_upload_is_rejected(self):
        image = SimpleUploadedFile(
            'large.png',
            self._sample_png(),
            content_type='image/png',
        )
        with override_settings(AI_DOCUMENT_MAX_UPLOAD_BYTES=1):
            response = self.client.post(
                '/api/document-ai/scan/',
                {'document_type': 'visiting_card', 'file': image},
                format='multipart',
            )
        self.assertEqual(response.status_code, 400)
        self.assertIn('too large', str(response.data))

    def test_id_document_sensitive_data_is_redacted_from_ai_storage_and_response(self):
        upload = SimpleUploadedFile(
            'id-card.png',
            self._sample_png(),
            content_type='image/png',
        )
        ocr = {
            'text': 'Ravi Kumar\nAadhaar: 1234 5678 9012\nPAN: ABCDE1234F',
            'lines': [
                {'text': 'Ravi Kumar', 'confidence': 0.94, 'page': 1},
                {'text': 'Aadhaar: 1234 5678 9012', 'confidence': 0.94, 'page': 1},
                {'text': 'PAN: ABCDE1234F', 'confidence': 0.94, 'page': 1},
            ],
            'average_confidence': 0.94,
        }
        extracted = {
            'document_type': 'Aadhaar',
            'full_name': 'Ravi Kumar',
            'id_number': '123456789012',
            'date_of_birth': None,
            'address': None,
            'expiry_date': None,
        }
        with (
            patch(
                'apps.document_ai.processing.paddleocr_service.process_file',
                return_value=ocr,
            ),
            patch(
                'apps.document_ai.processing.grok_service.extract_json',
                return_value={'ok': True, 'data': extracted},
            ) as extract_json,
        ):
            response = self.client.post(
                '/api/document-ai/scan/',
                {
                    'document_type': 'id_document',
                    'file': upload,
                    'process_async': False,
                },
                format='multipart',
            )

        self.assertEqual(response.status_code, 201)
        ai_text = extract_json.call_args.args[2]
        self.assertNotIn('123456789012', ai_text)
        self.assertNotIn('ABCDE1234F', ai_text)
        self.assertNotIn('123456789012', str(response.data))
        self.assertNotIn('ABCDE1234F', str(response.data))
        scan_record = DocumentScan.objects.get(pk=response.data['scan_id'])
        self.assertNotIn('123456789012', scan_record.raw_text)
        self.assertNotIn('ABCDE1234F', scan_record.raw_text)
        self.assertNotIn('id_number', scan_record.extracted_json)
        self.assertNotIn(
            '123456789012',
            ''.join(
                line.get('text', '')
                for line in scan_record.ocr_lines
            ),
        )

    def test_empty_ocr_result_returns_clear_error(self):
        with patch(
            'apps.document_ai.processing.paddleocr_service.process_file',
            return_value={
                'text': '',
                'lines': [],
                'average_confidence': 0.0,
            },
        ):
            response = self._scan()

        self.assertEqual(response.status_code, 422)
        self.assertEqual(response.data['code'], 'document_processing_failed')
        self.assertEqual(DocumentScan.objects.get().status, 'failed')

    def test_confirm_saves_only_reviewed_customer_data(self):
        scan_record = DocumentScan.objects.create(
            user=self.staff,
            document_type='visiting_card',
            status='draft',
            raw_text='Acme Systems Ravi Kumar',
            extracted_json=self._extracted_card(),
        )
        reviewed = self._extracted_card()
        reviewed['company_name'] = 'Reviewed Company'
        created_customer = Customer(id=345, company_name='Reviewed Company')

        with patch(
            'apps.document_ai.views.CustomerSerializer.create',
            return_value=created_customer,
        ) as create_customer:
            response = self.client.post(
                '/api/document-ai/confirm/',
                {
                    'scan_id': scan_record.pk,
                    'target': 'customer',
                    'reviewed_data': reviewed,
                },
                format='json',
            )

        self.assertEqual(response.status_code, 201)
        self.assertEqual(response.data['record_id'], 345)
        self.assertEqual(
            DocumentScan.objects.get(pk=scan_record.pk).status,
            'confirmed',
        )
        self.assertEqual(create_customer.call_args.args[0]['company_name'], 'Reviewed Company')

    def test_confirm_rejects_invalid_contact_and_date_fields(self):
        scan_record = DocumentScan.objects.create(
            user=self.staff,
            document_type='visiting_card',
            status='draft',
            extracted_json=self._extracted_card(),
        )
        reviewed = self._extracted_card()
        reviewed.update({
            'email': 'not-an-email',
            'phone': '123',
            'invoice_date': '31/12/2025',
        })

        with patch('apps.document_ai.views.CustomerSerializer.create') as create_customer:
            response = self.client.post(
                '/api/document-ai/confirm/',
                {
                    'scan_id': scan_record.pk,
                    'target': 'customer',
                    'reviewed_data': reviewed,
                },
                format='json',
            )

        self.assertEqual(response.status_code, 400)
        self.assertEqual(
            set(response.data['field_errors']),
            {'email', 'phone', 'invoice_date'},
        )
        create_customer.assert_not_called()
        self.assertEqual(
            DocumentScan.objects.get(pk=scan_record.pk).status,
            'draft',
        )

    def test_non_staff_user_cannot_scan(self):
        regular_user = get_user_model().objects.create_user(
            username='document-viewer',
            password='test-password',
        )
        self.client.force_authenticate(regular_user)
        with patch.object(
            DocumentAIUserThrottle,
            'THROTTLE_RATES',
            {'ai_assistant': '100/min'},
        ):
            response = self._scan()
        self.assertEqual(response.status_code, 403)


class PaddleOCRServiceTests(TestCase):
    def test_engine_is_initialized_once_with_constrained_cpu_settings(self):
        service = PaddleOCRService()
        engine = object()
        constructor = Mock(return_value=engine)
        paddleocr_module = Mock(PaddleOCR=constructor)
        with patch.dict(sys.modules, {'paddleocr': paddleocr_module}):
            with patch('services.paddleocr_service.settings.PADDLE_OCR_LANG', 'en'):
                with patch('services.paddleocr_service.settings.PADDLE_OCR_VERSION', 'PP-OCRv4'):
                    with patch('services.paddleocr_service.settings.PADDLE_OCR_CPU_THREADS', 2):
                        self.assertIs(service._get_engine(), engine)
                        self.assertIs(service._get_engine(), engine)

        constructor.assert_called_once_with(
            lang='en',
            ocr_version='PP-OCRv4',
            device='cpu',
            enable_mkldnn=False,
            cpu_threads=2,
            use_doc_orientation_classify=False,
            use_doc_unwarping=False,
            use_textline_orientation=False,
        )

    def test_normalizes_paddleocr_structured_text_and_confidence(self):
        result = PaddleOCRService._normalize_prediction({
            'res': {
                'rec_texts': ['Company Name', 'Phone'],
                'rec_scores': [0.98, 0.81],
            },
        })

        self.assertEqual(result, [
            {'text': 'Company Name', 'confidence': 0.98},
            {'text': 'Phone', 'confidence': 0.81},
        ])

    def test_pdf_pages_are_rendered_and_text_lines_keep_page_numbers(self):
        bitmap = Mock()
        bitmap.to_pil.return_value = Image.new('RGB', (16, 16), color='white')
        page = Mock()
        page.render.return_value = bitmap
        document = MagicMock()
        document.__len__.return_value = 1
        document.__getitem__.return_value = page
        service = PaddleOCRService()
        service._process_image = Mock(return_value=[
            {'text': 'Invoice 1001', 'confidence': 0.91},
        ])

        with patch('pypdfium2.PdfDocument', return_value=document):
            with override_settings(AI_DOCUMENT_MAX_PDF_PAGES=2):
                result = service.process_file('sample.pdf')

        self.assertEqual(result['text'], 'Invoice 1001')
        self.assertEqual(result['lines'][0]['page'], 1)
        self.assertEqual(result['average_confidence'], 0.91)
        page.render.assert_called_once_with(scale=3)
        bitmap.close.assert_called_once()
        page.close.assert_called_once()
        document.close.assert_called_once()

    def test_exif_orientation_is_applied_and_small_image_is_flagged(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            image_path = Path(temporary_directory) / 'rotated.jpg'
            image = Image.new('RGB', (32, 16), color='white')
            exif = Image.Exif()
            exif[274] = 6
            image.save(image_path, exif=exif)

            service = PaddleOCRService()
            service._process_image = Mock(return_value=[])
            result = service.process_file(image_path)

        recognized_image = service._process_image.call_args.args[0]
        self.assertEqual(recognized_image.shape[:2], (32, 16))
        self.assertIn('image_too_small', result['quality_warnings'])

    def test_dark_and_blurry_images_receive_quality_warnings(self):
        warnings = PaddleOCRService._image_quality_warnings(
            Image.new('RGB', (480, 480), color='black')
        )

        self.assertIn('image_too_dark', warnings)
        self.assertIn('image_blurry', warnings)
        self.assertNotIn('image_too_small', warnings)

    def test_blurred_text_image_receives_quality_warning(self):
        image = Image.new('RGB', (480, 480), color='white')
        draw = ImageDraw.Draw(image)
        for x in range(20, 460, 12):
            draw.line((x, 20, x, 460), fill='black', width=2)
        blurred = image.filter(ImageFilter.GaussianBlur(radius=2))

        warnings = PaddleOCRService._image_quality_warnings(blurred)

        self.assertIn('image_blurry', warnings)

    def test_small_images_are_upscaled_and_sharpened_before_ocr(self):
        service = PaddleOCRService()
        service._recognize = Mock(return_value=[
            {'text': 'Sample text', 'confidence': 0.95},
        ])

        service._recognize_tiled(numpy.zeros((450, 900, 3), dtype='uint8'))

        processed_image = service._recognize.call_args.args[0]
        self.assertEqual(processed_image.shape[:2], (900, 1800))

    def test_large_images_are_processed_in_overlapping_tiles(self):
        service = PaddleOCRService()
        service._recognize = Mock(return_value=[
            {'text': 'Company', 'confidence': 0.9},
        ])

        lines = service._recognize_tiled(numpy.zeros((2200, 2200, 3), dtype='uint8'))

        self.assertEqual(service._recognize.call_count, 4)
        self.assertEqual(lines, [{'text': 'Company', 'confidence': 0.9}])

    def test_low_confidence_image_retries_rotations_and_selects_best_text(self):
        service = PaddleOCRService()
        service._recognize_tiled = Mock(side_effect=[
            [{'text': 'x', 'confidence': 0.2}],
            [{'text': 'Acme Company 123456', 'confidence': 0.9}],
            [],
            [],
        ])

        lines = service._process_image(numpy.zeros((32, 16, 3), dtype='uint8'))

        self.assertEqual(lines[0]['text'], 'Acme Company 123456')
        self.assertEqual(service._recognize_tiled.call_count, 4)


class ReviewedFieldValidationTests(TestCase):
    def test_field_validation_rejects_invalid_values_without_normalizing(self):
        errors = _reviewed_field_errors({
            'email': 'user @example.com',
            'phone': '(123) 456-7890',
            'date_of_birth': '31/12/2025',
            'skills': [{'name': 'Dart', 'level': 'Excellent'}],
        })

        self.assertEqual(
            errors,
            {
                'email': 'Enter a valid email address.',
                'date_of_birth': (
                    'Enter a valid date in YYYY-MM-DD format; dates are not auto-corrected.'
                ),
            },
        )

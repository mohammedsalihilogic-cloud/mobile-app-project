import logging
import logging
import re
import tempfile
from datetime import date
from pathlib import Path

from django.conf import settings
from django.core.exceptions import ValidationError as DjangoValidationError
from django.core.validators import EmailValidator
from django.db import transaction
from django.shortcuts import get_object_or_404
from django.utils import timezone
from kombu.exceptions import OperationalError
from PIL import Image, UnidentifiedImageError
from rest_framework import status
from rest_framework.decorators import (
    api_view,
    parser_classes,
    permission_classes,
    throttle_classes,
)
from rest_framework.parsers import FormParser, MultiPartParser
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from api.secure_fields import redact_sensitive_text

from api.serializers import CustomerSerializer, EmployeeSerializer, InternSerializer
from services.ai_provider import AIProviderUnavailable
from services.paddleocr_service import OCRProcessingError, OCRUnavailable

from .background import enqueue_local_scan
from .models import DocumentScan
from .processing import (
    PermanentDocumentError,
    _field_confidences,
    _field_warnings,
    process_scan_record,
)
from .serializers import ConfirmInputSerializer, ScanInputSerializer
from .permissions import IsDocumentAIStaffMember
from .throttles import DocumentAIUserThrottle


class UnsupportedDocumentFile(ValueError):
    pass


logger = logging.getLogger(__name__)


CUSTOMER_MAPS = {
    'visiting_card': {
        'company_name': 'company_name',
        'contact_person': 'contact_person',
        'phone': 'phone',
        'whatsapp': 'whatsapp',
        'email': 'email',
        'address': 'address',
        'city': 'city',
    },
    'invoice': {
        'company_name': 'customer_name',
        'gst_number': 'customer_gst_number',
        'purchase_date': 'invoice_date',
        'purchase_amount': 'total',
    },
}


def _validate_file_content(upload, extension):
    upload.seek(0)
    header = upload.read(1024)
    upload.seek(0)
    if extension == '.pdf':
        if b'%PDF-' not in header:
            raise UnsupportedDocumentFile('File content is not a valid PDF.')
        return
    try:
        with Image.open(upload) as image:
            expected_format = 'JPEG' if extension in ('.jpg', '.jpeg') else 'PNG'
            if image.format != expected_format:
                raise UnsupportedDocumentFile(
                    'File content does not match its image extension.'
                )
            image.verify()
    except (UnidentifiedImageError, Image.DecompressionBombError, OSError) as exc:
        raise UnsupportedDocumentFile('The uploaded image is invalid or damaged.') from exc
    finally:
        upload.seek(0)


def _store_upload_temporarily(upload, extension):
    root = Path(settings.AI_DOCUMENT_STORAGE_ROOT)
    if not root.is_absolute():
        root = Path(settings.BASE_DIR) / root
    root = root.resolve()
    root.mkdir(mode=0o700, parents=True, exist_ok=True)
    stored_path = None
    try:
        with tempfile.NamedTemporaryFile(
            mode='wb',
            prefix='scan-',
            suffix=extension,
            dir=root,
            delete=False,
        ) as stored:
            stored_path = Path(stored.name)
            for chunk in upload.chunks():
                stored.write(chunk)
    except OSError:
        if stored_path is not None:
            try:
                stored_path.unlink()
            except FileNotFoundError:
                pass
        raise
    return stored_path


def _mark_failed(scan_record, detail):
    scan_record.status = 'failed'
    scan_record.error_message = detail[:2000]
    scan_record.source_file = ''
    scan_record.save(update_fields=[
        'status', 'error_message', 'source_file', 'updated_at',
    ])


@api_view(['POST'])
@permission_classes([IsAuthenticated, IsDocumentAIStaffMember])
@throttle_classes([DocumentAIUserThrottle])
@parser_classes([MultiPartParser, FormParser])
def scan(request):
    serializer = ScanInputSerializer(
        data=request.data,
        context={'max_upload_bytes': settings.AI_DOCUMENT_MAX_UPLOAD_BYTES},
    )
    if not serializer.is_valid():
        return Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)
    upload = serializer.validated_data['file']
    document_type = serializer.validated_data['document_type']
    process_async = serializer.validated_data['process_async']
    extension = Path(upload.name).suffix.lower()
    temporary_path = None
    queued = False
    try:
        _validate_file_content(upload, extension)
        temporary_path = _store_upload_temporarily(upload, extension)
    except UnsupportedDocumentFile as exc:
        return Response({'detail': str(exc)}, status=status.HTTP_400_BAD_REQUEST)
    except OSError:
        return Response(
            {'detail': 'The private document storage is unavailable.',
             'code': 'document_storage_unavailable'},
            status=status.HTTP_503_SERVICE_UNAVAILABLE,
        )

    try:
        scan_record = DocumentScan.objects.create(
            user=request.user,
            document_type=document_type,
            status='scanning',
            source_file=str(temporary_path),
        )
        if process_async:
            from apps.automation.tasks import process_document_scan

            try:
                process_document_scan.delay(scan_record.pk)
            except OperationalError:
                logger.warning(
                    'Background queue unavailable; using local scan worker for scan %s.',
                    scan_record.pk,
                )
                try:
                    enqueue_local_scan(scan_record.pk, temporary_path)
                except RuntimeError:
                    _mark_failed(scan_record, 'The local document worker is unavailable.')
                    return Response(
                        {
                            'detail': 'The document worker is unavailable. Retry the scan.',
                            'code': 'document_worker_unavailable',
                        },
                        status=status.HTTP_503_SERVICE_UNAVAILABLE,
                    )
            queued = True
            return Response({
                'scan_id': scan_record.pk,
                'status': scan_record.status,
                'document_type': scan_record.document_type,
                'poll_url': f'/api/document-ai/scan/{scan_record.pk}/',
            }, status=status.HTTP_202_ACCEPTED)

        try:
            result = process_scan_record(scan_record)
        except PermanentDocumentError as exc:
            _mark_failed(scan_record, str(exc))
            return Response(
                {'detail': str(exc), 'code': 'document_processing_failed'},
                status=status.HTTP_422_UNPROCESSABLE_ENTITY,
            )
        except OCRUnavailable as exc:
            _mark_failed(scan_record, str(exc))
            return Response(
                {'detail': str(exc), 'code': 'ocr_unavailable'},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        except OCRProcessingError as exc:
            _mark_failed(scan_record, str(exc))
            return Response(
                {'detail': str(exc), 'code': 'ocr_processing_failed'},
                status=status.HTTP_422_UNPROCESSABLE_ENTITY,
            )
        except AIProviderUnavailable:
            _mark_failed(scan_record, 'AI extraction is unavailable.')
            return Response(
                {'detail': 'Local AI is unavailable. Start Ollama and verify the configured model.',
                 'code': 'ai_provider_unavailable'},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        scan_record.source_file = ''
        scan_record.save(update_fields=['source_file', 'updated_at'])
        result['document_type'] = scan_record.document_type
        return Response(result, status=status.HTTP_201_CREATED)
    finally:
        if not queued and temporary_path is not None:
            try:
                temporary_path.unlink()
            except FileNotFoundError:
                pass


@api_view(['GET'])
@permission_classes([IsAuthenticated, IsDocumentAIStaffMember])
def scan_status(request, scan_id):
    scan_record = get_object_or_404(
        DocumentScan,
        pk=scan_id,
        user=request.user,
    )
    response = {
        'scan_id': scan_record.pk,
        'status': scan_record.status,
        'document_type': scan_record.document_type,
    }
    if scan_record.status == 'draft':
        sensitive_keys = {
            'id_number', 'aadhaar', 'aadhar', 'uid',
            'pan', 'bank_account', 'account_number',
        }
        safe_extracted = {
            key: (
                redact_sensitive_text(value)
                if isinstance(value, str)
                else value
            )
            for key, value in scan_record.extracted_json.items()
            if key.casefold() not in sensitive_keys
        }
        safe_lines = [
            {
                **line,
                'text': redact_sensitive_text(str(line.get('text', ''))),
            }
            for line in scan_record.ocr_lines
            if isinstance(line, dict)
        ]
        field_confidence, low_confidence_fields = _field_confidences(
            safe_extracted,
            scan_record.ocr_lines,
        )
        response.update({
            'data': safe_extracted,
            'ocr': {
                'text': redact_sensitive_text(scan_record.raw_text),
                'lines': safe_lines,
                'average_confidence': scan_record.average_confidence,
            },
            'field_confidence': field_confidence,
            'low_confidence_fields': low_confidence_fields,
            'field_warnings': _field_warnings(safe_extracted),
            'warnings': scan_record.warnings,
        })
    if scan_record.error_message:
        response['detail'] = scan_record.error_message
    return Response(response)


def _customer_data(document_type, reviewed_data):
    mapping = CUSTOMER_MAPS.get(document_type)
    if mapping is None:
        return None
    result = {
        model_field: reviewed_data.get(source_field)
        for model_field, source_field in mapping.items()
    }
    if document_type == 'invoice':
        items = reviewed_data.get('items') or []
        descriptions = [
            item.get('description', '').strip()
            for item in items
            if isinstance(item, dict) and isinstance(item.get('description'), str)
        ]
        if descriptions:
            result['product'] = ', '.join(descriptions)[:150]
    return {key: value for key, value in result.items() if value is not None}


def _resume_data(document_type, target, reviewed_data):
    if document_type not in ('resume', 'id_document'):
        return None
    if target == 'employee':
        result = {
            'employee_name': reviewed_data.get('full_name'),
            'phone': reviewed_data.get('phone'),
            'email': reviewed_data.get('email'),
            'address': reviewed_data.get('address'),
            'college': reviewed_data.get('college'),
            'highest_qualification': reviewed_data.get('highest_qualification'),
            'passed_out_year': reviewed_data.get('passed_out_year'),
            'job_role': reviewed_data.get('job_role'),
            'experience': reviewed_data.get('experience'),
        }
    elif target == 'intern':
        result = {
            'intern_name': reviewed_data.get('full_name'),
            'phone': reviewed_data.get('phone'),
            'email': reviewed_data.get('email'),
            'address': reviewed_data.get('address'),
            'college': reviewed_data.get('college'),
            'department': reviewed_data.get('department'),
            'passed_out_year': reviewed_data.get('passed_out_year'),
            'qualification': reviewed_data.get('highest_qualification'),
            'domain': reviewed_data.get('domain'),
        }
    else:
        return None
    if document_type == 'id_document':
        result = {
            key: value for key, value in result.items()
            if key in (
                'employee_name', 'intern_name', 'phone', 'address',
            )
        }
        birth_date = reviewed_data.get('date_of_birth')
        if birth_date:
            result['date_of_birth'] = birth_date
    elif target in ('employee', 'intern'):
        skills = reviewed_data.get('skills') or []
        if isinstance(skills, list):
            result['skills'] = skills
    return {key: value for key, value in result.items() if value is not None}


def _reviewed_field_errors(value):
    errors = {}
    phone_keys = {
        'phone', 'whatsapp', 'alternate_phone', 'emergency_contact_phone',
    }

    def visit(node, path=''):
        if isinstance(node, dict):
            for key, child in node.items():
                visit(child, f'{path}.{key}' if path else key)
            return
        if isinstance(node, list):
            for index, child in enumerate(node):
                visit(child, f'{path}.{index}' if path else str(index))
            return
        if not isinstance(node, str) or not node.strip():
            return

        key = path.rsplit('.', 1)[-1].casefold()
        if key == 'email':
            try:
                EmailValidator()(node)
            except DjangoValidationError:
                errors[path] = 'Enter a valid email address.'
        elif key in phone_keys:
            digits = re.sub(r'\D', '', node)
            if not re.fullmatch(r'[+0-9().\-\s]+', node) or not 7 <= len(digits) <= 15:
                errors[path] = 'Enter a phone number containing 7 to 15 digits.'
        elif key.endswith('_date') or key == 'date_of_birth':
            try:
                parsed = date.fromisoformat(node)
            except ValueError:
                errors[path] = 'Enter a valid date in YYYY-MM-DD format; dates are not auto-corrected.'
            else:
                if parsed.isoformat() != node:
                    errors[path] = 'Enter a valid date in YYYY-MM-DD format; dates are not auto-corrected.'

    visit(value)
    return errors


@api_view(['POST'])
@permission_classes([IsAuthenticated, IsDocumentAIStaffMember])
@throttle_classes([DocumentAIUserThrottle])
def confirm(request):
    serializer = ConfirmInputSerializer(data=request.data)
    if not serializer.is_valid():
        return Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)
    data = serializer.validated_data
    field_errors = _reviewed_field_errors(data['reviewed_data'])
    if field_errors:
        return Response(
            {
                'detail': 'Correct the highlighted fields before saving.',
                'field_errors': field_errors,
            },
            status=status.HTTP_400_BAD_REQUEST,
        )

    with transaction.atomic():
        scan_record = get_object_or_404(
            DocumentScan.objects.select_for_update(),
            pk=data['scan_id'],
            user=request.user,
        )
        if scan_record.status != 'draft':
            return Response(
                {'detail': 'Only an unconfirmed draft can be saved.'},
                status=status.HTTP_409_CONFLICT,
            )

        target = data.get('target')
        if scan_record.document_type in ('visiting_card', 'invoice'):
            target = target or 'customer'
            reviewed = _customer_data(scan_record.document_type, data['reviewed_data'])
            model_serializer = CustomerSerializer
        else:
            reviewed = _resume_data(scan_record.document_type, target, data['reviewed_data'])
            model_serializer = {
                'employee': EmployeeSerializer,
                'intern': InternSerializer,
            }.get(target)

        if reviewed is None or model_serializer is None:
            return Response(
                {'detail': 'This document type cannot be saved to the selected form.'},
                status=status.HTTP_400_BAD_REQUEST,
            )
        record_serializer = model_serializer(data=reviewed)
        if not record_serializer.is_valid():
            return Response(record_serializer.errors, status=status.HTTP_400_BAD_REQUEST)
        record = record_serializer.save()
        scan_record.status = 'confirmed'
        scan_record.confirmed_at = timezone.now()
        scan_record.save(update_fields=['status', 'confirmed_at', 'updated_at'])

    return Response({
        'scan_id': scan_record.pk,
        'status': scan_record.status,
        'target': target,
        'record_id': record.pk,
    }, status=status.HTTP_201_CREATED)

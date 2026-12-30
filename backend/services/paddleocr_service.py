import logging
import os
import threading
from pathlib import Path

from django.conf import settings


logger = logging.getLogger(__name__)


class OCRUnavailable(RuntimeError):
    pass


class OCRProcessingError(RuntimeError):
    pass


class PaddleOCRService:
    def __init__(self):
        self._engine = None
        self._engine_lock = threading.Lock()
        self._inference_lock = threading.Lock()

    def _get_engine(self):
        if self._engine is not None:
            return self._engine
        with self._engine_lock:
            if self._engine is not None:
                return self._engine
            os.environ.setdefault(
                'PADDLE_PDX_CACHE_HOME',
                str(settings.PADDLE_OCR_MODEL_CACHE),
            )
            try:
                from paddleocr import PaddleOCR
            except ImportError as exc:
                raise OCRUnavailable(
                    'PaddleOCR is not installed. Install the document OCR requirements.'
                ) from exc
            try:
                self._engine = PaddleOCR(
                    lang=settings.PADDLE_OCR_LANG,
                    ocr_version=settings.PADDLE_OCR_VERSION,
                    device='cpu',
                    enable_mkldnn=False,
                    cpu_threads=settings.PADDLE_OCR_CPU_THREADS,
                    use_doc_orientation_classify=False,
                    use_doc_unwarping=False,
                    use_textline_orientation=False,
                )
            except Exception as exc:
                logger.exception('Could not initialize the PaddleOCR model.')
                raise OCRUnavailable('PaddleOCR could not load its model.') from exc
        return self._engine

    @staticmethod
    def _as_list(value):
        if hasattr(value, 'tolist'):
            return value.tolist()
        return value if isinstance(value, (list, tuple)) else []

    @classmethod
    def _normalize_prediction(cls, prediction):
        payload = getattr(prediction, 'json', prediction)
        if callable(payload):
            payload = payload()
        if isinstance(payload, str):
            import json
            payload = json.loads(payload)
        if not isinstance(payload, (dict, list, tuple)):
            try:
                payload = list(payload)
            except TypeError:
                payload = []
        if isinstance(payload, dict) and isinstance(payload.get('res'), dict):
            payload = payload['res']

        lines = []

        def collect(node):
            if isinstance(node, dict):
                texts = cls._as_list(node.get('rec_texts'))
                scores = cls._as_list(node.get('rec_scores'))
                if texts:
                    for index, text in enumerate(texts):
                        score = scores[index] if index < len(scores) else 0
                        try:
                            confidence = min(1.0, max(0.0, float(score)))
                        except (TypeError, ValueError):
                            confidence = 0.0
                        if isinstance(text, str) and text.strip():
                            lines.append({
                                'text': text.strip(),
                                'confidence': confidence,
                            })
                    return
                for child in node.values():
                    collect(child)
            elif isinstance(node, (list, tuple)):
                if (
                    len(node) >= 2
                    and isinstance(node[1], (list, tuple))
                    and len(node[1]) >= 2
                    and isinstance(node[1][0], str)
                ):
                    try:
                        confidence = min(1.0, max(0.0, float(node[1][1])))
                    except (TypeError, ValueError):
                        confidence = 0.0
                    lines.append({
                        'text': node[1][0].strip(),
                        'confidence': confidence,
                    })
                    return
                for child in node:
                    collect(child)

        collect(payload)
        return lines

    def _recognize(self, image):
        engine = self._get_engine()
        with self._inference_lock:
            if hasattr(engine, 'predict'):
                predictions = engine.predict(input=image)
            else:
                predictions = engine.ocr(image, cls=True)
        return self._normalize_prediction(predictions)

    def _process_image(self, image):
        try:
            return self._recognize(image)
        except OCRUnavailable:
            raise
        except Exception as exc:
            logger.exception('PaddleOCR failed while recognizing a document page.')
            raise OCRProcessingError('PaddleOCR failed to process the document.') from exc

    def process_file(self, file_path):
        file_path = Path(file_path)
        page_lines = []
        if file_path.suffix.lower() == '.pdf':
            page_lines = self._process_pdf(file_path)
        else:
            from PIL import Image
            import numpy

            try:
                with Image.open(file_path) as image:
                    page_lines = self._process_image(
                        numpy.asarray(image.convert('RGB'))
                    )
            except OCRUnavailable:
                raise
            except OCRProcessingError:
                raise
            except Exception as exc:
                raise OCRProcessingError('The uploaded image could not be decoded.') from exc

        lines = [
            {'text': line['text'], 'confidence': line['confidence'], 'page': page}
            for page, page_lines_for_page in enumerate(
                page_lines if file_path.suffix.lower() == '.pdf' else [page_lines],
                start=1,
            )
            for line in page_lines_for_page
        ]
        text = '\n'.join(line['text'] for line in lines)
        average = (
            sum(line['confidence'] for line in lines) / len(lines)
            if lines else 0.0
        )
        return {
            'text': text,
            'lines': lines,
            'average_confidence': round(average, 3),
        }

    def _process_pdf(self, file_path):
        try:
            import numpy
            import pypdfium2
        except ImportError as exc:
            raise OCRUnavailable(
                'PDF OCR dependencies are missing. Install the document OCR requirements.'
            ) from exc

        try:
            document = pypdfium2.PdfDocument(str(file_path))
        except Exception as exc:
            raise OCRProcessingError('The uploaded PDF could not be opened.') from exc
        try:
            if len(document) > settings.AI_DOCUMENT_MAX_PDF_PAGES:
                raise OCRProcessingError(
                    f'PDF has too many pages (maximum {settings.AI_DOCUMENT_MAX_PDF_PAGES}).'
                )
            result = []
            for index in range(len(document)):
                page = document[index]
                bitmap = page.render(scale=2)
                try:
                    image = bitmap.to_pil().convert('RGB')
                    result.append(self._process_image(numpy.asarray(image)))
                finally:
                    bitmap.close()
                    page.close()
            return result
        finally:
            document.close()


paddleocr_service = PaddleOCRService()

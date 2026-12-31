import logging
import os
import threading
import time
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
            load_started = time.perf_counter()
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
                logger.info(
                    'PaddleOCR model loaded: version=%s device=cpu load_seconds=%.3f',
                    settings.PADDLE_OCR_VERSION,
                    time.perf_counter() - load_started,
                )
            except Exception as exc:
                logger.exception(
                    'Could not initialize the PaddleOCR model after %.3f seconds.',
                    time.perf_counter() - load_started,
                )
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
            inference_started = time.perf_counter()
            try:
                if hasattr(engine, 'predict'):
                    predictions = engine.predict(input=image)
                else:
                    predictions = engine.ocr(image, cls=True)
            finally:
                logger.info(
                    'PaddleOCR inference duration: inference_seconds=%.3f',
                    time.perf_counter() - inference_started,
                )
        return self._normalize_prediction(predictions)

    @staticmethod
    def _enhance_small_image(image):
        height, width = image.shape[:2]
        if min(height, width) >= 1200:
            return image

        from PIL import Image, ImageFilter
        import numpy

        upscaled = Image.fromarray(image).resize(
            (width * 2, height * 2),
            Image.Resampling.LANCZOS,
        )
        sharpened = upscaled.filter(
            ImageFilter.UnsharpMask(radius=2, percent=150, threshold=3)
        )
        return numpy.asarray(sharpened)

    @staticmethod
    def _tile_ranges(length, tile_size=2048, overlap=192):
        if length <= tile_size:
            return [(0, length)]
        step = tile_size - overlap
        starts = list(range(0, length - tile_size + 1, step))
        final_start = length - tile_size
        if starts[-1] != final_start:
            starts.append(final_start)
        return [(start, start + tile_size) for start in starts]

    def _recognize_tiled(self, image):
        height, width = image.shape[:2]
        if max(height, width) <= 2048:
            return self._recognize(self._enhance_small_image(image))

        collected = []
        previous_tile_texts = set()
        for top, bottom in self._tile_ranges(height):
            for left, right in self._tile_ranges(width):
                tile = self._enhance_small_image(image[top:bottom, left:right])
                tile_lines = self._recognize(tile)
                tile_texts = set()
                for line in tile_lines:
                    text = line['text']
                    tile_texts.add(text)
                    if text not in previous_tile_texts:
                        collected.append(line)
                previous_tile_texts = tile_texts
        return collected

    @staticmethod
    def _orientation_score(lines):
        return sum(
            len(''.join(character for character in line['text'] if character.isalnum()))
            * line['confidence']
            for line in lines
        )

    @staticmethod
    def _image_quality_warnings(image):
        import numpy

        warnings = []
        width, height = image.size
        if min(width, height) < 360:
            warnings.append('image_too_small')

        thumbnail = image.copy()
        thumbnail.thumbnail((512, 512))
        gray = numpy.asarray(thumbnail.convert('L'), dtype=numpy.float32)
        if float(gray.mean()) < 45:
            warnings.append('image_too_dark')
        if gray.shape[0] > 2 and gray.shape[1] > 2:
            center = gray[1:-1, 1:-1]
            laplacian = (
                4 * center
                - gray[:-2, 1:-1]
                - gray[2:, 1:-1]
                - gray[1:-1, :-2]
                - gray[1:-1, 2:]
            )
            if float(laplacian.var()) < 200:
                warnings.append('image_blurry')
        return warnings

    def _process_image(self, image):
        try:
            import numpy

            lines = self._recognize_tiled(image)
            average = (
                sum(line['confidence'] for line in lines) / len(lines)
                if lines else 0.0
            )
            if lines and average >= settings.AI_DOCUMENT_LOW_CONFIDENCE_THRESHOLD:
                return lines

            best_lines = lines
            best_score = self._orientation_score(lines)
            for rotation in (1, 3, 2):
                rotated = numpy.rot90(image, rotation)
                candidate = self._recognize_tiled(rotated)
                score = self._orientation_score(candidate)
                if score > best_score:
                    best_lines = candidate
                    best_score = score
            if best_lines is not lines:
                logger.info('OCR selected a rotated document orientation.')
            return best_lines
        except OCRUnavailable:
            raise
        except Exception as exc:
            logger.exception('PaddleOCR failed while recognizing a document page.')
            raise OCRProcessingError('PaddleOCR failed to process the document.') from exc

    def process_file(self, file_path):
        file_path = Path(file_path)
        page_lines = []
        quality_warnings = []
        if file_path.suffix.lower() == '.pdf':
            page_lines = self._process_pdf(file_path)
        else:
            from PIL import Image, ImageOps
            import numpy

            try:
                with Image.open(file_path) as image:
                    image = ImageOps.exif_transpose(image)
                    quality_warnings = self._image_quality_warnings(image)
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
            'quality_warnings': quality_warnings,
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
                bitmap = page.render(scale=3)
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

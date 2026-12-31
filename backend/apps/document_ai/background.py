import logging
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from django.db import close_old_connections

from services.ai_provider import AIProviderUnavailable
from services.paddleocr_service import OCRProcessingError, OCRUnavailable

from .models import DocumentScan
from .processing import PermanentDocumentError, process_scan_record


logger = logging.getLogger(__name__)
_scan_executor = ThreadPoolExecutor(
    max_workers=1,
    thread_name_prefix='document-ai',
)


def _process_scan(scan_id, source_path):
    close_old_connections()
    record = None
    try:
        record = DocumentScan.objects.get(pk=scan_id)
        if record.status != 'scanning':
            return
        process_scan_record(record)
        record.error_message = ''
    except DocumentScan.DoesNotExist:
        logger.error('Local document scan %s no longer exists.', scan_id)
    except (
        PermanentDocumentError,
        OCRUnavailable,
        OCRProcessingError,
        AIProviderUnavailable,
    ) as exc:
        logger.warning('Local document scan %s failed: %s', scan_id, exc)
        if record is not None:
            record.status = 'failed'
            record.error_message = str(exc)[:2000]
    except Exception:
        logger.exception('Unexpected local document scan failure for %s.', scan_id)
        if record is not None:
            record.status = 'failed'
            record.error_message = 'Document processing failed unexpectedly. Please retry.'
    finally:
        try:
            if record is not None:
                record.source_file = ''
                record.save(update_fields=[
                    'status', 'error_message', 'source_file', 'updated_at',
                ])
        except Exception:
            logger.exception('Could not update document scan %s.', scan_id)
        finally:
            try:
                Path(source_path).unlink()
            except FileNotFoundError:
                pass
            except OSError:
                logger.exception('Could not remove temporary file for scan %s.', scan_id)
            finally:
                close_old_connections()


def enqueue_local_scan(scan_id, source_path):
    return _scan_executor.submit(_process_scan, scan_id, str(source_path))

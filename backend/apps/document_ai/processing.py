import re
import unicodedata

from django.conf import settings

from services.paddleocr_service import OCRProcessingError, paddleocr_service
from services.grok_service import grok_service
from api.secure_fields import redact_sensitive_text

from .schemas import DOCUMENT_SCHEMAS


_LABELED_PHONE = re.compile(
    r'^\s*(?:phone|mobile|telephone|tel\.?|cell(?:ular)?)'
    r'\s*(?:[:#=-]\s*|\s+)'
    r'([+0-9][+0-9().\-\s]*)\s*$',
    re.IGNORECASE,
)
_SUSPICIOUS_EMAIL_TLDS = frozenset({'con', 'c0m', 'comm', 'cpm'})


class PermanentDocumentError(ValueError):
    pass


def _recover_missing_labeled_phone(data, lines):
    if data.get('phone') not in (None, ''):
        return

    candidates = {}
    for line in lines:
        match = _LABELED_PHONE.fullmatch(str(line.get('text', '')))
        if not match:
            continue
        value = match.group(1).strip()
        digits = re.sub(r'\D', '', value)
        if 7 <= len(digits) <= 15:
            candidates.setdefault(digits, value)
    if len(candidates) == 1:
        data['phone'] = next(iter(candidates.values()))


def _field_warnings(data):
    warnings = {}

    def visit(value, path=''):
        if isinstance(value, dict):
            for key, child in value.items():
                visit(child, f'{path}.{key}' if path else key)
        elif isinstance(value, list):
            for index, child in enumerate(value):
                visit(child, f'{path}.{index}' if path else str(index))
        elif path.rsplit('.', 1)[-1].casefold() == 'email' and isinstance(value, str):
            domain = value.rpartition('@')[2]
            suffix = domain.rpartition('.')[2].casefold()
            if suffix in _SUSPICIOUS_EMAIL_TLDS:
                warnings[path] = (
                    f"Email suffix '.{suffix}' may be an OCR misread; "
                    'verify it against the document. No correction was applied.'
                )

    visit(data)
    return warnings


def _normalise(value):
    value = unicodedata.normalize('NFKC', str(value)).casefold()
    return ''.join(character for character in value if character.isalnum())


def _confidence_for_value(value, lines):
    normalized = _normalise(value)
    tokens = set(re.findall(r'[^\W_]+', str(value).casefold()))
    best = 0.0
    for line in lines:
        line_text = line['text']
        normalized_line = _normalise(line_text)
        if normalized and normalized in normalized_line:
            similarity = 1.0
        else:
            line_tokens = set(re.findall(r'[^\W_]+', line_text.casefold()))
            similarity = len(tokens & line_tokens) / len(tokens) if tokens else 0.0
        best = max(best, float(line['confidence']) * similarity)
    return round(best, 3) if normalized else None


def _field_confidences(data, lines):
    confidences = {}

    def visit(value, path):
        if isinstance(value, dict):
            for key, child in value.items():
                visit(child, f'{path}.{key}' if path else key)
        elif isinstance(value, list):
            for index, child in enumerate(value):
                visit(child, f'{path}.{index}')
        elif value not in (None, ''):
            confidence = _confidence_for_value(value, lines)
            if confidence is not None:
                confidences[path] = confidence

    visit(data, '')
    threshold = settings.AI_DOCUMENT_LOW_CONFIDENCE_THRESHOLD
    low_confidence_fields = [
        field for field, score in confidences.items() if score < threshold
    ]
    return confidences, low_confidence_fields


def _sanitize_extracted_data(value):
    if isinstance(value, dict):
        sensitive_keys = {
            'id_number',
            'aadhaar',
            'aadhar',
            'uid',
            'pan',
            'bank_account',
            'account_number',
        }
        return {
            key: _sanitize_extracted_data(child)
            for key, child in value.items()
            if key.casefold() not in sensitive_keys
        }
    if isinstance(value, list):
        return [_sanitize_extracted_data(child) for child in value]
    if isinstance(value, str):
        return redact_sensitive_text(value)
    return value


def process_scan_record(scan_record):
    try:
        ocr_result = paddleocr_service.process_file(scan_record.source_file)
    except OCRProcessingError as exc:
        raise PermanentDocumentError(str(exc)) from exc

    raw_text = redact_sensitive_text(ocr_result['text'].strip())
    if not raw_text:
        raise PermanentDocumentError(
            'No readable text was found. Try a sharper, well-lit image.'
        )
    threshold = settings.AI_DOCUMENT_LOW_CONFIDENCE_THRESHOLD
    ocr_lines = []
    for line in ocr_result['lines']:
        safe_line = {
            **line,
            'text': redact_sensitive_text(str(line.get('text', ''))),
        }
        safe_line['low_confidence'] = (
            float(line.get('confidence', 0.0)) < threshold
        )
        ocr_lines.append(safe_line)
    scan_record.raw_text = raw_text
    scan_record.ocr_lines = ocr_lines
    scan_record.average_confidence = ocr_result['average_confidence']
    scan_record.save(update_fields=[
        'raw_text',
        'ocr_lines',
        'average_confidence',
        'updated_at',
    ])

    schema, instruction = DOCUMENT_SCHEMAS[scan_record.document_type]
    extracted = grok_service.extract_json(schema, instruction, raw_text)
    if not extracted['ok']:
        raise PermanentDocumentError(
            'The model returned invalid structured output.'
        )

    sanitized_extracted = _sanitize_extracted_data(extracted['data'])
    _recover_missing_labeled_phone(sanitized_extracted, ocr_result['lines'])
    field_confidence, low_confidence_fields = _field_confidences(
        sanitized_extracted,
        ocr_result['lines'],
    )
    field_warnings = _field_warnings(sanitized_extracted)
    warnings = list(ocr_result.get('quality_warnings') or [])
    if ocr_result['average_confidence'] < settings.AI_DOCUMENT_LOW_CONFIDENCE_THRESHOLD:
        warnings.append('blurry_or_low_quality_image')
    if low_confidence_fields:
        warnings.append('low_confidence_fields')

    scan_record.status = 'draft'
    scan_record.raw_text = raw_text
    scan_record.extracted_json = sanitized_extracted
    scan_record.ocr_lines = ocr_lines
    scan_record.average_confidence = ocr_result['average_confidence']
    scan_record.warnings = warnings
    scan_record.error_message = ''
    scan_record.save(update_fields=[
        'status',
        'raw_text',
        'extracted_json',
        'ocr_lines',
        'average_confidence',
        'warnings',
        'error_message',
        'updated_at',
    ])
    return {
        'scan_id': scan_record.pk,
        'status': scan_record.status,
        'data': scan_record.extracted_json,
        'ocr': {
            'text': scan_record.raw_text,
            'lines': scan_record.ocr_lines,
            'average_confidence': scan_record.average_confidence,
        },
        'field_confidence': field_confidence,
        'low_confidence_fields': low_confidence_fields,
        'field_warnings': field_warnings,
        'warnings': warnings,
    }

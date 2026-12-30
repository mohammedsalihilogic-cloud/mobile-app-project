import re

from cryptography.fernet import Fernet
from django.conf import settings
from rest_framework import serializers


def redact_sensitive_text(text):
    """Redact high-risk identity and financial identifiers from text."""
    if text is None:
        return text
    value = str(text)
    value = re.sub(
        r'(?i)\b(?:aadhaar|aadhar|uid)\b\s*[:#-]?\s*[0-9][0-9\s-]{9,20}',
        '[REDACTED IDENTITY DATA]',
        value,
    )
    value = re.sub(
        r'\b[0-9]{12}\b',
        '[REDACTED IDENTITY DATA]',
        value,
    )
    value = re.sub(
        r'\b[A-Z]{5}[0-9]{4}[A-Z]\b',
        '[REDACTED PAN]',
        value,
        flags=re.I,
    )
    value = re.sub(
        r'(?i)\b(?:bank\s+)?(?:account(?:\s+number)?|a/c|acct)\b'
        r'\s*[:#-]?\s*[0-9][0-9\s-]{7,20}',
        '[REDACTED BANK DATA]',
        value,
    )
    value = re.sub(
        r'(?i)\b(?:ifsc|uan|esi(?:\s+number)?)\b\s*[:#-]?\s*[A-Z0-9-]{4,24}',
        '[REDACTED BANK DATA]',
        value,
    )
    return value


def encrypt_sensitive_value(value, *, field_label):
    text = str(value).strip()
    if not text:
        raise serializers.ValidationError(f'{field_label} cannot be empty.')
    key = getattr(settings, 'FIELD_ENCRYPTION_KEY', '').strip()
    if not key:
        raise serializers.ValidationError(
            'Sensitive field encryption is not configured on the server.')
    try:
        fernet = Fernet(key.encode('ascii'))
        return fernet.encrypt(text.encode('utf-8')).decode('ascii')
    except (ValueError, UnicodeEncodeError) as exc:
        raise serializers.ValidationError(
            'Sensitive field encryption key is invalid.') from exc


class EncryptedPanInput(serializers.Field):
    default_error_messages = {
        'invalid': 'Enter a valid PAN (for example ABCDE1234F).',
    }

    def __init__(self, *, encrypted_field='pan_encrypted', last4_field='pan_last4', **kwargs):
        kwargs.setdefault('required', False)
        kwargs.setdefault('write_only', True)
        kwargs.setdefault('source', '*')
        self.encrypted_field = encrypted_field
        self.last4_field = last4_field
        super().__init__(**kwargs)

    def to_internal_value(self, data):
        value = str(data or '').strip().upper()
        if not re.fullmatch(r'[A-Z]{5}[0-9]{4}[A-Z]', value):
            self.fail('invalid')
        encrypted = encrypt_sensitive_value(value, field_label='PAN')
        return {self.encrypted_field: encrypted, self.last4_field: value[-4:]}

    def to_representation(self, value):
        return None


class EncryptedAccountInput(serializers.Field):
    default_error_messages = {
        'invalid': 'Enter a bank account number with 9 to 18 digits.',
    }

    def __init__(self, **kwargs):
        kwargs.setdefault('required', False)
        kwargs.setdefault('write_only', True)
        kwargs.setdefault('source', '*')
        super().__init__(**kwargs)

    def to_internal_value(self, data):
        value = str(data or '').strip()
        if not value.isdigit() or not 9 <= len(value) <= 18:
            self.fail('invalid')
        encrypted = encrypt_sensitive_value(value, field_label='Bank account number')
        return {
            'bank_account_encrypted': encrypted,
            'account_last4': value[-4:],
        }

    def to_representation(self, value):
        return None

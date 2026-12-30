from pathlib import Path

from rest_framework import serializers

from .models import DocumentScan


DOCUMENT_TYPES = tuple(value for value, _ in DocumentScan.DOCUMENT_TYPES)
ALLOWED_MIME_TYPES = {
    '.jpg': 'image/jpeg',
    '.jpeg': 'image/jpeg',
    '.png': 'image/png',
    '.pdf': 'application/pdf',
}


class ScanInputSerializer(serializers.Serializer):
    file = serializers.FileField()
    document_type = serializers.ChoiceField(choices=DOCUMENT_TYPES)
    process_async = serializers.BooleanField(default=True)

    def validate_file(self, upload):
        if upload.size > self.context['max_upload_bytes']:
            raise serializers.ValidationError(
                f'File is too large (maximum {self.context["max_upload_bytes"]} bytes).'
            )
        extension = Path(upload.name).suffix.lower()
        expected_mime = ALLOWED_MIME_TYPES.get(extension)
        if expected_mime is None:
            raise serializers.ValidationError(
                'Unsupported file type. Upload JPG, JPEG, PNG, or PDF.'
            )
        if (upload.content_type or '').lower() != expected_mime:
            raise serializers.ValidationError(
                'File MIME type does not match its JPG, PNG, or PDF extension.'
            )
        return upload


class ConfirmInputSerializer(serializers.Serializer):
    scan_id = serializers.IntegerField(min_value=1)
    target = serializers.ChoiceField(
        choices=['customer', 'employee', 'intern'],
        required=False,
    )
    reviewed_data = serializers.JSONField()

    def validate_reviewed_data(self, value):
        if not isinstance(value, dict):
            raise serializers.ValidationError('Reviewed data must be a JSON object.')
        return value

from pathlib import Path

from django.conf import settings
from rest_framework import serializers


ALLOWED_EXTENSIONS = {'.wav', '.mp3', '.m4a', '.ogg'}


class TranscribeInputSerializer(serializers.Serializer):
    file = serializers.FileField()
    language = serializers.ChoiceField(
        choices=['en', 'ta', 'auto'],
        default='auto',
    )

    def validate_file(self, upload):
        if upload.size > settings.AI_VOICE_MAX_UPLOAD_BYTES:
            raise serializers.ValidationError(
                f'Audio file is too large (maximum {settings.AI_VOICE_MAX_UPLOAD_BYTES} bytes).'
            )
        if Path(upload.name).suffix.lower() not in ALLOWED_EXTENSIONS:
            raise serializers.ValidationError(
                'Unsupported audio format. Allowed formats: wav, mp3, m4a, ogg.'
            )
        return upload


class CommandInputSerializer(serializers.Serializer):
    transcript = serializers.CharField(
        max_length=30000,
        allow_blank=False,
        trim_whitespace=True,
    )
    language = serializers.ChoiceField(
        choices=['en', 'ta', 'auto'],
        default='auto',
    )


class ConfirmInputSerializer(serializers.Serializer):
    draft_id = serializers.UUIDField()
    reviewed_data = serializers.JSONField()
    confirmed = serializers.BooleanField()

    def validate_confirmed(self, value):
        if value is not True:
            raise serializers.ValidationError('confirmed must be true.')
        return value

    def validate_reviewed_data(self, value):
        if not isinstance(value, dict):
            raise serializers.ValidationError('reviewed_data must be a JSON object.')
        return value

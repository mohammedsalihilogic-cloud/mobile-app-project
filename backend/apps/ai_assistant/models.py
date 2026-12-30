import uuid

from django.conf import settings
from django.db import models


class AIChatHistory(models.Model):
    user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='ai_chat_history',
    )
    conversation_id = models.UUIDField(default=uuid.uuid4, db_index=True)
    message = models.TextField()
    response = models.TextField()
    language = models.CharField(max_length=2, choices=[('en', 'English'), ('ta', 'Tamil')])
    model = models.CharField(max_length=100)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['created_at']
        indexes = [
            models.Index(
                fields=['user', 'conversation_id', 'created_at'],
                name='ai_chat_user_conv_created',
            ),
        ]


class AIAuditLog(models.Model):
    user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='ai_assistant_audit_logs',
    )
    endpoint = models.CharField(max_length=40)
    status_code = models.PositiveSmallIntegerField()
    duration_ms = models.PositiveIntegerField(default=0)
    model = models.CharField(max_length=100)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['-created_at']
        indexes = [
            models.Index(fields=['endpoint', 'created_at'], name='ai_audit_endpoint_time'),
        ]

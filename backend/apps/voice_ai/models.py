import uuid

from django.conf import settings
from django.db import models
from django.utils import timezone


class VoiceActionDraft(models.Model):
    STATUS_PENDING = 'pending'
    STATUS_CONFIRMED = 'confirmed'
    STATUS_REJECTED = 'rejected'

    draft_id = models.UUIDField(default=uuid.uuid4, unique=True, editable=False)
    user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='voice_action_drafts',
    )
    intent = models.CharField(max_length=50)
    transcript = models.TextField()
    proposed_action = models.JSONField(default=dict)
    status = models.CharField(max_length=20, default=STATUS_PENDING)
    confirmed_at = models.DateTimeField(null=True, blank=True)
    created_at = models.DateTimeField(default=timezone.now)
    updated_at = models.DateTimeField(auto_now=True)

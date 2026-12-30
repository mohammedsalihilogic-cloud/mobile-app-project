from django.conf import settings
from django.db import models


class DocumentScan(models.Model):
    DOCUMENT_TYPES = [
        ('visiting_card', 'Visiting card'),
        ('invoice', 'Invoice'),
        ('resume', 'Resume'),
        ('id_document', 'ID document'),
        ('generic', 'Generic'),
    ]
    STATUSES = [
        ('scanning', 'Scanning'),
        ('draft', 'Draft'),
        ('confirmed', 'Confirmed'),
        ('failed', 'Failed'),
    ]

    user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='document_scans',
    )
    document_type = models.CharField(max_length=20, choices=DOCUMENT_TYPES)
    status = models.CharField(max_length=12, choices=STATUSES, default='scanning')
    raw_text = models.TextField(blank=True)
    extracted_json = models.JSONField(default=dict, blank=True)
    source_file = models.CharField(max_length=500, blank=True)
    ocr_lines = models.JSONField(default=list, blank=True)
    average_confidence = models.FloatField(null=True, blank=True)
    warnings = models.JSONField(default=list, blank=True)
    error_message = models.CharField(max_length=2000, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)
    confirmed_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ['-created_at']


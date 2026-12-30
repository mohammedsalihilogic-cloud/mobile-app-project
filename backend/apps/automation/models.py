from django.db import models

from api.models import AINotification


class ReminderLog(models.Model):
    ENTITY_TYPES = [
        ('customer', 'Customer'),
        ('employee', 'Employee'),
    ]
    REMINDER_TYPES = [
        ('licence_expiry', 'Licence expiry'),
        ('amc_expiry', 'AMC expiry'),
        ('payment_due', 'Payment due'),
        ('birthday', 'Birthday'),
        ('work_anniversary', 'Work anniversary'),
    ]

    entity_type = models.CharField(max_length=20, choices=ENTITY_TYPES)
    entity_id = models.PositiveIntegerField()
    reminder_type = models.CharField(max_length=30, choices=REMINDER_TYPES)
    reminder_date = models.DateField()
    notification = models.ForeignKey(
        AINotification,
        on_delete=models.PROTECT,
        related_name='reminder_logs',
    )
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['-created_at']
        constraints = [
            models.UniqueConstraint(
                fields=['entity_type', 'entity_id', 'reminder_type', 'reminder_date'],
                name='reminder_entity_type_date_uniq',
            ),
        ]
        indexes = [
            models.Index(
                fields=['reminder_type', 'reminder_date'],
                name='reminder_type_date_idx',
            ),
        ]


class TaskExecutionLog(models.Model):
    STATUSES = [
        ('running', 'Running'),
        ('retrying', 'Retrying'),
        ('completed', 'Completed'),
        ('failed', 'Failed'),
    ]

    celery_task_id = models.CharField(max_length=255, unique=True)
    task_name = models.CharField(max_length=255)
    status = models.CharField(max_length=12, choices=STATUSES, default='running')
    started_at = models.DateTimeField()
    ended_at = models.DateTimeField(null=True, blank=True)
    error = models.TextField(blank=True)
    retries = models.PositiveSmallIntegerField(default=0)

    class Meta:
        ordering = ['-started_at']
        indexes = [
            models.Index(fields=['task_name', 'status'], name='task_log_name_status_idx'),
            models.Index(fields=['started_at'], name='task_log_started_idx'),
        ]


class WorkflowExecutionLog(models.Model):
    STATUSES = [
        ('pending', 'Pending'),
        ('sent', 'Sent'),
        ('completed', 'Completed'),
        ('failed', 'Failed'),
        ('duplicate', 'Duplicate'),
    ]

    idempotency_key = models.CharField(max_length=180, unique=True)
    workflow = models.CharField(max_length=100)
    event = models.CharField(max_length=100)
    direction = models.CharField(max_length=20, default='django_to_n8n')
    status = models.CharField(max_length=20, choices=STATUSES, default='pending')
    payload = models.JSONField(default=dict, blank=True)
    response_status = models.PositiveSmallIntegerField(null=True, blank=True)
    result = models.JSONField(default=dict, blank=True)
    error = models.TextField(blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)
    completed_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ['-created_at']
        indexes = [
            models.Index(fields=['workflow', 'status'], name='workflow_status_idx'),
            models.Index(fields=['event', 'created_at'], name='workflow_event_idx'),
        ]

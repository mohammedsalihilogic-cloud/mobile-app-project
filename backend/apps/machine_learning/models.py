from django.conf import settings
from django.db import models


class ModelRegistry(models.Model):
    USE_CASES = [
        ('lead_scoring', 'Customer lead scoring'),
        ('sales_trend', 'Sales trend prediction'),
        ('customer_segmentation', 'Customer segmentation'),
        ('intern_performance', 'Intern performance insights'),
    ]

    use_case = models.CharField(max_length=40, choices=USE_CASES)
    version = models.PositiveIntegerField()
    algorithm = models.CharField(max_length=100)
    artifact_name = models.CharField(max_length=255)
    artifact_sha256 = models.CharField(max_length=64)
    training_rows = models.PositiveIntegerField()
    feature_names = models.JSONField(default=list)
    metrics = models.JSONField(default=dict)
    is_active = models.BooleanField(default=True)
    created_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='registered_ml_models',
    )
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['use_case', '-version']
        constraints = [
            models.UniqueConstraint(
                fields=['use_case', 'version'],
                name='ml_registry_use_case_version_uniq',
            ),
        ]
        indexes = [
            models.Index(
                fields=['use_case', 'is_active'],
                name='ml_registry_active_idx',
            ),
        ]

    def __str__(self):
        return f'{self.use_case} v{self.version}'

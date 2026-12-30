from celery import shared_task
from django.conf import settings

from apps.automation.tasks import _tracked
from services.prediction_service import train_all_models


@shared_task(
    bind=True,
    max_retries=settings.CELERY_TASK_MAX_RETRIES,
    name='apps.machine_learning.tasks.retrain_models',
)
def retrain_models(self):
    return _tracked(self, train_all_models)

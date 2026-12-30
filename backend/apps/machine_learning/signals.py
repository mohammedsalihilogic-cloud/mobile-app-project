from django.db.models.signals import post_migrate
from django.dispatch import receiver


@receiver(post_migrate, dispatch_uid='machine_learning.seed_retraining_schedule')
def seed_retraining_schedule(sender, **kwargs):
    if sender.name != 'apps.machine_learning':
        return

    from django_celery_beat.models import CrontabSchedule, PeriodicTask

    schedule, _ = CrontabSchedule.objects.get_or_create(
        minute='0',
        hour='3',
        day_of_week='1',
        day_of_month='*',
        month_of_year='*',
        timezone='Asia/Kolkata',
    )
    PeriodicTask.objects.get_or_create(
        name='machine-learning-weekly-retraining',
        defaults={
            'task': 'apps.machine_learning.tasks.retrain_models',
            'crontab': schedule,
            'enabled': True,
        },
    )

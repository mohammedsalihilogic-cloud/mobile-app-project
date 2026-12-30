from django.db.models.signals import post_migrate
from django.db.models.signals import post_save
from django.dispatch import receiver

from api.models import Customer, Employee


@receiver(post_migrate, dispatch_uid='automation.install_default_periodic_tasks')
def install_default_periodic_tasks(sender, **kwargs):
    if sender.name != 'apps.automation':
        return

    from django_celery_beat.models import CrontabSchedule, IntervalSchedule, PeriodicTask

    crontabs = {
        'daily_licence_expiry_check': (0, 8, '*', '*', '*'),
        'daily_amc_expiry_check': (5, 8, '*', '*', '*'),
        'daily_payment_due_reminders': (0, 9, '*', '*', '*'),
        'daily_birthday_anniversary_reminders': (30, 8, '*', '*', '*'),
        'daily_ai_summary_report': (0, 18, '*', '*', '*'),
        'weekly_ai_summary_report': (30, 18, '*', '*', '1'),
        'monthly_ai_summary_report': (0, 19, '1', '*', '*'),
    }
    for name, (minute, hour, day_of_month, month_of_year, day_of_week) in crontabs.items():
        schedule, _ = CrontabSchedule.objects.get_or_create(
            minute=str(minute),
            hour=str(hour),
            day_of_week=day_of_week,
            day_of_month=day_of_month,
            month_of_year=month_of_year,
            timezone='Asia/Kolkata',
        )
        task_name = f'automation-{name.replace("_", "-")}'
        task_path = (
            'apps.automation.tasks.generate_ai_summary_report'
            if name.endswith('_summary_report')
            else f'apps.automation.tasks.{name}'
        )
        period = name.removesuffix('_ai_summary_report').removesuffix('_summary_report')
        PeriodicTask.objects.get_or_create(
            name=task_name,
            defaults={
                'task': task_path,
                'crontab': schedule,
                'args': f'["{period}"]' if name.endswith('_summary_report') else '[]',
                'enabled': True,
            },
        )

    every_minute, _ = IntervalSchedule.objects.get_or_create(
        every=1,
        period=IntervalSchedule.MINUTES,
    )
    PeriodicTask.objects.get_or_create(
        name='automation-process-scheduled-ai-jobs',
        defaults={
            'task': 'apps.automation.tasks.process_scheduled_ai_jobs',
            'interval': every_minute,
            'enabled': True,
        },
    )


@receiver(post_save, sender=Employee, dispatch_uid='automation.employee_n8n_notification')
def trigger_employee_n8n_notification(sender, instance, created, **kwargs):
    if not created:
        return
    from .tasks import send_n8n_event

    send_n8n_event.delay(
        'new_employee_notification',
        'employee_created',
        f'employee-created:{instance.pk}',
        {
            'employee_id': instance.pk,
            'employee_code': instance.employee_code,
            'employee_name': instance.employee_name,
            'job_role': instance.job_role,
            'email': instance.email,
            'phone': instance.phone,
        },
    )


@receiver(post_save, sender=Customer, dispatch_uid='automation.customer_n8n_notification')
def trigger_customer_n8n_notification(sender, instance, created, **kwargs):
    if not created:
        return
    from .tasks import send_n8n_event

    send_n8n_event.delay(
        'new_customer_notification',
        'customer_created',
        f'customer-created:{instance.pk}',
        {
            'customer_id': instance.pk,
            'client_code': instance.client_code,
            'company_name': instance.company_name,
            'contact_person': instance.contact_person,
            'phone': instance.phone,
            'email': instance.email,
            'status': instance.status,
        },
    )

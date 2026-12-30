import calendar
import json
import uuid
from datetime import timedelta
from decimal import Decimal

from celery import shared_task
from django.conf import settings
from django.db import transaction
from django.utils import timezone

from api.ai_service import feature_enabled
from api.models import (
    AIOutputDraft,
    AIDeliveryLog,
    AINotification,
    Customer,
    Employee,
    Intern,
)
from services.grok_service import grok_service

from .models import ReminderLog, TaskExecutionLog


def _tracked(task, operation, on_final_failure=None):
    task_id = str(task.request.id or uuid.uuid4())
    log, _ = TaskExecutionLog.objects.get_or_create(
        celery_task_id=task_id,
        defaults={
            'task_name': task.name,
            'status': 'running',
            'started_at': timezone.now(),
        },
    )
    log.task_name = task.name
    log.status = 'running'
    log.started_at = log.started_at or timezone.now()
    log.ended_at = None
    log.error = ''
    log.retries = task.request.retries
    log.save(update_fields=[
        'task_name', 'status', 'started_at', 'ended_at', 'error', 'retries',
    ])

    try:
        result = operation()
    except Exception as exc:
        log.error = f'{type(exc).__name__}: {exc}'[:8000]
        log.ended_at = timezone.now()
        log.retries = task.request.retries
        if task.request.retries < task.max_retries:
            log.status = 'retrying'
            log.retries += 1
            log.save(update_fields=['status', 'ended_at', 'error', 'retries'])
            raise task.retry(
                exc=exc,
                countdown=min(
                    settings.CELERY_TASK_DEFAULT_RETRY_DELAY * (2 ** task.request.retries),
                    900,
                ),
            )
        log.status = 'failed'
        log.save(update_fields=['status', 'ended_at', 'error', 'retries'])
        if on_final_failure is not None:
            on_final_failure(exc)
        raise

    log.status = 'completed'
    log.ended_at = timezone.now()
    log.retries = task.request.retries
    log.error = ''
    log.save(update_fields=['status', 'ended_at', 'retries', 'error'])
    return result


def _create_reminder(entity_type, entity_id, reminder_type, reminder_date, title, body):
    dedupe_key = (
        f'reminder:{entity_type}:{entity_id}:{reminder_type}:{reminder_date.isoformat()}'
    )
    with transaction.atomic():
        notification, notification_created = AINotification.objects.get_or_create(
            dedupe_key=dedupe_key,
            defaults={
                'title': title,
                'body': body,
                'entity_type': entity_type,
                'entity_id': entity_id,
                'channel': 'in_app',
                'status': 'queued',
            },
        )
        _, reminder_created = ReminderLog.objects.get_or_create(
            entity_type=entity_type,
            entity_id=entity_id,
            reminder_type=reminder_type,
            reminder_date=reminder_date,
            defaults={'notification': notification},
        )
        if notification_created:
            AIDeliveryLog.objects.create(
                notification=notification,
                channel='in_app',
                status='queued',
                detail='Created by the Celery automation task.',
            )
        if reminder_created:
            workflow = {
                'licence_expiry': 'licence_expiry_email',
                'amc_expiry': 'amc_expiry_email',
                'payment_due': 'payment_reminder',
            }.get(reminder_type)
            if workflow:
                send_n8n_event.delay(
                    workflow,
                    reminder_type,
                    f'{reminder_type}:{entity_type}:{entity_id}:{reminder_date.isoformat()}',
                    {
                        'entity_type': entity_type,
                        'entity_id': entity_id,
                        'reminder_type': reminder_type,
                        'reminder_date': reminder_date.isoformat(),
                        'title': title,
                        'body': body,
                    },
                )
    return reminder_created


def create_expiry_reminders(reminder_type, today=None):
    if not feature_enabled('reminders'):
        return 0
    today = today or timezone.localdate()
    field, display_name = {
        'licence_expiry': ('licence_expiry', 'Licence'),
        'amc_expiry': ('amc_expiry', 'AMC'),
    }[reminder_type]
    offsets = set(getattr(settings, 'AI_EXPIRY_REMINDER_DAYS', (30, 15, 7, 1)))
    created = 0
    for customer in Customer.objects.all().iterator():
        if (customer.status or '').casefold() == 'inactive':
            continue
        expiry = getattr(customer, field)
        if expiry is None:
            continue
        days_left = (expiry - today).days
        if days_left not in offsets:
            continue
        contact = customer.contact_person or customer.company_name
        body = (
            f'Dear {contact}, your {display_name.lower()} for {customer.company_name} '
            f'expires on {expiry:%d-%m-%Y} ({days_left} day(s) remaining). '
            'Please contact iLogic Tech if you need help with renewal.'
        )
        created += _create_reminder(
            'customer',
            customer.pk,
            reminder_type,
            today,
            f'{display_name} expiry reminder: {customer.company_name}',
            body,
        )
    return created


def _annual_date_matches(original, today):
    if (original.month, original.day) == (today.month, today.day):
        return True
    return (
        original.month == 2 and original.day == 29
        and today.month == 2 and today.day == 28
        and not calendar.isleap(today.year)
    )


def create_birthday_and_anniversary_reminders(today=None):
    if not feature_enabled('reminders'):
        return 0
    today = today or timezone.localdate()
    created = 0
    for employee in Employee.objects.all().iterator():
        if (employee.employment_status or '').casefold() in {'resigned', 'terminated'}:
            continue
        if employee.date_of_birth and _annual_date_matches(employee.date_of_birth, today):
            created += _create_reminder(
                'employee',
                employee.pk,
                'birthday',
                today,
                f'Birthday: {employee.employee_name}',
                f'Today is {employee.employee_name} birthday.',
            )
        if (employee.joining_date and employee.joining_date.year < today.year
                and _annual_date_matches(employee.joining_date, today)):
            created += _create_reminder(
                'employee',
                employee.pk,
                'work_anniversary',
                today,
                f'Work anniversary: {employee.employee_name}',
                f'Today is {employee.employee_name} work anniversary.',
            )
    return created


def create_payment_due_reminders(today=None):
    if not feature_enabled('reminders'):
        return 0
    today = today or timezone.localdate()
    created = 0
    for customer in Customer.objects.all().iterator():
        if (customer.status or '').casefold() == 'inactive':
            continue
        outstanding = (
            (customer.purchase_amount or Decimal('0'))
            - (customer.received_amount or Decimal('0'))
        )
        if outstanding <= 0:
            continue
        created += _create_reminder(
            'customer',
            customer.pk,
            'payment_due',
            today,
            f'Payment due: {customer.company_name}',
            f'{customer.company_name} has an outstanding balance of {outstanding}.',
        )
    return created


def _summary_facts(period):
    today = timezone.localdate()
    if period == 'daily':
        start = today
    elif period == 'weekly':
        start = today - timedelta(days=6)
    elif period == 'monthly':
        start = today.replace(day=1)
    else:
        raise ValueError('Report period must be daily, weekly, or monthly.')
    customers = Customer.objects.all()
    balances = [
        ((customer.purchase_amount or Decimal('0'))
         - (customer.received_amount or Decimal('0')))
        for customer in customers
    ]
    return {
        'period': period,
        'start_date': start.isoformat(),
        'end_date': today.isoformat(),
        'customer_count': customers.count(),
        'employee_count': Employee.objects.count(),
        'intern_count': Intern.objects.count(),
        'customers_with_outstanding_balance': sum(balance > 0 for balance in balances),
        'outstanding_total': str(sum(balances, start=Decimal('0'))),
        'licences_expiring_in_30_days': customers.filter(
            licence_expiry__gte=today,
            licence_expiry__lte=today + timedelta(days=30),
        ).count(),
        'amc_expiring_in_30_days': customers.filter(
            amc_expiry__gte=today,
            amc_expiry__lte=today + timedelta(days=30),
        ).count(),
    }


def _generate_summary_report(period):
    if not feature_enabled('daily_report'):
        return {'status': 'disabled'}
    from django.contrib.auth import get_user_model

    user_model = get_user_model()
    creator = user_model.objects.filter(is_superuser=True).order_by('pk').first()
    if creator is None:
        creator = user_model.objects.filter(is_staff=True).order_by('pk').first()
    if creator is None:
        raise RuntimeError('Create a staff or superuser account before scheduling reports.')

    facts = _summary_facts(period)
    result = grok_service.generate_report(json.dumps(facts, ensure_ascii=False))
    if not result.get('ok'):
        raise RuntimeError(
            f"AI report generation failed: {result.get('error', 'unknown_error')}"
        )
    report = result['data']
    content = '\n\n'.join(
        [report['title'], report['summary']]
        + [f"{section['heading']}\n{section['content']}" for section in report['sections']]
    )
    draft = AIOutputDraft.objects.create(
        created_by=creator,
        action=f'{period}_report',
        content=content,
        source_context={'period': period, 'facts': facts, 'report': report},
    )
    if period in ('weekly', 'monthly'):
        send_n8n_event.delay(
            f'{period}_report',
            f'{period}_report',
            f'{period}-report:{timezone.localdate().isoformat()}',
            {
                'draft_id': draft.pk,
                'period': period,
                'facts': facts,
                'content': content,
            },
        )
    return {'status': 'created', 'draft_id': draft.pk, 'period': period}


@shared_task(bind=True, max_retries=3, name='apps.automation.tasks.send_n8n_event')
def send_n8n_event(self, workflow, event, idempotency_key, payload):
    from apps.automation.n8n_client import N8NUnavailable, n8n_client

    try:
        return n8n_client.send(
            workflow,
            event,
            idempotency_key,
            payload,
        )
    except N8NUnavailable as exc:
        if self.request.retries < self.max_retries:
            raise self.retry(
                exc=exc,
                countdown=min(30 * (2 ** self.request.retries), 900),
            )
        raise


@shared_task(bind=True, max_retries=settings.CELERY_TASK_MAX_RETRIES, name='apps.automation.tasks.daily_licence_expiry_check')
def daily_licence_expiry_check(self):
    return _tracked(
        self,
        lambda: create_expiry_reminders('licence_expiry'),
    )


@shared_task(bind=True, max_retries=settings.CELERY_TASK_MAX_RETRIES, name='apps.automation.tasks.daily_amc_expiry_check')
def daily_amc_expiry_check(self):
    return _tracked(
        self,
        lambda: create_expiry_reminders('amc_expiry'),
    )


@shared_task(bind=True, max_retries=settings.CELERY_TASK_MAX_RETRIES, name='apps.automation.tasks.daily_payment_due_reminders')
def daily_payment_due_reminders(self):
    return _tracked(self, create_payment_due_reminders)


@shared_task(bind=True, max_retries=settings.CELERY_TASK_MAX_RETRIES, name='apps.automation.tasks.daily_birthday_anniversary_reminders')
def daily_birthday_anniversary_reminders(self):
    return _tracked(self, create_birthday_and_anniversary_reminders)


@shared_task(bind=True, max_retries=settings.CELERY_TASK_MAX_RETRIES, name='apps.automation.tasks.generate_ai_summary_report')
def generate_ai_summary_report(self, period='daily'):
    return _tracked(self, lambda: _generate_summary_report(period))


@shared_task(bind=True, max_retries=settings.CELERY_TASK_MAX_RETRIES, name='apps.automation.tasks.process_scheduled_ai_jobs')
def process_scheduled_ai_jobs(self):
    from api.management.commands.run_ai_scheduler import process_due_jobs

    return _tracked(self, process_due_jobs)


@shared_task(bind=True, max_retries=settings.CELERY_TASK_MAX_RETRIES, name='apps.automation.tasks.process_document_scan')
def process_document_scan(self, scan_id):
    from apps.document_ai.models import DocumentScan
    from apps.document_ai.processing import PermanentDocumentError
    from apps.document_ai.processing import process_scan_record

    def mark_failed(exc):
        record = DocumentScan.objects.filter(pk=scan_id).first()
        if record is None:
            return
        source_file = record.source_file
        record.status = 'failed'
        record.error_message = f'{type(exc).__name__}: {exc}'[:2000]
        record.source_file = ''
        record.save(update_fields=['status', 'error_message', 'source_file', 'updated_at'])
        if source_file:
            from pathlib import Path
            try:
                Path(source_file).unlink()
            except FileNotFoundError:
                pass

    def operation():
        record = DocumentScan.objects.get(pk=scan_id)
        if record.status != 'scanning':
            return {'status': record.status, 'scan_id': record.pk}
        try:
            result = process_scan_record(record)
        except PermanentDocumentError as exc:
            record.status = 'failed'
            record.error_message = str(exc)[:2000]
            result = {'status': 'failed', 'scan_id': record.pk}
        else:
            record.error_message = ''
        source_file = record.source_file
        record.source_file = ''
        record.save(update_fields=[
            'status', 'error_message', 'source_file', 'updated_at',
        ])
        if source_file:
            from pathlib import Path
            try:
                Path(source_file).unlink()
            except FileNotFoundError:
                pass
        return result

    return _tracked(self, operation, on_final_failure=mark_failed)

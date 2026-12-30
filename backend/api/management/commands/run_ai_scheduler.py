import time
from datetime import timedelta
from decimal import Decimal

from django.conf import settings
from django.core.mail import send_mail
from django.core.management.base import BaseCommand
from django.db import transaction
from django.utils import timezone

from api.ai_service import feature_enabled
from api.models import AIDeliveryLog, AINotification, AIScheduledJob, Customer
from apps.automation.tasks import create_expiry_reminders as create_expiry_reminders_for_type


def _pending(customer):
    return (customer.purchase_amount or Decimal('0')) - (customer.received_amount or Decimal('0'))


def _create_notification(title, body, dedupe_key, entity_type='', entity_id=None):
    notification, created = AINotification.objects.get_or_create(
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
    if created:
        AIDeliveryLog.objects.create(
            notification=notification, channel='in_app', status='queued',
            detail='Created by the scheduled reminder worker.')
    return notification, created


def _send_email(notification, email):
    if not email or not getattr(settings, 'EMAIL_HOST', ''):
        return
    try:
        sent = send_mail(
            notification.title,
            notification.body,
            getattr(settings, 'DEFAULT_FROM_EMAIL', '') or None,
            [email],
            fail_silently=False,
        )
    except Exception as error:
        AIDeliveryLog.objects.create(
            notification=notification, channel='email', status='failed',
            detail=f'Email delivery failed ({type(error).__name__}).')
        return
    status_text = 'sent' if sent else 'failed'
    AIDeliveryLog.objects.create(
        notification=notification, channel='email', status=status_text,
        detail='Email delivery completed.' if sent else 'Email backend did not confirm delivery.')
    if sent:
        notification.sent_at = timezone.now()
        notification.save(update_fields=['sent_at'])


def create_expiry_reminders(today=None):
    return (
        create_expiry_reminders_for_type('licence_expiry', today)
        + create_expiry_reminders_for_type('amc_expiry', today)
    )


def process_due_jobs(now=None):
    if not feature_enabled('reminders'):
        return 0
    now = now or timezone.now()
    processed = 0
    due_ids = list(AIScheduledJob.objects.filter(
        status='pending', scheduled_for__lte=now).values_list('pk', flat=True)[:100])
    for job_id in due_ids:
        with transaction.atomic():
            job = AIScheduledJob.objects.select_for_update().get(pk=job_id)
            if job.status != 'pending':
                continue
            job.status = 'running'
            job.attempts += 1
            job.save(update_fields=['status', 'attempts', 'updated_at'])
        try:
            customer = Customer.objects.get(pk=job.payload.get('customer_id'))
            if job.job_type == 'payment':
                if _pending(customer) <= 0:
                    body = f'{customer.company_name} no longer has an outstanding balance.'
                else:
                    body = (
                        f'Payment follow-up for {customer.company_name}: '
                        f'current outstanding balance is {_pending(customer)}.'
                    )
            elif job.job_type == 'follow_up':
                body = f'Follow up with {customer.company_name}. Review the customer record before contacting them.'
            else:
                raise ValueError(f'Unsupported scheduled job type: {job.job_type}')
            notification, created = _create_notification(
                f'{job.job_type.replace("_", " ").title()}: {customer.company_name}',
                body,
                f'job:{job.pk}',
                'customer',
                customer.pk,
            )
            if created:
                _send_email(notification, customer.email)
            job.status = 'completed'
            job.last_error = ''
            job.save(update_fields=['status', 'last_error', 'updated_at'])
            processed += 1
        except Customer.DoesNotExist:
            job.status = 'failed'
            job.last_error = 'Customer record no longer exists.'
            job.save(update_fields=['status', 'last_error', 'updated_at'])
        except Exception as error:
            job.last_error = f'{type(error).__name__}: {error}'[:300]
            if job.attempts < 3:
                job.status = 'pending'
                job.scheduled_for = now + timedelta(minutes=5 * job.attempts)
                job.save(update_fields=['status', 'scheduled_for', 'last_error', 'updated_at'])
            else:
                job.status = 'failed'
                job.save(update_fields=['status', 'last_error', 'updated_at'])
    return processed


class Command(BaseCommand):
    help = 'Create due licence/AMC reminders and process scheduled customer follow-ups.'

    def add_arguments(self, parser):
        parser.add_argument('--once', action='store_true', help='Run one scheduler pass and exit.')
        parser.add_argument('--interval', type=int, default=60, help='Polling interval in seconds.')

    def handle(self, *args, **options):
        interval = max(5, options['interval'])
        while True:
            expiry_count = create_expiry_reminders()
            job_count = process_due_jobs()
            self.stdout.write(
                f'AI scheduler pass complete: {expiry_count} new expiry reminder(s), '
                f'{job_count} scheduled job(s) processed.')
            if options['once']:
                break
            time.sleep(interval)

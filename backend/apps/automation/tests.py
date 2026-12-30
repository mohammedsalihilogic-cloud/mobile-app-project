from datetime import date
import json
import time
from unittest.mock import patch

from celery.exceptions import Retry
from django.apps import apps
from django.contrib.auth import get_user_model
from django.test import TestCase, override_settings
from django.utils import timezone
from django_celery_beat.models import PeriodicTask
from rest_framework.test import APIClient

from api.models import AINotification
from .models import ReminderLog, TaskExecutionLog
from .models import WorkflowExecutionLog
from .signals import install_default_periodic_tasks
from .tasks import (
    _create_reminder,
    daily_licence_expiry_check,
    process_scheduled_ai_jobs,
)


class AutomationTaskTests(TestCase):
    def test_default_schedules_are_seeded_and_admin_edits_are_preserved(self):
        task = PeriodicTask.objects.get(
            name='automation-daily-licence-expiry-check',
        )
        task.enabled = False
        task.save(update_fields=['enabled'])

        install_default_periodic_tasks(sender=apps.get_app_config('automation'))

        task.refresh_from_db()
        self.assertFalse(task.enabled)
        self.assertTrue(
            PeriodicTask.objects.filter(
                name='automation-process-scheduled-ai-jobs',
                enabled=True,
            ).exists()
        )

    @override_settings(
        CELERY_TASK_ALWAYS_EAGER=True,
        CELERY_TASK_EAGER_PROPAGATES=True,
    )
    def test_running_same_expiry_task_twice_creates_one_notification(self):
        due_date = date(2026, 12, 19)

        def create_same_reminder(reminder_type):
            return _create_reminder(
                'customer',
                7,
                reminder_type,
                due_date,
                'Licence expiry reminder',
                'Example reminder',
            )

        with patch(
            'apps.automation.tasks.create_expiry_reminders',
            side_effect=create_same_reminder,
        ):
            daily_licence_expiry_check.apply(throw=True)
            daily_licence_expiry_check.apply(throw=True)

        self.assertEqual(AINotification.objects.count(), 1)
        self.assertEqual(ReminderLog.objects.count(), 1)
        self.assertEqual(
            ReminderLog.objects.get().reminder_type,
            'licence_expiry',
        )

    @override_settings(
        CELERY_TASK_ALWAYS_EAGER=True,
        CELERY_TASK_EAGER_PROPAGATES=True,
    )
    def test_failed_task_retries_and_logs_final_failure(self):
        with patch(
            'api.management.commands.run_ai_scheduler.process_due_jobs',
            side_effect=RuntimeError('temporary worker error'),
        ) as process_due:
            for retry in range(3):
                with self.assertRaises(Retry):
                    process_scheduled_ai_jobs.apply(
                        throw=True,
                        task_id='scheduled-ai-jobs-retry-test',
                        retries=retry,
                    )
            with self.assertRaises(RuntimeError):
                process_scheduled_ai_jobs.apply(
                    throw=True,
                    task_id='scheduled-ai-jobs-retry-test',
                    retries=3,
                )

        self.assertEqual(process_due.call_count, 4)
        execution = TaskExecutionLog.objects.get()
        self.assertEqual(execution.status, 'failed')
        self.assertEqual(execution.retries, 3)
        self.assertIn('temporary worker error', execution.error)
        self.assertIsNotNone(execution.ended_at)


class TaskLogEndpointTests(TestCase):
    def setUp(self):
        self.client = APIClient()
        self.staff = get_user_model().objects.create_user(
            username='automation-admin',
            password='test-password',
            is_staff=True,
        )
        self.client.force_authenticate(self.staff)
        TaskExecutionLog.objects.create(
            celery_task_id='test-task-id',
            task_name='apps.automation.tasks.daily_licence_expiry_check',
            status='completed',
            started_at=timezone.now(),
        )

    def test_task_logs_are_available_to_admin(self):
        response = self.client.get('/api/automation/task-logs/')
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data[0]['task_name'], 'apps.automation.tasks.daily_licence_expiry_check')

    def test_task_logs_are_forbidden_for_non_admin(self):
        user = get_user_model().objects.create_user(
            username='automation-user',
            password='test-password',
        )
        self.client.force_authenticate(user)
        response = self.client.get('/api/automation/task-logs/')
        self.assertEqual(response.status_code, 403)


class N8NIntegrationTests(TestCase):
    def setUp(self):
        self.client = APIClient()

    def _headers(self, payload, timestamp=None, secret='test-n8n-secret'):
        from apps.automation.n8n_client import sign_payload

        timestamp = str(timestamp or int(time.time()))
        body = json.dumps(payload, separators=(',', ':'))
        signature = sign_payload(secret, timestamp, body)
        return {
            'HTTP_X_ILOGIC_TIMESTAMP': timestamp,
            'HTTP_X_ILOGIC_SIGNATURE': f'sha256={signature}',
            'HTTP_X_ILOGIC_IDEMPOTENCY_KEY': payload['idempotency_key'],
            'content_type': 'application/json',
        }

    @override_settings(N8N_WEBHOOK_SECRET='test-n8n-secret')
    def test_invalid_signature_returns_401(self):
        payload = {
            'idempotency_key': 'test-event-1',
            'workflow': 'admin_alert',
            'status': 'completed',
        }
        response = self.client.post(
            '/api/automation/n8n/callback/',
            payload,
            format='json',
            HTTP_X_ILOGIC_TIMESTAMP=str(int(time.time())),
            HTTP_X_ILOGIC_SIGNATURE='sha256=invalid',
            HTTP_X_ILOGIC_IDEMPOTENCY_KEY='test-event-1',
        )
        self.assertEqual(response.status_code, 401)
        self.assertEqual(response.data['code'], 'invalid_signature')

    @override_settings(
        N8N_WEBHOOK_SECRET='test-n8n-secret',
        N8N_CALLBACK_TIMESTAMP_TOLERANCE_SECONDS=300,
    )
    def test_replayed_callback_timestamp_is_rejected(self):
        payload = {
            'idempotency_key': 'test-event-2',
            'workflow': 'admin_alert',
            'status': 'completed',
        }
        headers = self._headers(payload, timestamp=int(time.time()) - 600)
        response = self.client.post(
            '/api/automation/n8n/callback/',
            json.dumps(payload, separators=(',', ':')),
            **headers,
        )
        self.assertEqual(response.status_code, 401)
        self.assertEqual(response.data['code'], 'replayed_request')

    @override_settings(
        N8N_WEBHOOK_SECRET='test-n8n-secret',
        N8N_CALLBACK_TIMESTAMP_TOLERANCE_SECONDS=300,
    )
    def test_duplicate_callback_is_rejected_after_first_completion(self):
        payload = {
            'idempotency_key': 'test-event-3',
            'workflow': 'admin_alert',
            'event': 'admin_alert',
            'status': 'completed',
            'result': {'delivered': True},
        }
        headers = self._headers(payload)
        first = self.client.post(
            '/api/automation/n8n/callback/',
            json.dumps(payload, separators=(',', ':')),
            **headers,
        )
        second = self.client.post(
            '/api/automation/n8n/callback/',
            json.dumps(payload, separators=(',', ':')),
            **headers,
        )
        self.assertEqual(first.status_code, 200)
        self.assertEqual(second.status_code, 409)
        self.assertEqual(WorkflowExecutionLog.objects.count(), 1)

    def test_same_n8n_event_sent_twice_runs_only_once(self):
        WorkflowExecutionLog.objects.create(
            idempotency_key='test-event-4',
            workflow='admin_alert',
            event='admin_alert',
            status='sent',
            payload={'value': 1},
        )
        from apps.automation.n8n_client import n8n_client

        result = n8n_client.send(
            'admin_alert',
            'admin_alert',
            'test-event-4',
            {'value': 1},
        )
        self.assertTrue(result['deduplicated'])
        self.assertEqual(WorkflowExecutionLog.objects.count(), 1)

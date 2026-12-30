import hashlib
import hmac
import json
import time
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

from django.conf import settings
from django.utils import timezone

from apps.automation.models import WorkflowExecutionLog


class N8NUnavailable(RuntimeError):
    pass


def sign_payload(secret, timestamp, body):
    message = f'{timestamp}.{body}'.encode('utf-8')
    return hmac.new(secret.encode('utf-8'), message, hashlib.sha256).hexdigest()


def verify_signature(secret, timestamp, body, signature):
    try:
        timestamp_value = int(timestamp)
    except (TypeError, ValueError):
        return False
    supplied = signature.removeprefix('sha256=').strip().lower()
    expected = sign_payload(secret, timestamp_value, body if isinstance(body, str) else body.decode('utf-8'))
    return hmac.compare_digest(supplied, expected)


class N8NClient:
    def send(self, workflow, event, idempotency_key, payload):
        log, created = WorkflowExecutionLog.objects.get_or_create(
            idempotency_key=idempotency_key,
            defaults={
                'workflow': workflow,
                'event': event,
                'payload': payload,
                'status': 'pending',
            },
        )
        if not created and log.status in ('sent', 'completed'):
            return {'ok': True, 'deduplicated': True, 'idempotency_key': idempotency_key}

        log.workflow = workflow
        log.event = event
        log.payload = payload
        log.status = 'pending'
        log.error = ''
        log.save(update_fields=[
            'workflow', 'event', 'payload', 'status', 'error', 'updated_at',
        ])

        url = getattr(settings, 'N8N_WEBHOOK_BASE_URL', '').rstrip('/')
        secret = getattr(settings, 'N8N_WEBHOOK_SECRET', '')
        if not url or not secret:
            log.status = 'disabled'
            log.error = ''
            log.save(update_fields=['status', 'error', 'updated_at'])
            return {
                'ok': False,
                'disabled': True,
                'idempotency_key': idempotency_key,
            }

        body = json.dumps(payload, ensure_ascii=False, separators=(',', ':'))
        timestamp = str(int(time.time()))
        signature = sign_payload(secret, timestamp, body)
        request = Request(
            f'{url}/{workflow}',
            data=body.encode('utf-8'),
            method='POST',
            headers={
                'Content-Type': 'application/json',
                'Accept': 'application/json',
                'X-iLogic-Timestamp': timestamp,
                'X-iLogic-Signature': f'sha256={signature}',
                'X-iLogic-Idempotency-Key': idempotency_key,
            },
        )
        try:
            with urlopen(
                request,
                timeout=getattr(settings, 'N8N_WEBHOOK_TIMEOUT_SECONDS', 20),
            ) as response:
                response_status = response.status
                response_body = response.read().decode('utf-8')
        except HTTPError as exc:
            response_status = exc.code
            response_body = exc.read().decode('utf-8', errors='replace')
        except (URLError, TimeoutError) as exc:
            log.status = 'disabled'
            log.error = ''
            log.response_status = None
            log.save(update_fields=[
                'status', 'error', 'response_status', 'updated_at',
            ])
            return {
                'ok': False,
                'disabled': True,
                'idempotency_key': idempotency_key,
            }

        if 200 <= response_status < 300:
            log.status = 'sent'
            log.response_status = response_status
            log.result = {'response': response_body[:5000]}
            log.save(update_fields=[
                'status', 'response_status', 'result', 'updated_at',
            ])
            return {'ok': True, 'deduplicated': False, 'idempotency_key': idempotency_key}

        log.status = 'failed'
        log.response_status = response_status
        log.error = response_body[:8000]
        log.save(update_fields=[
            'status', 'response_status', 'error', 'updated_at',
        ])
        raise N8NUnavailable(
            f'n8n webhook returned HTTP {response_status}.'
        )


n8n_client = N8NClient()

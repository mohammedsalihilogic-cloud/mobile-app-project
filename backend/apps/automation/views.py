import json

from django.conf import settings
from django.utils import timezone
from django.utils.dateparse import parse_datetime
from rest_framework import status
from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import AllowAny, IsAdminUser, IsAuthenticated
from rest_framework.response import Response

from .n8n_client import verify_signature

from .models import TaskExecutionLog, WorkflowExecutionLog


@api_view(['GET'])
@permission_classes([IsAuthenticated, IsAdminUser])
def task_logs(request):
    raw_limit = request.query_params.get('limit', '50')
    if not raw_limit.isdigit():
        return Response(
            {'detail': 'limit must be an integer between 1 and 100.'},
            status=status.HTTP_400_BAD_REQUEST,
        )
    limit = int(raw_limit)
    if not 1 <= limit <= 100:
        return Response(
            {'detail': 'limit must be an integer between 1 and 100.'},
            status=status.HTTP_400_BAD_REQUEST,
        )

    queryset = TaskExecutionLog.objects.all()
    task_name = request.query_params.get('task_name')
    if task_name:
        queryset = queryset.filter(task_name=task_name[:255])
    task_status = request.query_params.get('status')
    if task_status:
        queryset = queryset.filter(status=task_status)
    after_value = request.query_params.get('after')
    if after_value:
        after = parse_datetime(after_value)
        if after is None:
            return Response(
                {'detail': 'after must be a valid ISO-8601 datetime.'},
                status=status.HTTP_400_BAD_REQUEST,
            )
        queryset = queryset.filter(started_at__gte=after)

    rows = queryset.order_by('-started_at')[:limit]
    return Response([{
        'id': row.pk,
        'celery_task_id': row.celery_task_id,
        'task_name': row.task_name,
        'status': row.status,
        'started_at': row.started_at.isoformat(),
        'ended_at': row.ended_at.isoformat() if row.ended_at else None,
        'error': row.error,
        'retries': row.retries,
    } for row in rows])


@api_view(['POST'])
@permission_classes([AllowAny])
def n8n_callback(request):
    secret = getattr(settings, 'N8N_WEBHOOK_SECRET', '')
    timestamp = request.headers.get('X-iLogic-Timestamp', '')
    signature = request.headers.get('X-iLogic-Signature', '')
    raw_body = request.body
    if not secret or not verify_signature(secret, timestamp, raw_body, signature):
        return Response(
            {'detail': 'Invalid webhook signature.', 'code': 'invalid_signature'},
            status=status.HTTP_401_UNAUTHORIZED,
        )

    try:
        timestamp_value = int(timestamp)
    except (TypeError, ValueError):
        return Response(
            {'detail': 'Invalid webhook timestamp.', 'code': 'invalid_timestamp'},
            status=status.HTTP_401_UNAUTHORIZED,
        )
    tolerance = getattr(
        settings,
        'N8N_CALLBACK_TIMESTAMP_TOLERANCE_SECONDS',
        300,
    )
    if abs(timezone.now().timestamp() - timestamp_value) > tolerance:
        return Response(
            {'detail': 'Webhook timestamp is outside the replay window.',
             'code': 'replayed_request'},
            status=status.HTTP_401_UNAUTHORIZED,
        )

    try:
        payload = json.loads(raw_body.decode('utf-8'))
    except (UnicodeDecodeError, json.JSONDecodeError):
        return Response(
            {'detail': 'Callback body must be valid JSON.', 'code': 'invalid_json'},
            status=status.HTTP_400_BAD_REQUEST,
        )
    idempotency_key = (
        request.headers.get('X-iLogic-Idempotency-Key')
        or payload.get('idempotency_key')
    )
    if not isinstance(idempotency_key, str) or not idempotency_key.strip():
        return Response(
            {'detail': 'idempotency_key is required.', 'code': 'missing_idempotency_key'},
            status=status.HTTP_400_BAD_REQUEST,
        )
    idempotency_key = idempotency_key.strip()[:180]

    existing = WorkflowExecutionLog.objects.filter(
        idempotency_key=idempotency_key,
    ).first()
    if existing is not None and existing.status in ('completed', 'duplicate'):
        return Response(
            {'detail': 'Duplicate workflow callback was rejected.',
             'code': 'duplicate_callback'},
            status=status.HTTP_409_CONFLICT,
        )

    workflow = str(payload.get('workflow') or 'unknown')[:100]
    event = str(payload.get('event') or 'n8n_callback')[:100]
    callback_status = str(payload.get('status') or 'completed')
    if callback_status not in ('completed', 'failed'):
        callback_status = 'failed'

    if existing is None:
        log = WorkflowExecutionLog.objects.create(
            idempotency_key=idempotency_key,
            workflow=workflow,
            event=event,
            direction='n8n_to_django',
            status=callback_status,
            payload=payload,
            response_status=200,
            result=payload.get('result', {}),
            error=str(payload.get('error', ''))[:8000],
            completed_at=timezone.now(),
        )
    else:
        log = existing
        log.direction = 'n8n_to_django'
        log.workflow = workflow
        log.event = event
        log.status = callback_status
        log.payload = payload
        log.response_status = 200
        log.result = payload.get('result', {})
        log.error = str(payload.get('error', ''))[:8000]
        log.completed_at = timezone.now()
        log.save(update_fields=[
            'direction', 'workflow', 'event', 'status', 'payload',
            'response_status', 'result', 'error', 'completed_at', 'updated_at',
        ])

    return Response({
        'status': 'logged',
        'execution_id': log.pk,
        'workflow': log.workflow,
        'idempotency_key': log.idempotency_key,
    })


@api_view(['GET'])
@permission_classes([IsAuthenticated, IsAdminUser])
def n8n_workflow_logs(request):
    raw_limit = request.query_params.get('limit', '50')
    if not raw_limit.isdigit():
        return Response(
            {'detail': 'limit must be an integer between 1 and 100.'},
            status=status.HTTP_400_BAD_REQUEST,
        )
    limit = int(raw_limit)
    if not 1 <= limit <= 100:
        return Response(
            {'detail': 'limit must be an integer between 1 and 100.'},
            status=status.HTTP_400_BAD_REQUEST,
        )
    queryset = WorkflowExecutionLog.objects.all()
    workflow = request.query_params.get('workflow')
    if workflow:
        queryset = queryset.filter(workflow=workflow[:100])
    status_filter = request.query_params.get('status')
    if status_filter:
        queryset = queryset.filter(status=status_filter[:20])

    rows = queryset.order_by('-created_at')[:limit]
    return Response([{
        'id': row.pk,
        'idempotency_key': row.idempotency_key,
        'workflow': row.workflow,
        'event': row.event,
        'direction': row.direction,
        'status': row.status,
        'payload': row.payload,
        'response_status': row.response_status,
        'result': row.result,
        'error': row.error,
        'created_at': row.created_at.isoformat(),
        'updated_at': row.updated_at.isoformat(),
        'completed_at': row.completed_at.isoformat() if row.completed_at else None,
    } for row in rows])

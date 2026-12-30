import time
from datetime import date
from uuid import uuid4

from django.conf import settings
from rest_framework import status
from rest_framework.decorators import (
    api_view,
    permission_classes,
    throttle_classes,
)
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response

from api.models import Customer, Employee, Intern
from services.ai_provider import AIProviderUnavailable, active_model
from services.grok_service import grok_service

from .models import AIAuditLog, AIChatHistory
from .permissions import IsAIStaffMember
from .serializers import (
    ChatInputSerializer,
    ExtractInputSerializer,
    QueryInputSerializer,
    SummarizeInputSerializer,
    TextInputSerializer,
)
from .throttles import AIAssistantUserThrottle


class InvalidQueryPlan(ValueError):
    pass


QUERY_DATASETS = {
    'customers': {
        'model': Customer,
        'text_fields': {
            'company_name', 'product', 'status', 'city', 'business_type',
        },
        'date_fields': {'licence_expiry', 'amc_expiry'},
        'result_fields': [
            'company_name', 'product', 'status', 'city',
            'licence_expiry', 'amc_expiry',
        ],
    },
    'employees': {
        'model': Employee,
        'text_fields': {
            'employee_name', 'employee_code', 'job_role', 'college',
            'highest_qualification', 'skill_level',
        },
        'date_fields': set(),
        'result_fields': [
            'employee_name', 'employee_code', 'job_role', 'college', 'skill_level',
        ],
    },
    'interns': {
        'model': Intern,
        'text_fields': {
            'intern_name', 'intern_code', 'college', 'department', 'domain',
            'skill_level', 'status',
        },
        'date_fields': set(),
        'result_fields': [
            'intern_name', 'intern_code', 'domain', 'project_name', 'status',
            'skill_level',
        ],
    },
}


def _audited(request, endpoint, operation):
    started = time.monotonic()
    response = None
    try:
        try:
            response = operation()
        except AIProviderUnavailable:
            response = Response(
                {
                    'detail': 'Local AI is unavailable. Start Ollama and verify the configured model.',
                    'code': 'ai_provider_unavailable',
                },
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        return response
    finally:
        AIAuditLog.objects.create(
            user=request.user if request.user.is_authenticated else None,
            endpoint=endpoint,
            status_code=response.status_code if response is not None else 500,
            duration_ms=max(0, int((time.monotonic() - started) * 1000)),
            model=active_model(),
        )


def _structured_response(result):
    if not result['ok']:
        return Response(
            {
                'detail': 'The model returned invalid structured output.',
                'code': result['error'],
                'raw_text': result['raw_text'],
            },
            status=status.HTTP_502_BAD_GATEWAY,
        )
    return Response(result['data'])


def _parse(serializer_class, request):
    serializer = serializer_class(data=request.data)
    if not serializer.is_valid():
        return None, Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)
    return serializer.validated_data, None


def _compile_query_filters(dataset, filters):
    config = QUERY_DATASETS.get(dataset)
    if config is None or not isinstance(filters, list) or len(filters) > 5:
        raise InvalidQueryPlan('Unsupported dataset or filters.')

    query_filters = {}
    for item in filters:
        if not isinstance(item, dict):
            raise InvalidQueryPlan('Each filter must be an object.')
        field = item.get('field')
        operator = item.get('operator')
        value = item.get('value')
        if not isinstance(value, str) or not value.strip() or len(value) > 150:
            raise InvalidQueryPlan('Filter value is invalid.')
        text_field = field in config['text_fields']
        date_field = field in config['date_fields']
        if not (text_field or date_field):
            raise InvalidQueryPlan('Filter field is not allowed for this dataset.')

        if operator == 'contains' and text_field:
            lookup, value = 'icontains', value.strip()
        elif operator == 'equals':
            lookup = 'exact'
            value = value.strip()
            if date_field:
                try:
                    value = date.fromisoformat(value)
                except ValueError as exc:
                    raise InvalidQueryPlan('Date filters must use YYYY-MM-DD.') from exc
        elif operator in ('before', 'after') and date_field:
            lookup = 'lt' if operator == 'before' else 'gt'
            try:
                value = date.fromisoformat(value.strip())
            except ValueError as exc:
                raise InvalidQueryPlan('Date filters must use YYYY-MM-DD.') from exc
        else:
            raise InvalidQueryPlan('Filter operator is not allowed for this field.')

        query_filters[f'{field}__{lookup}'] = value
    return query_filters


def _execute_query_plan(plan):
    if (
        not isinstance(plan, dict)
        or plan.get('dataset') not in QUERY_DATASETS
        or isinstance(plan.get('limit'), bool)
        or not isinstance(plan.get('limit'), int)
        or not 1 <= plan['limit'] <= 50
    ):
        raise InvalidQueryPlan('Query plan is invalid.')

    config = QUERY_DATASETS[plan['dataset']]
    query_filters = _compile_query_filters(plan['dataset'], plan.get('filters'))
    results = list(
        config['model'].objects
        .filter(**query_filters)
        .order_by('-id')
        .values(*config['result_fields'])[:plan['limit']]
    )
    return {
        'dataset': plan['dataset'],
        'intent': plan.get('intent', ''),
        'results': results,
    }


@api_view(['POST'])
@permission_classes([IsAuthenticated, IsAIStaffMember])
@throttle_classes([AIAssistantUserThrottle])
def chat(request):
    def operation():
        data, error = _parse(ChatInputSerializer, request)
        if error:
            return error

        conversation_id = data.get('conversation_id') or uuid4()
        previous = list(
            AIChatHistory.objects
            .filter(user=request.user, conversation_id=conversation_id)
            .order_by('-created_at')[:4]
        )
        previous.reverse()
        history = []
        for item in previous:
            history.extend([
                {'role': 'user', 'content': item.message},
                {'role': 'assistant', 'content': item.response},
            ])

        result = grok_service.chat(data['message'], history=history)
        AIChatHistory.objects.create(
            user=request.user,
            conversation_id=conversation_id,
            message=data['message'],
            response=result['reply'],
            language=result['language'],
            model=result['model'],
        )
        return Response({
            'conversation_id': conversation_id,
            'reply': result['reply'],
            'language': result['language'],
        })

    return _audited(request, 'chat', operation)


@api_view(['POST'])
@permission_classes([IsAuthenticated, IsAIStaffMember])
@throttle_classes([AIAssistantUserThrottle])
def resume_analyze(request):
    def operation():
        data, error = _parse(TextInputSerializer, request)
        if error:
            return error
        return _structured_response(grok_service.analyze_resume(data['text']))

    return _audited(request, 'resume-analyze', operation)


@api_view(['POST'])
@permission_classes([IsAuthenticated, IsAIStaffMember])
@throttle_classes([AIAssistantUserThrottle])
def extract(request):
    def operation():
        data, error = _parse(ExtractInputSerializer, request)
        if error:
            return error
        return _structured_response(grok_service.extract_customer_info(data['text']))

    return _audited(request, 'extract', operation)


@api_view(['POST'])
@permission_classes([IsAuthenticated, IsAIStaffMember])
@throttle_classes([AIAssistantUserThrottle])
def summarize(request):
    def operation():
        data, error = _parse(SummarizeInputSerializer, request)
        if error:
            return error
        if data['kind'] == 'report':
            return _structured_response(grok_service.generate_report(data['text']))
        return Response(grok_service.summarize(data['text']))

    return _audited(request, 'summarize', operation)


@api_view(['POST'])
@permission_classes([IsAuthenticated, IsAIStaffMember])
@throttle_classes([AIAssistantUserThrottle])
def natural_language_query(request):
    def operation():
        data, error = _parse(QueryInputSerializer, request)
        if error:
            return error
        role = 'staff_manager' if request.user.is_staff else 'superuser'
        result = grok_service.natural_language_query(data['question'], role)
        if not result['ok']:
            return _structured_response(result)
        try:
            query_result = _execute_query_plan(result['data'])
        except InvalidQueryPlan:
            return Response(
                {
                    'detail': 'The model returned a query plan outside the read-only allowlist.',
                    'code': 'invalid_query_plan',
                    'raw_text': result.get('raw_text', ''),
                },
                status=status.HTTP_502_BAD_GATEWAY,
            )
        return Response(query_result)

    return _audited(request, 'query', operation)

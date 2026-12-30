import json
import re
import urllib.error
import urllib.request
from collections import defaultdict
from datetime import datetime
from decimal import Decimal
from statistics import median
from difflib import SequenceMatcher

from django.conf import settings
from django.db import transaction
from django.db.models import Q
from django.utils import timezone
from rest_framework import status
from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response

from .ai_service import (
    AIFeatureDisabled,
    AIServiceError,
    complete_ai,
    feature_enabled,
    load_prompt,
    quota_status,
    save_quota_settings,
)
from .models import (
    AIDeliveryLog,
    AIContactConsent,
    AIFeatureFlag,
    AIOutputDraft,
    AINotification,
    AINotificationRead,
    AIScheduledJob,
    Customer,
    Employee,
    Intern,
    Record,
)
from .permissions import IsAdminOnly, IsStaffOrAdmin

FEATURES = {
    'autofill': 'AI auto-fill',
    'document_analyzer': 'Document analyzer',
    'resume_analyzer': 'Resume analyzer',
    'smart_search': 'Smart search',
    'assistant': 'Office assistant',
    'content_generation': 'Content generation',
    'daily_report': 'Daily report generator',
    'customer_follow_up': 'Customer follow-up drafts',
    'intern_summary': 'Intern progress summaries',
    'business_email': 'Business email drafts',
    'meeting_notes': 'Meeting notes summaries',
    'voice_assistant': 'English and Tamil voice notes',
    'enquiry_classification': 'Enquiry classification',
    'task_assignment': 'Task assignment suggestions',
    'skill_gap': 'Skill gap analysis',
    'business_recommendations': 'Business recommendations',
    'duplicate_detection': 'Duplicate detection',
    'analytics': 'Business insights',
    'reminders': 'Expiry and payment reminders',
    'whatsapp': 'WhatsApp approval queue',
    'llm_test': 'LLM connection test',
}

ENTITY_SEARCH = {
    'customers': (Customer, (
        'company_name', 'client_code', 'contact_person', 'phone', 'whatsapp',
        'email', 'product', 'city', 'state', 'status', 'priority',
        'account_manager', 'gst_number',
    )),
    'employees': (Employee, (
        'employee_name', 'employee_code', 'phone', 'email', 'job_role',
        'college', 'department', 'employment_status', 'employment_type',
        'reporting_manager',
    )),
    'interns': (Intern, (
        'intern_name', 'intern_code', 'phone', 'email', 'college', 'domain',
        'project_name', 'department', 'status', 'work_mode', 'register_number',
    )),
}


@api_view(['GET', 'POST'])
@permission_classes([IsAuthenticated, IsAdminOnly])
def ai_quota_settings(request):
    if not request.user.is_staff:
        return _error('Only staff admins can view or edit API quota settings.', status.HTTP_403_FORBIDDEN)
    if request.method == 'GET':
        return Response(quota_status())
    try:
        result = save_quota_settings(request.data)
    except ValueError as error:
        return _error(str(error))
    return Response(result)


def _pending(customer):
    return (customer.purchase_amount or Decimal('0')) - (customer.received_amount or Decimal('0'))


def _error(message, code=status.HTTP_400_BAD_REQUEST):
    return Response({'detail': message}, status=code)


def _positive_id(value):
    if isinstance(value, bool) or (isinstance(value, float) and not value.is_integer()):
        return None
    try:
        result = int(value)
    except (TypeError, ValueError):
        return None
    return result if result > 0 else None


def _display_source(entity, obj):
    if entity == 'customers':
        return {
            'type': 'customer',
            'id': obj.pk,
            'name': obj.company_name,
            'phone': obj.phone or '',
            'email': obj.email or '',
            'product': obj.product or '',
            'status': obj.status or '',
            'outstanding': str(_pending(obj)),
        }
    if entity == 'employees':
        return {
            'type': 'employee',
            'id': obj.pk,
            'name': obj.employee_name,
            'phone': obj.phone or '',
            'email': obj.email or '',
            'role': obj.job_role or '',
        }
    return {
        'type': 'intern',
        'id': obj.pk,
        'name': obj.intern_name,
        'phone': obj.phone or '',
        'email': obj.email or '',
        'domain': obj.domain or '',
        'project': obj.project_name or '',
    }


def _search_records(query, entity='all', limit=30):
    words = [word for word in re.findall(r'[\w@.-]+', query) if len(word) > 1][:8]
    if not words:
        if entity != 'all':
            model, _ = ENTITY_SEARCH[entity]
            return [
                _display_source(entity, obj)
                for obj in model.objects.order_by('-id')[:limit]
            ]
        return []
    entities = ENTITY_SEARCH if entity == 'all' else {entity: ENTITY_SEARCH[entity]}
    results = []
    for name, (model, fields) in entities.items():
        condition = Q()
        for word in words:
            word_condition = Q()
            for field in fields:
                word_condition |= Q(**{f'{field}__icontains': word})
            condition &= word_condition
        for obj in model.objects.filter(condition).order_by('-id')[:limit]:
            results.append(_display_source(name, obj))
    for record in Record.objects.filter(text__icontains=words[0]).order_by('-id')[:limit]:
        if len(words) == 1 or all(word.casefold() in record.text.casefold() for word in words[1:]):
            results.append({
                'type': 'record',
                'id': record.pk,
                'entity': record.entity,
                'entity_id': record.entity_id,
                'category': record.category,
                'text': record.text[:500],
            })
    return results[:limit]


def _fallback_search_plan(query):
    stop_words = {
        'a', 'an', 'and', 'are', 'can', 'do', 'does', 'for', 'from', 'find',
        'get', 'give', 'how', 'i', 'in', 'is', 'list', 'me', 'of', 'on',
        'please', 'show', 'the', 'to', 'what', 'when', 'where', 'which',
        'who', 'with', 'all',
    }
    aliases = {
        'customer': 'customers', 'customers': 'customers', 'client': 'customers',
        'clients': 'customers', 'employee': 'employees', 'employees': 'employees',
        'staff': 'employees', 'intern': 'interns', 'interns': 'interns',
        'trainee': 'interns', 'trainees': 'interns',
    }
    words = re.findall(r'[\w@.-]+', query)
    entity = next((aliases[word.casefold()] for word in words if word.casefold() in aliases), 'all')
    terms = [
        word for word in words
        if len(word) > 1
        and word.casefold() not in stop_words
        and word.casefold() not in aliases
    ][:5]
    return {'entity': entity, 'terms': terms, 'mode': 'rules'}


def _search_plan(query, user, requested_entity='all'):
    fallback = _fallback_search_plan(query)
    if requested_entity != 'all':
        fallback['entity'] = requested_entity
    if not feature_enabled('smart_search'):
        return fallback
    try:
        result = complete_ai(
            'smart_search', load_prompt('search'), query,
            user=user, max_tokens=160)
        match = re.search(r'\{.*\}', result.text, re.S)
        plan = json.loads(match.group(0)) if match else {}
        if not isinstance(plan, dict):
            return fallback
        entity = plan.get('entity')
        terms = plan.get('terms')
        if entity not in ENTITY_SEARCH and entity != 'all':
            return fallback
        if not isinstance(terms, list):
            return fallback
        clean_terms = []
        for value in terms[:5]:
            if isinstance(value, str):
                clean_terms.extend(re.findall(r'[\w@.-]+', value)[:2])
        clean_terms = [term[:60] for term in clean_terms if len(term) > 1][:5]
        if not clean_terms:
            return fallback
        if requested_entity != 'all':
            entity = requested_entity
        return {'entity': entity, 'terms': clean_terms, 'mode': 'ai'}
    except (AIServiceError, ValueError, TypeError):
        return fallback


@api_view(['GET', 'PATCH'])
@permission_classes([IsAuthenticated, IsStaffOrAdmin])
def ai_features(request):
    if request.method == 'GET':
        return Response([
            {
                'key': key,
                'name': name,
                'enabled': feature_enabled(key),
            }
            for key, name in FEATURES.items()
        ])
    if not request.user.is_superuser:
        return _error('Only an administrator can change AI feature settings.', status.HTTP_403_FORBIDDEN)
    key = request.data.get('feature')
    enabled = request.data.get('enabled')
    if not isinstance(key, str) or key not in FEATURES or not isinstance(enabled, bool):
        return _error('Provide a valid feature and a boolean enabled value.')
    AIFeatureFlag.objects.update_or_create(
        feature=key,
        defaults={'enabled': enabled, 'updated_by': request.user},
    )
    return Response({'feature': key, 'enabled': enabled})


@api_view(['POST'])
@permission_classes([IsAuthenticated, IsAdminOnly])
def llm_test(request):
    if not request.user.is_staff:
        return _error('Only a staff manager can test the AI connection.', status.HTTP_403_FORBIDDEN)
    try:
        result = complete_ai(
            'llm_test',
            'Return a short connection confirmation. Do not include secrets.',
            'Reply with: iLogic AI connection is working.',
            user=request.user,
            max_tokens=60,
        )
    except AIServiceError as error:
        code = status.HTTP_403_FORBIDDEN if isinstance(error, AIFeatureDisabled) else status.HTTP_503_SERVICE_UNAVAILABLE
        return Response({'detail': str(error), 'code': error.code}, status=code)
    return Response({'ok': True, 'model': result.model, 'message': result.text})


@api_view(['GET'])
@permission_classes([IsAuthenticated, IsStaffOrAdmin])
def smart_search(request):
    query = (request.query_params.get('q') or '').strip()[:300]
    entity = (request.query_params.get('entity') or 'all').strip().lower()
    if entity != 'all' and entity not in ENTITY_SEARCH:
        return _error('entity must be all, customers, employees or interns.')
    if not query:
        return _error('Enter a search phrase.')
    if not feature_enabled('smart_search'):
        return Response({'detail': 'Smart search is disabled.'}, status=status.HTTP_403_FORBIDDEN)
    plan = _search_plan(query, request.user, entity)
    return Response({
        'query': query,
        'query_mode': plan['mode'],
        'results': _search_records(' '.join(plan['terms']), plan['entity']),
    })


@api_view(['POST'])
@permission_classes([IsAuthenticated, IsStaffOrAdmin])
def office_assistant(request):
    question = request.data.get('question')
    if not isinstance(question, str):
        return _error('question must be text.')
    question = question.strip()[:1000]
    if not question:
        return _error('Enter a question for the office assistant.')
    if not feature_enabled('assistant'):
        return Response({'detail': 'The office assistant is disabled.'}, status=status.HTTP_403_FORBIDDEN)
    plan = _search_plan(question, request.user)
    sources = _search_records(' '.join(plan['terms']), plan['entity'], limit=12)
    prompt = f'Question:\n{question}\n\nSource records (JSON):\n{json.dumps(sources, ensure_ascii=False)}'
    mode = 'rules'
    answer = (
        f'I found {len(sources)} matching source record(s). '
        'Review the source list; I could not produce an AI answer while the AI service is unavailable.'
        if sources else 'I could not find matching records for that question.'
    )
    try:
        result = complete_ai(
            'assistant', load_prompt('assistant'), prompt,
            user=request.user, max_tokens=800)
        answer = result.text
        mode = 'ai'
    except AIFeatureDisabled:
        return Response({'detail': 'The office assistant is disabled.'}, status=status.HTTP_403_FORBIDDEN)
    except AIServiceError:
        pass
    return Response({
        'answer': answer,
        'mode': mode,
        'suggestion_only': True,
        'sources': sources,
    })


def _customer_context(customer):
    return {
        'id': customer.pk,
        'company': customer.company_name,
        'contact': customer.contact_person or '',
        'product': customer.product or '',
        'status': customer.status or '',
        'outstanding_amount': str(_pending(customer)),
        'licence_expiry': customer.licence_expiry.isoformat() if customer.licence_expiry else '',
        'amc_expiry': customer.amc_expiry.isoformat() if customer.amc_expiry else '',
    }


def _intern_context(intern):
    return {
        'name': intern.intern_name,
        'domain': intern.domain or '',
        'project': intern.project_name or '',
        'skills': intern.skills or '',
        'attendance_percentage': str(intern.attendance_percentage or ''),
        'performance_rating': intern.performance_rating or '',
        'feedback': intern.feedback or '',
        'status': intern.status or '',
    }


def _skill_names(value):
    if not value:
        return []
    try:
        parsed = json.loads(value)
    except (TypeError, ValueError):
        parsed = None
    if isinstance(parsed, list):
        return [
            str(item.get('name', '')).strip()
            for item in parsed
            if isinstance(item, dict) and item.get('name')
        ]
    return [skill.strip() for skill in str(value).split(',') if skill.strip()]


def _fallback_draft(action, facts, request_text):
    if action == 'customer_follow_up':
        company = facts.get('company', 'the customer')
        return (
            f'Dear {facts.get("contact") or company},\n\n'
            f'We are following up regarding {facts.get("product") or "your account"}. '
            f'Our records show an outstanding amount of {facts.get("outstanding_amount", "0")}. '
            'Please let us know if you would like to discuss this.\n\nRegards,\niLogic Tech'
        )
    if action == 'daily_report':
        records = facts.get('records', [])
        detail = '\n'.join(
            f"- {item['category']} ({item['entity']} #{item['entity_id']}): {item['text']}"
            for item in records
        )
        return (
            f"Today's office summary: {facts.get('record_count', 0)} history record(s) were added. "
            f"Current totals: {facts.get('customer_count', 0)} customers, "
            f"{facts.get('employee_count', 0)} employees, and {facts.get('intern_count', 0)} interns. "
            f"Outstanding customer balance: {facts.get('outstanding_total', '0')}."
            + (f'\nRecent records:\n{detail}' if detail else '')
        )
    if action == 'intern_summary':
        return (
            f"{facts.get('name', 'Intern')}: domain {facts.get('domain') or 'not recorded'}; "
            f"project {facts.get('project') or 'not recorded'}; "
            f"attendance {facts.get('attendance_percentage') or 'not recorded'}; "
            f"performance {facts.get('performance_rating') or 'not recorded'}. "
            f"Recorded feedback: {facts.get('feedback') or 'none'}."
        )
    if action == 'enquiry_classification':
        text = request_text.casefold()
        category = 'billing' if any(word in text for word in ('payment', 'invoice', 'refund', 'bill')) else (
            'technical support' if any(word in text for word in ('error', 'not working', 'issue', 'bug')) else 'sales / general')
        priority = 'high' if any(word in text for word in ('urgent', 'blocked', 'outage', 'cannot work')) else 'normal'
        return f'Category: {category}\nPriority: {priority}\nOwner: manual review\nConfidence: low (rule-based fallback).'
    if action == 'meeting_notes':
        lines = [line.strip() for line in request_text.splitlines() if line.strip()]
        actions = [
            line for line in lines
            if re.match(r'^(action|todo|to-do)\s*:', line, re.I)
            or line.startswith(('- [ ]', 'ACTION:'))
        ]
        summary = [line for line in lines if line not in actions]
        action_lines = actions or ['No explicitly marked action items found in the notes.']
        return (
            'Summary (based only on supplied notes):\n'
            + ('; '.join(summary[:8]) or 'No summary details supplied.')
            + '\n\nAction items (assignee and due date only when stated):\n'
            + '\n'.join(f'- {line}' for line in action_lines[:20])
        )
    if action == 'business_email':
        return (
            'Subject: [Add subject]\n\n'
            'Hello,\n\n'
            f'{request_text or "[Add the purpose and factual details for this email.]"}'
            '\n\nRegards,\niLogic Tech'
        )
    if action == 'task_assignment':
        request = request_text.casefold()
        scored = []
        for employee in facts.get('employees', []):
            skills = [skill.casefold() for skill in employee['skills']]
            score = sum(1 for word in re.findall(r'[a-z0-9+#.-]+', request) if word in skills)
            if score:
                scored.append((score, employee))
        scored.sort(key=lambda item: (-item[0], item[1]['name']))
        if not scored:
            return 'No clear skill match was found in the saved employee skills. Review workload and assign manually.'
        return (
            'Skill-match suggestions (workload data is unavailable; manager must review):\n'
            + '\n'.join(f"- {row['name']} ({row['role'] or 'role not recorded'}): {score} matching skill(s)"
                        for score, row in scored[:5])
        )
    if action == 'skill_gap':
        requested = set(re.findall(r'[a-z0-9+#.-]+', request_text.casefold()))
        available = {
            skill.casefold()
            for employee in facts.get('employees', [])
            for skill in employee['skills']
        }
        missing = sorted(requested - available)
        if not missing:
            return 'No clear skill gaps could be determined from the provided role and saved employee skills.'
        return 'Potential skill gaps to review: ' + ', '.join(missing)
    if action == 'business_recommendations':
        items = facts.get('recommendations', [])
        return (
            'Rule-based items for manager review:\n'
            + ('\n'.join(f'- {item}' for item in items) if items else '- No urgent rule-based action was identified.')
        )
    return 'No draft was generated. Add more source details and try again.'


@api_view(['POST'])
@permission_classes([IsAuthenticated, IsStaffOrAdmin])
def generate_draft(request):
    action_value = request.data.get('action')
    text_value = request.data.get('text', '')
    if not isinstance(action_value, str) or not isinstance(text_value, str):
        return _error('action and text must be strings.')
    action = action_value.strip().lower()
    request_text = text_value.strip()[:12000]
    actions = {
        'daily_report', 'customer_follow_up', 'intern_summary', 'business_email',
        'meeting_notes', 'enquiry_classification', 'task_assignment',
        'skill_gap', 'business_recommendations',
    }
    if action not in actions:
        return _error('Unsupported draft action.')
    if not feature_enabled('content_generation') or not feature_enabled(action):
        return Response({'detail': 'AI content generation is disabled.'}, status=status.HTTP_403_FORBIDDEN)

    facts = {}
    if action == 'daily_report':
        today = timezone.localdate()
        records = list(Record.objects.filter(
            created_at__date=today).order_by('-created_at')[:100])
        facts = {
            'date': today.isoformat(),
            'record_count': Record.objects.filter(created_at__date=today).count(),
            'records': [{
                'entity': row.entity,
                'entity_id': row.entity_id,
                'category': row.category,
                'text': row.text[:500],
            } for row in records],
            'customer_count': Customer.objects.count(),
            'employee_count': Employee.objects.count(),
            'intern_count': Intern.objects.count(),
            'outstanding_total': str(sum((_pending(customer) for customer in Customer.objects.all()), start=Decimal('0'))),
        }
    elif action == 'customer_follow_up':
        customer_id = _positive_id(request.data.get('customer_id'))
        if customer_id is None:
            return _error('Select a valid customer record.')
        try:
            customer = Customer.objects.get(pk=customer_id)
        except Customer.DoesNotExist:
            return _error('Select a valid customer record.')
        facts = _customer_context(customer)
    elif action == 'intern_summary':
        intern_id = _positive_id(request.data.get('intern_id'))
        if intern_id is None:
            return _error('Select a valid intern record.')
        try:
            intern = Intern.objects.get(pk=intern_id)
        except Intern.DoesNotExist:
            return _error('Select a valid intern record.')
        facts = _intern_context(intern)
    elif action in ('meeting_notes', 'enquiry_classification', 'business_email') and not request_text:
        return _error('Provide the notes or facts to use in this draft.')
    elif action in ('task_assignment', 'skill_gap', 'business_recommendations'):
        employees = [{
            'name': employee.employee_name,
            'role': employee.job_role or '',
            'skills': _skill_names(employee.skills),
        } for employee in Employee.objects.order_by('id')[:200]]
        facts = {
            'request': request_text,
            'employees': employees,
            'employee_count': Employee.objects.count(),
            'intern_count': Intern.objects.count(),
            'customer_count': Customer.objects.count(),
            'open_balance_count': sum(_pending(customer) > 0 for customer in Customer.objects.all()),
            'outstanding_total': str(sum((_pending(customer) for customer in Customer.objects.all()), start=Decimal('0'))),
        }
        if action == 'business_recommendations':
            today = timezone.localdate()
            recommendations = []
            for customer in Customer.objects.all():
                amount = _pending(customer)
                if amount > 0:
                    recommendations.append(
                        f'Follow up with {customer.company_name}: outstanding amount {amount}.')
                for label, expiry in (('licence', customer.licence_expiry), ('AMC', customer.amc_expiry)):
                    if expiry and 0 <= (expiry - today).days <= 30:
                        recommendations.append(
                            f'Review {customer.company_name} {label} renewal due {expiry.isoformat()}.')
            facts['recommendations'] = recommendations[:20]
    tone_value = request.data.get('tone', 'professional')
    if not isinstance(tone_value, str):
        return _error('tone must be a string.')
    tone = tone_value.strip().lower()
    if tone not in ('professional', 'friendly', 'concise', 'formal'):
        return _error('tone must be professional, friendly, concise or formal.')
    requirements = {
        'meeting_notes': 'Include a concise summary and action items. Only include assignees and due dates explicitly written in the notes.',
        'enquiry_classification': 'Return category, priority, suggested owner, confidence and a short reason. Label it as a suggestion.',
        'task_assignment': 'Rank skill matches and explain the match. Do not assign anyone; state clearly if workload data is unavailable.',
        'skill_gap': 'Compare stated requirements to recorded skills and list possible gaps; do not infer certifications.',
        'business_email': f'Use a {tone} tone.',
        'business_recommendations': 'Separate calculated facts from recommendations and explain why each item is included.',
    }.get(action, '')
    context = {'action': action, 'facts': facts, 'request': request_text, 'requirements': requirements}
    fallback = _fallback_draft(action, facts, request_text)
    try:
        result = complete_ai(
            action, load_prompt('generation'),
            json.dumps(context, ensure_ascii=False), user=request.user,
            max_tokens=1200)
        draft, mode = result.text, 'ai'
    except AIFeatureDisabled:
        return Response({'detail': 'AI content generation is disabled.'}, status=status.HTTP_403_FORBIDDEN)
    except AIServiceError:
        draft, mode = fallback, 'rules'
    return Response({
        'action': action,
        'draft': draft,
        'mode': mode,
        'suggestion_only': True,
        'requires_approval': True,
        'why': f"Drafted for {action.replace('_', ' ')} from the supplied request and saved records; verify every detail before use.",
        'facts': facts,
    })


@api_view(['GET'])
@permission_classes([IsAuthenticated, IsStaffOrAdmin])
def business_insights(request):
    if not feature_enabled('analytics'):
        return Response({'detail': 'Business insights are disabled.'}, status=status.HTTP_403_FORBIDDEN)
    customers = list(Customer.objects.all())
    monthly = defaultdict(float)
    dated_purchases = 0
    for customer in customers:
        if customer.purchase_date and customer.purchase_amount is not None:
            monthly[customer.purchase_date.strftime('%Y-%m')] += float(customer.purchase_amount)
            dated_purchases += 1
    months = sorted(monthly)
    amounts = [monthly[month] for month in months]
    forecast = sum(amounts[-3:]) / min(len(amounts), 3) if amounts else 0
    anomalies = []
    dated_amounts = [
        (customer, float(customer.purchase_amount))
        for customer in customers
        if customer.purchase_date and customer.purchase_amount is not None
    ]
    if len(dated_amounts) >= 3:
        typical = median(amount for _, amount in dated_amounts)
        if typical > 0:
            anomalies = [{
                'customer': customer.company_name,
                'amount': round(amount, 2),
                'reason': 'More than three times the median recorded purchase amount.',
            } for customer, amount in dated_amounts if amount > typical * 3][:20]
    today = timezone.localdate()
    renewal_risks = []
    for customer in customers:
        for kind, expiry in (('licence', customer.licence_expiry), ('AMC', customer.amc_expiry)):
            if expiry is None:
                continue
            days_left = (expiry - today).days
            if days_left <= 90:
                renewal_risks.append({
                    'customer': customer.company_name,
                    'type': kind,
                    'expiry': expiry.isoformat(),
                    'days_left': days_left,
                    'risk_score': 100 if days_left < 0 else (75 if days_left <= 30 else 45),
                    'confidence': 'low',
                    'reason': 'Expiry-date rule only; historical renewal outcomes are not stored.',
                })
    data = {
        'customer_count': len(customers),
        'active_customer_count': sum((customer.status or '').casefold() == 'active' for customer in customers),
        'outstanding_total': round(sum(float(_pending(customer)) for customer in customers), 2),
        'renewals_due_30_days': sum(
            0 <= (expiry - timezone.localdate()).days <= 30
            for customer in customers
            for expiry in (customer.licence_expiry, customer.amc_expiry)
            if expiry is not None
        ),
        'historical_purchase_records': dated_purchases,
        'monthly_purchase_totals': [
            {'month': month, 'amount': round(monthly[month], 2)} for month in months[-12:]
        ],
        'unusual_transactions_for_review': anomalies,
        'renewal_risk_candidates': renewal_risks[:50],
        'forecast_next_month': round(forecast, 2),
        'confidence': 'medium' if len(months) >= 3 else 'low',
        'confidence_note': (
            'Based on a three-month moving average.'
            if len(months) >= 3 else
            'Limited dated purchase history; forecast is a simple average and should be treated cautiously.'
        ),
    }
    explanation = 'Numbers are calculated from current customer records; the forecast is a simple moving average.'
    mode = 'rules'
    try:
        result = complete_ai(
            'analytics', load_prompt('analysis'),
            f'Explain these calculated values without changing them: {json.dumps(data)}',
            user=request.user, max_tokens=400)
        explanation, mode = result.text, 'ai'
    except AIFeatureDisabled:
        return Response({'detail': 'Business insights are disabled.'}, status=status.HTTP_403_FORBIDDEN)
    except AIServiceError:
        pass
    return Response({'metrics': data, 'explanation': explanation, 'explanation_mode': mode})


def _name_for(entity, obj):
    return obj.company_name if entity == 'customers' else (
        obj.employee_name if entity == 'employees' else obj.intern_name)


@api_view(['GET'])
@permission_classes([IsAuthenticated, IsStaffOrAdmin])
def duplicate_candidates(request):
    if not feature_enabled('duplicate_detection'):
        return Response({'detail': 'Duplicate detection is disabled.'}, status=status.HTTP_403_FORBIDDEN)
    entity = (request.query_params.get('entity') or 'customers').strip().lower()
    if entity not in ('customers', 'employees'):
        return _error('Duplicate detection supports customers or employees.')
    model = Customer if entity == 'customers' else Employee
    objects = list(model.objects.order_by('id')[:251])
    truncated = len(objects) > 250
    objects = objects[:250]
    threshold = 0.82
    candidates = []
    for index, first in enumerate(objects):
        first_name = _name_for(entity, first).strip().casefold()
        if not first_name:
            continue
        for second in objects[index + 1:]:
            second_name = _name_for(entity, second).strip().casefold()
            if not second_name:
                continue
            score = SequenceMatcher(None, first_name, second_name).ratio()
            if score >= threshold:
                candidates.append({
                    'similarity': round(score, 3),
                    'review_only': True,
                    'first': {'id': first.pk, 'name': _name_for(entity, first)},
                    'second': {'id': second.pk, 'name': _name_for(entity, second)},
                })
    candidates.sort(key=lambda item: item['similarity'], reverse=True)
    return Response({
        'entity': entity,
        'candidates': candidates[:100],
        'truncated': truncated,
        'message': 'Review matches manually. No records are merged or changed.',
    })


@api_view(['GET'])
@permission_classes([IsAuthenticated, IsStaffOrAdmin])
def notifications(request):
    queryset = AINotification.objects.filter(
        Q(user=request.user) | Q(user__isnull=True)).order_by('-created_at')[:100]
    rows = list(queryset)
    read_ids = set(AINotificationRead.objects.filter(
        user=request.user,
        notification_id__in=[item.pk for item in rows],
    ).values_list('notification_id', flat=True))
    return Response([{
        'id': item.pk,
        'title': item.title,
        'body': item.body,
        'channel': item.channel,
        'status': 'read' if item.pk in read_ids else item.status,
        'entity_type': item.entity_type,
        'entity_id': item.entity_id,
        'created_at': item.created_at.isoformat(),
    } for item in queryset])


@api_view(['POST'])
@permission_classes([IsAuthenticated, IsStaffOrAdmin])
def mark_notification_read(request, pk):
    notification = AINotification.objects.filter(pk=pk).filter(
        Q(user=request.user) | Q(user__isnull=True)
    ).first()
    if notification is None:
        return _error('Notification not found.', status.HTTP_404_NOT_FOUND)
    AINotificationRead.objects.get_or_create(
        notification=notification, user=request.user)
    return Response({'id': pk, 'status': 'read'})


@api_view(['POST'])
@permission_classes([IsAuthenticated, IsStaffOrAdmin])
def schedule_reminder(request):
    if not feature_enabled('reminders'):
        return Response({'detail': 'Reminders are disabled.'}, status=status.HTTP_403_FORBIDDEN)
    kind_value = request.data.get('kind')
    if not isinstance(kind_value, str):
        return _error('kind must be payment or follow_up.')
    kind = kind_value.strip().lower()
    if kind not in ('payment', 'follow_up'):
        return _error('kind must be payment or follow_up.')
    customer_id = _positive_id(request.data.get('customer_id'))
    if customer_id is None:
        return _error('Select a valid customer record.')
    try:
        customer = Customer.objects.get(pk=customer_id)
    except Customer.DoesNotExist:
        return _error('Select a valid customer record.')
    if kind == 'payment' and _pending(customer) <= 0:
        return _error('This customer has no outstanding balance.')
    run_at = request.data.get('run_at')
    if not run_at:
        return _error('Provide run_at as an ISO-8601 datetime.')
    try:
        scheduled_for = datetime.fromisoformat(run_at.replace('Z', '+00:00'))
    except (AttributeError, ValueError):
        return _error('run_at must be a valid ISO-8601 datetime.')
    if timezone.is_naive(scheduled_for):
        scheduled_for = timezone.make_aware(scheduled_for, timezone.get_current_timezone())
    if scheduled_for <= timezone.now():
        return _error('Reminder time must be in the future.')
    dedupe_key = f'manual:{kind}:{customer.pk}:{int(scheduled_for.timestamp())}'
    with transaction.atomic():
        job, created = AIScheduledJob.objects.get_or_create(
            dedupe_key=dedupe_key,
            defaults={
                'job_type': kind,
                'scheduled_for': scheduled_for,
                'payload': {'customer_id': customer.pk, 'requested_by': request.user.pk},
            },
        )
        if kind == 'follow_up':
            customer.next_follow_up_date = timezone.localtime(scheduled_for).date()
            customer.save(update_fields=['next_follow_up_date'])
    return Response({
        'id': job.pk,
        'status': job.status,
        'scheduled_for': job.scheduled_for.isoformat(),
        'created': created,
    }, status=status.HTTP_201_CREATED if created else status.HTTP_200_OK)


@api_view(['POST'])
@permission_classes([IsAuthenticated, IsStaffOrAdmin])
def queue_whatsapp_draft(request):
    if not feature_enabled('whatsapp'):
        return Response({'detail': 'WhatsApp automation is disabled.'}, status=status.HTTP_403_FORBIDDEN)
    customer_id = _positive_id(request.data.get('customer_id'))
    if customer_id is None:
        return _error('Select a valid customer record.')
    message_value = request.data.get('message')
    if not isinstance(message_value, str):
        return _error('message must be text.')
    message = message_value.strip()[:2000]
    if not message:
        return _error('Provide a reviewed message draft.')
    try:
        customer = Customer.objects.get(pk=customer_id)
    except Customer.DoesNotExist:
        return _error('Select a valid customer record.')
    if not AIContactConsent.objects.filter(customer_id=customer.pk, opted_in=True).exists():
        return _error('Record the customer WhatsApp opt-in before queueing a message.', status.HTTP_403_FORBIDDEN)
    notification = AINotification.objects.create(
        user=request.user,
        entity_type='customer',
        entity_id=customer.pk,
        title=f'WhatsApp draft for {customer.company_name}',
        body=message,
        channel='whatsapp',
        status='pending_approval',
    )
    AIDeliveryLog.objects.create(
        notification=notification,
        channel='whatsapp',
        status='pending_approval',
        detail='Not sent. Awaiting consent and manager approval.',
    )
    return Response({
        'id': notification.pk,
        'status': notification.status,
        'sent': False,
        'detail': 'Draft queued for approval. Delivery requires recorded customer opt-in and official WhatsApp API configuration.',
    }, status=status.HTTP_201_CREATED)


@api_view(['POST'])
@permission_classes([IsAuthenticated, IsStaffOrAdmin])
def whatsapp_consent(request):
    if not request.user.is_staff:
        return _error('Only a staff manager can record customer consent.', status.HTTP_403_FORBIDDEN)
    customer_id = _positive_id(request.data.get('customer_id'))
    opted_in = request.data.get('opted_in')
    source_value = request.data.get('consent_source', '')
    if not isinstance(source_value, str):
        return _error('consent_source must be text.')
    source = source_value.strip()[:100]
    if not isinstance(opted_in, bool) or (opted_in and not source):
        return _error('Provide opted_in as a boolean and a consent source when enabling it.')
    if customer_id is None:
        return _error('Select a valid customer record.')
    try:
        Customer.objects.only('id').get(pk=customer_id)
    except Customer.DoesNotExist:
        return _error('Select a valid customer record.')
    consent, _ = AIContactConsent.objects.update_or_create(
        customer_id=customer_id,
        defaults={
            'opted_in': opted_in,
            'consent_source': source or 'revoked',
            'recorded_by': request.user,
        },
    )
    return Response({
        'customer_id': consent.customer_id,
        'opted_in': consent.opted_in,
        'recorded_at': consent.recorded_at.isoformat(),
    })


@api_view(['POST'])
@permission_classes([IsAuthenticated, IsStaffOrAdmin])
def approve_whatsapp_draft(request, pk):
    if not request.user.is_staff:
        return _error('Only a staff manager can approve WhatsApp delivery.', status.HTTP_403_FORBIDDEN)
    if not feature_enabled('whatsapp'):
        return Response({'detail': 'WhatsApp automation is disabled.'}, status=status.HTTP_403_FORBIDDEN)
    with transaction.atomic():
        try:
            notification = AINotification.objects.select_for_update().get(
                pk=pk, channel='whatsapp', status='pending_approval')
        except AINotification.DoesNotExist:
            return _error('Pending WhatsApp draft not found.', status.HTTP_404_NOT_FOUND)
        try:
            customer = Customer.objects.get(pk=notification.entity_id)
        except Customer.DoesNotExist:
            return _error('The customer record for this draft no longer exists.', status.HTTP_404_NOT_FOUND)
        if not AIContactConsent.objects.filter(customer_id=customer.pk, opted_in=True).exists():
            return _error('Customer WhatsApp opt-in is missing or revoked.', status.HTTP_403_FORBIDDEN)

        token = getattr(settings, 'WHATSAPP_ACCESS_TOKEN', '')
        phone_id = getattr(settings, 'WHATSAPP_PHONE_NUMBER_ID', '')
        template = getattr(settings, 'WHATSAPP_TEMPLATE_NAME', '')
        if not token or not phone_id or not template:
            return Response({
                'detail': 'Configure the official WhatsApp Business API and an approved template before delivery.',
                'status': 'pending_approval',
            }, status=status.HTTP_503_SERVICE_UNAVAILABLE)
        phone = re.sub(r'\D', '', customer.whatsapp or customer.phone or '')
        if phone.startswith('00'):
            phone = phone[2:]
        if len(phone) == 11 and phone.startswith('0'):
            phone = phone[1:]
        if len(phone) == 10:
            phone = f"{getattr(settings, 'DEFAULT_COUNTRY_CODE', '91')}{phone}"
        if len(phone) < 11:
            return _error('Customer WhatsApp number is missing or invalid.')
        notification.status = 'sending'
        notification.save(update_fields=['status'])
        AIDeliveryLog.objects.create(
            notification=notification, channel='whatsapp', status='sending',
            detail='Manager approved delivery; request is being sent to the official API.')

    payload = {
        'messaging_product': 'whatsapp',
        'to': phone,
        'type': 'template',
        'template': {
            'name': template,
            'language': {'code': getattr(settings, 'WHATSAPP_TEMPLATE_LANGUAGE', 'en')},
            'components': [{
                'type': 'body',
                'parameters': [
                    {'type': 'text', 'text': customer.contact_person or customer.company_name},
                    {'type': 'text', 'text': notification.body[:1024]},
                ],
            }],
        },
    }
    url = (
        f"https://graph.facebook.com/{getattr(settings, 'WHATSAPP_API_VERSION', 'v22.0')}/"
        f"{phone_id}/messages"
    )
    api_request = urllib.request.Request(
        url,
        data=json.dumps(payload).encode('utf-8'),
        method='POST',
        headers={
            'Authorization': f'Bearer {token}',
            'Content-Type': 'application/json',
        },
    )
    try:
        with urllib.request.urlopen(api_request, timeout=20) as response:
            provider_response = json.loads(response.read().decode('utf-8'))
    except urllib.error.HTTPError as error:
        notification.status = 'failed'
        notification.save(update_fields=['status'])
        AIDeliveryLog.objects.create(
            notification=notification, channel='whatsapp', status='failed',
            detail=f'Official provider returned HTTP {error.code}.')
        return Response({
            'detail': 'WhatsApp delivery failed at the official provider.',
            'status': 'failed',
        }, status=status.HTTP_502_BAD_GATEWAY)
    except (OSError, TimeoutError, ValueError) as error:
        notification.status = 'failed'
        notification.save(update_fields=['status'])
        AIDeliveryLog.objects.create(
            notification=notification, channel='whatsapp', status='failed',
            detail=f'Provider request failed ({type(error).__name__}); delivery was not confirmed.')
        return Response({
            'detail': 'Could not confirm WhatsApp delivery.',
            'status': 'failed',
        }, status=status.HTTP_502_BAD_GATEWAY)

    messages = provider_response.get('messages') if isinstance(provider_response, dict) else None
    if not messages or not messages[0].get('id'):
        notification.status = 'failed'
        notification.save(update_fields=['status'])
        AIDeliveryLog.objects.create(
            notification=notification, channel='whatsapp', status='failed',
            detail='Provider response did not contain a message ID.')
        return Response({
            'detail': 'WhatsApp provider did not confirm delivery.',
            'status': 'failed',
        }, status=status.HTTP_502_BAD_GATEWAY)
    notification.status = 'sent'
    notification.sent_at = timezone.now()
    notification.save(update_fields=['status', 'sent_at'])
    AIDeliveryLog.objects.create(
        notification=notification, channel='whatsapp', status='sent',
        detail=f"Accepted by the official WhatsApp Business API as {messages[0]['id']}; final delivery confirmation may follow.")
    return Response({'id': notification.pk, 'status': 'accepted_by_provider'})


@api_view(['GET', 'POST'])
@permission_classes([IsAuthenticated, IsStaffOrAdmin])
def output_drafts(request):
    if request.method == 'GET':
        rows = AIOutputDraft.objects.filter(created_by=request.user)[:50]
        return Response([{
            'id': row.pk,
            'action': row.action,
            'content': row.content,
            'source_context': row.source_context,
            'created_at': row.created_at.isoformat(),
        } for row in rows])
    action_value = request.data.get('action')
    content_value = request.data.get('content')
    if not isinstance(action_value, str) or not isinstance(content_value, str):
        return _error('action and content must be strings.')
    action = action_value.strip()
    content = content_value.strip()
    allowed = {choice[0] for choice in AIOutputDraft.ACTIONS}
    if action not in allowed:
        return _error('Select a valid AI draft action.')
    if not content or len(content) > 20000:
        return _error('Draft content must be between 1 and 20000 characters.')
    context = request.data.get('source_context') or {}
    if not isinstance(context, dict):
        return _error('source_context must be a JSON object.')
    row = AIOutputDraft.objects.create(
        created_by=request.user,
        action=action,
        content=content,
        source_context=context,
    )
    return Response({
        'id': row.pk,
        'action': row.action,
        'content': row.content,
        'created_at': row.created_at.isoformat(),
    }, status=status.HTTP_201_CREATED)

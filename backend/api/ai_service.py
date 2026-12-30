import base64
import logging
import json
import re
import time
from urllib.error import HTTPError, URLError
from dataclasses import dataclass
from pathlib import Path
from urllib.parse import quote, urlencode
from urllib.request import Request, urlopen

from django.conf import settings
from django.contrib.auth import get_user_model
from django.core.mail import send_mail
from django.db.models import Sum
from django.utils import timezone

from .models import (
    AIDeliveryLog,
    AIFeatureFlag,
    AINotification,
    AIQuotaSettings,
    AIUsageLog,
)
from services.ai_provider import AIProviderUnavailable, active_model, get_ai_client

logger = logging.getLogger(__name__)
PROMPT_DIR = Path(__file__).with_name('prompts')


class AIServiceError(Exception):
    def __init__(self, code, message):
        super().__init__(message)
        self.code = code


class AIFeatureDisabled(AIServiceError):
    def __init__(self, feature):
        super().__init__('feature_disabled', f'The {feature} AI feature is disabled.')


@dataclass(frozen=True)
class AIResult:
    text: str
    model: str
    input_tokens: int | None
    output_tokens: int | None


def load_prompt(name):
    path = PROMPT_DIR / f'{name}.txt'
    if not path.is_file():
        raise FileNotFoundError(f'AI prompt template not found: {path.name}')
    return path.read_text(encoding='utf-8').strip()


def feature_enabled(feature):
    configured = getattr(settings, 'AI_FEATURE_FLAGS', {})
    default = configured.get(feature, True)
    flag = AIFeatureFlag.objects.filter(feature=feature).only('enabled').first()
    return flag.enabled if flag is not None else default


def _record_usage(user, feature, model, succeeded, started, input_tokens=None,
                  output_tokens=None, error_code=''):
    try:
        AIUsageLog.objects.create(
            user=user if getattr(user, 'is_authenticated', False) else None,
            feature=feature,
            model=model,
            succeeded=succeeded,
            duration_ms=max(0, int((time.monotonic() - started) * 1000)),
            input_tokens=input_tokens,
            output_tokens=output_tokens,
            error_code=error_code[:80],
        )
        if succeeded and (input_tokens is not None or output_tokens is not None):
            _check_quota_thresholds()
    except Exception:
        logger.exception('Could not persist AI usage metadata for feature %s', feature)


def monthly_token_usage(now=None):
    now = now or timezone.now()
    start = now.replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    totals = AIUsageLog.objects.filter(created_at__gte=start, created_at__lt=now).aggregate(
        input_total=Sum('input_tokens'),
        output_total=Sum('output_tokens'),
    )
    return (totals['input_total'] or 0) + (totals['output_total'] or 0)


def quota_status(now=None):
    now = now or timezone.now()
    config, _ = AIQuotaSettings.objects.get_or_create(pk=1)
    used = monthly_token_usage(now)
    limit = config.monthly_token_limit
    return {
        'monthly_token_limit': limit,
        'warning_percentages': config.warning_percentages,
        'in_app_enabled': config.in_app_enabled,
        'email_enabled': config.email_enabled,
        'whatsapp_enabled': config.whatsapp_enabled,
        'sms_enabled': config.sms_enabled,
        'whatsapp_phone': config.whatsapp_phone,
        'sms_phone': config.sms_phone,
        'tokens_used': used,
        'tokens_remaining': max(0, limit - used) if limit else None,
        'percent_used': min(100, round(used * 100 / limit, 1)) if limit else None,
        'period_start': now.date().replace(day=1).isoformat(),
        'email_configured': bool(
            getattr(settings, 'EMAIL_HOST', '') and
            getattr(settings, 'DEFAULT_FROM_EMAIL', '')
        ),
        'whatsapp_configured': bool(
            getattr(settings, 'WHATSAPP_ACCESS_TOKEN', '') and
            getattr(settings, 'WHATSAPP_PHONE_NUMBER_ID', '') and
            getattr(settings, 'WHATSAPP_TEMPLATE_NAME', '')
        ),
        'sms_configured': bool(
            getattr(settings, 'TWILIO_ACCOUNT_SID', '') and
            getattr(settings, 'TWILIO_AUTH_TOKEN', '') and
            getattr(settings, 'TWILIO_FROM_NUMBER', '')
        ),
    }


def save_quota_settings(data):
    limit = data.get('monthly_token_limit')
    if isinstance(limit, bool) or not isinstance(limit, int) or limit < 0:
        raise ValueError('Monthly token cap must be a non-negative integer.')
    warnings = data.get('warning_percentages', [])
    if (not isinstance(warnings, list) or
            any(isinstance(value, bool) or not isinstance(value, int) or
                not 1 <= value <= 100 for value in warnings)):
        raise ValueError('Warning levels must be whole percentages from 1 to 100.')
    warnings = sorted(set(warnings))
    whatsapp_phone = data.get('whatsapp_phone', '')
    sms_phone = data.get('sms_phone', '')
    if not isinstance(whatsapp_phone, str) or not isinstance(sms_phone, str):
        raise ValueError('Contact numbers must be text.')
    config, _ = AIQuotaSettings.objects.get_or_create(pk=1)
    config.monthly_token_limit = limit
    config.warning_percentages = warnings
    config.in_app_enabled = data.get('in_app_enabled') is True
    config.email_enabled = data.get('email_enabled') is True
    config.whatsapp_enabled = data.get('whatsapp_enabled') is True
    config.sms_enabled = data.get('sms_enabled', config.sms_enabled) is True
    config.whatsapp_phone = whatsapp_phone.strip()[:32]
    config.sms_phone = sms_phone.strip()[:32]
    config.save()
    return quota_status()


def _record_delivery(notification, channel, status, detail=''):
    AIDeliveryLog.objects.create(
        notification=notification,
        channel=channel,
        status=status,
        detail=detail[:300],
    )


def _send_quota_email(notification, email):
    if not email or not getattr(settings, 'EMAIL_HOST', ''):
        notification.status = 'failed'
        notification.save(update_fields=['status'])
        _record_delivery(notification, 'email', 'failed', 'Admin email or SMTP is not configured.')
        return
    try:
        sent = send_mail(
            notification.title,
            notification.body,
            getattr(settings, 'DEFAULT_FROM_EMAIL', '') or None,
            [email],
            fail_silently=False,
        )
        status = 'sent' if sent else 'failed'
        detail = 'Email delivered.' if sent else 'Email backend did not confirm delivery.'
    except Exception as error:
        status = 'failed'
        detail = f'Email delivery failed ({type(error).__name__}).'
    notification.status = status
    if status == 'sent':
        notification.sent_at = timezone.now()
    notification.save(update_fields=['status', 'sent_at'] if status == 'sent' else ['status'])
    _record_delivery(notification, 'email', status, detail)


def _send_quota_whatsapp(notification, phone):
    token = getattr(settings, 'WHATSAPP_ACCESS_TOKEN', '')
    phone_id = getattr(settings, 'WHATSAPP_PHONE_NUMBER_ID', '')
    template = getattr(settings, 'WHATSAPP_TEMPLATE_NAME', '')
    recipient = re.sub(r'\D', '', phone or '')
    if not (token and phone_id and template and recipient):
        notification.status = 'failed'
        notification.save(update_fields=['status'])
        _record_delivery(notification, 'whatsapp', 'failed', 'WhatsApp recipient or Cloud API template settings are missing.')
        return
    version = getattr(settings, 'WHATSAPP_API_VERSION', 'v22.0')
    body = {
        'messaging_product': 'whatsapp',
        'to': recipient,
        'type': 'template',
        'template': {
            'name': template,
            'language': {'code': getattr(settings, 'WHATSAPP_TEMPLATE_LANGUAGE', 'en')},
            'components': [{
                'type': 'body',
                'parameters': [{'type': 'text', 'text': notification.body[:1024]}],
            }],
        },
    }
    request = Request(
        f'https://graph.facebook.com/{version}/{phone_id}/messages',
        data=json.dumps(body).encode('utf-8'),
        headers={'Authorization': f'Bearer {token}', 'Content-Type': 'application/json'},
        method='POST',
    )
    try:
        with urlopen(request, timeout=15) as response:
            response.read(65536)
        notification.status = 'sent'
        notification.sent_at = timezone.now()
        notification.save(update_fields=['status', 'sent_at'])
        _record_delivery(notification, 'whatsapp', 'sent', 'WhatsApp provider accepted the template message.')
    except (HTTPError, URLError, TimeoutError, OSError) as error:
        notification.status = 'failed'
        notification.save(update_fields=['status'])
        _record_delivery(notification, 'whatsapp', 'failed', f'WhatsApp delivery failed ({type(error).__name__}).')


def _send_quota_sms(notification, phone):
    account_sid = getattr(settings, 'TWILIO_ACCOUNT_SID', '')
    auth_token = getattr(settings, 'TWILIO_AUTH_TOKEN', '')
    from_number = getattr(settings, 'TWILIO_FROM_NUMBER', '')
    recipient = re.sub(r'\D', '', phone or '')
    if not (account_sid and auth_token and from_number and recipient):
        notification.status = 'failed'
        notification.save(update_fields=['status'])
        _record_delivery(notification, 'sms', 'failed', 'SMS recipient or Twilio settings are missing.')
        return

    credentials = base64.b64encode(
        f'{account_sid}:{auth_token}'.encode('utf-8')
    ).decode('ascii')
    request = Request(
        f'https://api.twilio.com/2010-04-01/Accounts/{quote(account_sid, safe="")}/Messages.json',
        data=urlencode({
            'From': from_number,
            'To': f'+{recipient}',
            'Body': notification.body[:1600],
        }).encode('utf-8'),
        headers={
            'Authorization': f'Basic {credentials}',
            'Content-Type': 'application/x-www-form-urlencoded',
        },
        method='POST',
    )
    try:
        with urlopen(request, timeout=15) as response:
            response.read(65536)
        notification.status = 'sent'
        notification.sent_at = timezone.now()
        notification.save(update_fields=['status', 'sent_at'])
        _record_delivery(notification, 'sms', 'sent', 'Twilio accepted the SMS message.')
    except (HTTPError, URLError, TimeoutError, OSError) as error:
        notification.status = 'failed'
        notification.save(update_fields=['status'])
        _record_delivery(notification, 'sms', 'failed', f'SMS delivery failed ({type(error).__name__}).')


def _check_quota_thresholds():
    config = AIQuotaSettings.objects.filter(pk=1).first()
    if config is None or config.monthly_token_limit <= 0:
        return
    used = monthly_token_usage()
    percent = used * 100 / config.monthly_token_limit
    for threshold in config.warning_percentages:
        if percent < threshold:
            continue
        now = timezone.localtime()
        period = now.strftime('%Y-%m')
        title = f'AI token usage reached {threshold}%'
        body = (
            f'AI usage is at {used:,} of {config.monthly_token_limit:,} '
            f'tokens for {now.strftime("%B %Y")} ({percent:.1f}%).'
        )
        admins = get_user_model().objects.filter(is_active=True, is_staff=True)
        if config.in_app_enabled:
            for admin in admins:
                notification, created = AINotification.objects.get_or_create(
                    dedupe_key=f'ai-quota:in_app:{period}:{threshold}:{admin.pk}',
                    defaults={
                        'user': admin,
                        'title': title,
                        'body': body,
                        'channel': 'in_app',
                        'status': 'sent',
                    },
                )
                if created:
                    _record_delivery(notification, 'in_app', 'sent', 'Visible in the admin notification center.')
        if config.email_enabled:
            for admin in admins.exclude(email='').exclude(email__isnull=True):
                notification, created = AINotification.objects.get_or_create(
                    dedupe_key=f'ai-quota:email:{period}:{threshold}:{admin.pk}',
                    defaults={
                        'user': admin,
                        'title': title,
                        'body': body,
                        'channel': 'email',
                        'status': 'queued',
                    },
                )
                if created:
                    _send_quota_email(notification, admin.email)
        if config.whatsapp_enabled and config.whatsapp_phone:
            admin = admins.first()
            if admin is not None:
                notification, created = AINotification.objects.get_or_create(
                    dedupe_key=f'ai-quota:whatsapp:{period}:{threshold}:{admin.pk}',
                    defaults={
                        'user': admin,
                        'title': title,
                        'body': body,
                        'channel': 'whatsapp',
                        'status': 'queued',
                    },
                )
                if created:
                    _send_quota_whatsapp(notification, config.whatsapp_phone)
        if config.sms_enabled and config.sms_phone:
            admin = admins.first()
            if admin is not None:
                notification, created = AINotification.objects.get_or_create(
                    dedupe_key=f'ai-quota:sms:{period}:{threshold}:{admin.pk}',
                    defaults={
                        'user': admin,
                        'title': title,
                        'body': body,
                        'channel': 'sms',
                        'status': 'queued',
                    },
                )
                if created:
                    _send_quota_sms(notification, config.sms_phone)


def complete_ai(feature, system_prompt, content, user=None, max_tokens=1200):
    if not feature_enabled(feature):
        raise AIFeatureDisabled(feature)

    model = active_model()
    started = time.monotonic()
    try:
        result = get_ai_client().chat(
            [
                {'role': 'system', 'content': system_prompt},
                {'role': 'user', 'content': content},
            ],
            max_tokens=max_tokens,
            feature=feature,
            user=user,
        )
        usage = result.get('usage') or {}
        input_tokens = usage.get('prompt_tokens')
        output_tokens = usage.get('completion_tokens')
        return AIResult(
            result['content'],
            result['model'],
            input_tokens,
            output_tokens,
        )
    except AIProviderUnavailable as error:
        _record_usage(user, feature, model, False, started, error_code='provider_unavailable')
        raise AIServiceError('provider_unavailable', str(error)) from error
    except (KeyError, TypeError, ValueError) as error:
        _record_usage(user, feature, model, False, started, error_code='provider_unavailable')
        raise AIServiceError('provider_unavailable', 'Could not reach the AI provider.') from error

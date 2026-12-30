import logging

from rest_framework.authtoken.models import Token

from .models import AuditLog
from .permissions import user_role

logger = logging.getLogger(__name__)


class AuditLogMiddleware:
    """Record authenticated write attempts without storing request payloads."""

    WRITE_METHODS = {'POST', 'PUT', 'PATCH', 'DELETE'}

    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        response = self.get_response(request)
        if request.method not in self.WRITE_METHODS or not request.path.startswith('/api/'):
            return response
        if request.path.startswith('/api/automation/n8n/callback/'):
            return response

        user = getattr(request, 'user', None)
        if not getattr(user, 'is_authenticated', False):
            authorization = request.headers.get('Authorization', '')
            scheme, _, token_key = authorization.partition(' ')
            if scheme.casefold() == 'token' and token_key.strip():
                token = Token.objects.select_related('user').filter(
                    key=token_key.strip()).first()
                user = token.user if token else None
        if not getattr(user, 'is_authenticated', False):
            return response

        parts = [part for part in request.path.strip('/').split('/') if part]
        entity_type = parts[1] if len(parts) > 1 else ''
        entity_id = parts[2] if len(parts) > 2 and parts[2].isdigit() else ''
        try:
            AuditLog.objects.create(
                actor=user,
                role=user_role(user),
                action=request.method.lower(),
                path=request.path[:255],
                status_code=response.status_code,
                entity_type=entity_type[:40],
                entity_id=entity_id[:64],
                source_ip=request.META.get('REMOTE_ADDR') or None,
                user_agent=request.headers.get('User-Agent', '')[:300],
            )
        except Exception:
            logger.exception('Could not write an API audit entry for %s %s',
                             request.method, request.path)
        return response

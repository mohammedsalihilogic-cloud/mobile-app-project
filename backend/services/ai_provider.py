from django.conf import settings


class AIProviderUnavailable(Exception):
    """Raised when the configured AI provider cannot return a valid response."""


def get_ai_client():
    provider = getattr(settings, 'AI_PROVIDER', 'ollama')
    if provider == 'ollama':
        from .ollama_service import ollama_client
        return ollama_client
    raise AIProviderUnavailable('The configured AI provider is not supported.')


def active_model():
    if getattr(settings, 'AI_PROVIDER', 'ollama') != 'ollama':
        raise AIProviderUnavailable('Only the local Ollama AI provider is supported.')
    return settings.OLLAMA_MODEL

import json
import socket
import time
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

from django.conf import settings

from .ai_provider import AIProviderUnavailable


class OllamaUnavailable(AIProviderUnavailable):
    """Raised when the configured local Ollama model is unavailable."""


class OllamaClient:
    def __init__(self, base_url=None, model=None, timeout=None):
        self.base_url = (base_url or settings.OLLAMA_BASE_URL).rstrip('/')
        self.model = model or settings.OLLAMA_MODEL
        self.timeout = timeout or settings.OLLAMA_TIMEOUT_SECONDS

    def chat(self, messages, response_format=None, max_tokens=None,
             feature='assistant', user=None):
        payload = {
            'model': self.model,
            'messages': self._normalise_messages(messages),
            'stream': False,
            'think': False,
            'options': {
                'num_ctx': settings.OLLAMA_NUM_CTX,
                'num_predict': self._output_limit(max_tokens),
            },
        }
        if response_format is not None:
            payload['format'] = response_format

        request = Request(
            f'{self.base_url}/api/chat',
            data=json.dumps(payload, ensure_ascii=False).encode('utf-8'),
            headers={'Content-Type': 'application/json'},
            method='POST',
        )
        started = time.monotonic()
        try:
            with urlopen(request, timeout=self.timeout) as response:
                body = json.loads(response.read(2_000_001).decode('utf-8'))
            if not isinstance(body, dict):
                raise ValueError('Ollama response must be a JSON object.')
            message = body.get('message')
            content = message.get('content') if isinstance(message, dict) else None
            if not isinstance(content, str) or not content.strip():
                raise ValueError('Ollama response did not contain message content.')
            usage = {
                'prompt_tokens': body.get('prompt_eval_count'),
                'completion_tokens': body.get('eval_count'),
            }
            model = body.get('model') or self.model
            from api.ai_service import _record_usage
            _record_usage(
                user,
                feature,
                model,
                True,
                started,
                usage['prompt_tokens'],
                usage['completion_tokens'],
            )
            return {'content': content, 'model': model, 'usage': usage}
        except HTTPError as exc:
            raise OllamaUnavailable(
                f'Ollama returned HTTP {exc.code}. Verify the local model is installed.'
            ) from exc
        except (
            URLError,
            TimeoutError,
            socket.timeout,
            OSError,
            UnicodeDecodeError,
            json.JSONDecodeError,
            ValueError,
        ) as exc:
            raise OllamaUnavailable(
                'Could not get a valid response from local Ollama. '
                'Start Ollama and verify the configured Qwen3 model.'
            ) from exc

    @staticmethod
    def _output_limit(max_tokens):
        value = max_tokens or settings.OLLAMA_MAX_OUTPUT_TOKENS
        if isinstance(value, bool) or not isinstance(value, int) or value < 1:
            raise ValueError('AI output token limit must be a positive integer.')
        return min(value, settings.OLLAMA_MAX_OUTPUT_TOKENS)

    @staticmethod
    def _normalise_messages(messages):
        if not isinstance(messages, list) or not messages:
            raise ValueError('At least one AI message is required.')
        normalized = []
        for message in messages:
            if not isinstance(message, dict):
                raise ValueError('AI messages must be objects.')
            role = message.get('role')
            content = message.get('content')
            if role not in {'system', 'user', 'assistant'}:
                raise ValueError('AI message role is not supported.')
            if isinstance(content, list):
                text = []
                for block in content:
                    if not isinstance(block, dict):
                        continue
                    if block.get('type') == 'text' and isinstance(block.get('text'), str):
                        text.append(block['text'])
                    elif block.get('type') in {'image', 'image_url'}:
                        raise OllamaUnavailable(
                            'The configured Qwen3 text model cannot process images. '
                            'Use the local OCR feature for scanned documents.'
                        )
                content = '\n'.join(text)
            if not isinstance(content, str) or not content.strip():
                raise ValueError('AI message content must be non-empty text.')
            normalized.append({'role': role, 'content': content})
        return normalized


ollama_client = OllamaClient()

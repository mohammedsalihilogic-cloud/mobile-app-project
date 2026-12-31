import io
import json
from unittest.mock import patch
from services.ai_provider import AIProviderUnavailable
from django.contrib.auth import get_user_model
from django.core.cache import cache
from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import TestCase
from rest_framework.test import APIClient

from api.ai_service import AIResult, complete_ai
from services.faster_whisper_service import VoiceAudioError, transcribe_audio
from services.grok_service import (
    GrokClient,
    GrokService,
    GrokUnavailable,
    detect_language,
)
from services.ollama_service import OllamaClient, OllamaUnavailable

from .models import AIAuditLog, AIChatHistory
from .throttles import AIAssistantUserThrottle
from .views import InvalidQueryPlan, _compile_query_filters


class GrokServiceTests(TestCase):
    def test_ollama_client_posts_local_chat_and_reads_usage(self):
        response = io.BytesIO(json.dumps({
            'model': 'qwen3:0.6b',
            'message': {'content': 'Local answer'},
            'prompt_eval_count': 4,
            'eval_count': 2,
        }).encode())
        client = OllamaClient(
            base_url='http://127.0.0.1:11434',
            model='qwen3:0.6b',
            timeout=5,
        )
        with (
            patch('services.ollama_service.urlopen', return_value=response) as urlopen,
            patch('api.ai_service._record_usage') as record_usage,
        ):
            result = client.chat(
                [{'role': 'user', 'content': 'hello'}],
                feature='assistant',
            )

        request = urlopen.call_args.args[0]
        payload = json.loads(request.data)
        self.assertEqual(request.full_url, 'http://127.0.0.1:11434/api/chat')
        self.assertEqual(payload['model'], 'qwen3:0.6b')
        self.assertFalse(payload['stream'])
        self.assertEqual(result['content'], 'Local answer')
        self.assertEqual(result['usage'], {
            'prompt_tokens': 4,
            'completion_tokens': 2,
        })
        record_usage.assert_called_once()

    def test_ollama_client_rejects_images_for_text_model_without_network_call(self):
        client = OllamaClient(
            base_url='http://127.0.0.1:11434',
            model='qwen3:0.6b',
            timeout=5,
        )
        with (
            patch('services.ollama_service.urlopen') as urlopen,
            self.assertRaisesRegex(OllamaUnavailable, 'cannot process images'),
        ):
            client.chat([{
                'role': 'user',
                'content': [{'type': 'image', 'source': {'data': 'sensitive'}}],
            }])
        urlopen.assert_not_called()

    def test_feature_ai_completion_uses_local_provider(self):
        with (
            patch('api.ai_service.feature_enabled', return_value=True),
            patch('api.ai_service.get_ai_client') as get_client,
        ):
            get_client.return_value.chat.return_value = {
                'content': 'Generated draft',
                'model': 'qwen3:0.6b',
                'usage': {'prompt_tokens': 12, 'completion_tokens': 8},
            }
            result = complete_ai(
                'assistant',
                'Be concise.',
                'Summarize these notes.',
                max_tokens=60,
            )

        self.assertEqual(result, AIResult('Generated draft', 'qwen3:0.6b', 12, 8))
        get_client.return_value.chat.assert_called_once()
        call = get_client.return_value.chat.call_args
        self.assertEqual(call.args[0][0]['role'], 'system')
        self.assertEqual(call.kwargs['max_tokens'], 60)
        self.assertEqual(call.kwargs['feature'], 'assistant')
        self.assertIsNone(call.kwargs['user'])

    def test_json_schema_mismatch_retries_and_accepts_corrected_output(self):
        with patch('services.grok_service.get_ai_client') as get_client:
            get_client.return_value.chat.side_effect = [
                {'content': '{"value": 7}', 'model': 'qwen3:0.6b'},
                {'content': '{"value": "ok"}', 'model': 'qwen3:0.6b'},
            ]
            result = GrokService().extract_json(
                {
                    'type': 'object',
                    'properties': {'value': {'type': 'string'}},
                    'required': ['value'],
                    'additionalProperties': False,
                },
                'Extract a value.',
                'source',
            )

        self.assertEqual(get_client.return_value.chat.call_count, 2)
        self.assertTrue(result['ok'])
        self.assertEqual(result['data'], {'value': 'ok'})

    def test_invalid_json_retries_once_then_returns_raw_text(self):
        with patch('services.grok_service.get_ai_client') as get_client:
            get_client.return_value.chat.side_effect = [
                {'content': 'not json', 'model': 'qwen3:0.6b'},
                {'content': '{"still":', 'model': 'qwen3:0.6b'},
            ]
            result = GrokService().extract_json(
                {'type': 'object', 'required': ['value']},
                'Extract a value.',
                'source',
            )

        self.assertEqual(get_client.return_value.chat.call_count, 2)
        self.assertEqual(result, {
            'ok': False,
            'error': 'invalid_structured_output',
            'raw_text': '{"still":',
        })

    def test_external_ai_client_is_disabled(self):
        with self.assertRaisesRegex(GrokUnavailable, 'paid AI providers are disabled'):
            GrokClient().chat([{'role': 'user', 'content': 'hello'}])

    def test_language_detection_supports_tamil_and_english(self):
        self.assertEqual(detect_language('வணக்கம்'), 'ta')
        self.assertEqual(detect_language('Hello'), 'en')

    def test_voice_tamil_replies_are_requested_in_latin_tanglish(self):
        with patch('services.grok_service.get_ai_client') as get_client:
            get_client.return_value.chat.return_value = {
                'content': 'Vanakkam!',
                'model': 'qwen3:0.6b',
            }
            result = GrokService().chat(
                'வணக்கம்',
                language='ta',
                reply_style='tanglish',
            )

        system_message = get_client.return_value.chat.call_args.args[0][0]['content']
        self.assertIn('Tanglish', system_message)
        self.assertIn('Latin letters', system_message)
        self.assertEqual(result['language'], 'ta')

    def test_audio_transcription_rejects_an_unsupported_type(self):
        upload = SimpleUploadedFile(
            'voice.txt',
            b'not audio',
            content_type='text/plain',
        )
        with self.assertRaisesRegex(VoiceAudioError, 'Unsupported audio format'):
            transcribe_audio(upload)


class AIAssistantEndpointTests(TestCase):
    def setUp(self):
        self.client = APIClient()
        self.staff = get_user_model().objects.create_user(
            username='ai-manager',
            password='test-password',
            is_staff=True,
        )

    def test_non_staff_user_gets_forbidden(self):
        user = get_user_model().objects.create_user(
            username='regular-user',
            password='test-password',
        )
        self.client.force_authenticate(user)

        with patch('apps.ai_assistant.views.grok_service.chat') as chat:
            response = self.client.post(
                '/api/ai/chat/',
                {'message': 'Hello'},
                format='json',
            )

        self.assertEqual(response.status_code, 403)
        chat.assert_not_called()

    def test_local_ai_unavailable_returns_503_and_is_audited(self):
        self.client.force_authenticate(self.staff)
        with patch('services.grok_service.get_ai_client') as get_client:
            get_client.return_value.chat.side_effect = AIProviderUnavailable(
                'Local AI is unavailable.'
            )
            response = self.client.post(
                '/api/ai/chat/',
                {'message': 'Hello'},
                format='json',
            )

        self.assertEqual(response.status_code, 503)
        self.assertEqual(response.data['code'], 'ai_provider_unavailable')
        self.assertEqual(AIAuditLog.objects.get(endpoint='chat').status_code, 503)
        get_client.return_value.chat.assert_called_once()

    def test_chat_accepts_null_conversation_id_from_flutter(self):
        self.client.force_authenticate(self.staff)
        with patch(
            'apps.ai_assistant.views.grok_service.chat',
            return_value={
                'reply': 'Hello',
                'language': 'en',
                'model': 'grok-4.7',
            },
        ) as chat:
            response = self.client.post(
                '/api/ai/chat/',
                {'message': 'Hello', 'conversation_id': None},
                format='json',
            )

        self.assertEqual(response.status_code, 200)
        self.assertIsNotNone(response.data['conversation_id'])
        chat.assert_called_once_with('Hello', history=[])
        self.assertEqual(AIChatHistory.objects.filter(user=self.staff).count(), 1)

    def test_invalid_input_is_rejected_and_audited(self):
        self.client.force_authenticate(self.staff)
        with patch('apps.ai_assistant.views.grok_service.chat') as chat:
            response = self.client.post(
                '/api/ai/chat/',
                {'message': ''},
                format='json',
            )

        self.assertEqual(response.status_code, 400)
        self.assertEqual(AIAuditLog.objects.get(endpoint='chat').status_code, 400)
        chat.assert_not_called()

    def test_endpoint_is_rate_limited_per_user(self):
        cache.clear()
        self.client.force_authenticate(self.staff)
        with (
            patch.object(
                AIAssistantUserThrottle,
                'THROTTLE_RATES',
                {'ai_assistant': '1/min'},
            ),
            patch(
                'apps.ai_assistant.views.grok_service.chat',
                return_value={'reply': 'Hello', 'language': 'en', 'model': 'grok-4.7'},
            ),
        ):
            first = self.client.post(
                '/api/ai/chat/',
                {'message': 'Hello'},
                format='json',
            )
            second = self.client.post(
                '/api/ai/chat/',
                {'message': 'Hello again'},
                format='json',
            )

        self.assertEqual(first.status_code, 200)
        self.assertEqual(second.status_code, 429)
        self.assertEqual(AIChatHistory.objects.filter(user=self.staff).count(), 1)

    def test_invalid_model_json_returns_502_and_raw_text(self):
        self.client.force_authenticate(self.staff)
        with patch(
            'services.grok_service.get_ai_client',
        ) as get_client:
            get_client.return_value.chat.side_effect = [
                {'content': 'not json', 'model': 'qwen3:0.6b'},
                {'content': 'still not json', 'model': 'qwen3:0.6b'},
            ]
            response = self.client.post(
                '/api/ai/resume-analyze/',
                {'text': 'A software engineer resume.'},
                format='json',
            )

        self.assertEqual(get_client.return_value.chat.call_count, 2)
        self.assertEqual(response.status_code, 502)
        self.assertEqual(response.data['raw_text'], 'still not json')

    def test_query_filter_compiler_rejects_non_whitelisted_fields(self):
        with self.assertRaises(InvalidQueryPlan):
            _compile_query_filters('customers', [{
                'field': 'phone',
                'operator': 'contains',
                'value': '555',
            }])

    def test_query_filter_compiler_accepts_whitelisted_intern_status(self):
        self.assertEqual(
            _compile_query_filters('interns', [{
                'field': 'status',
                'operator': 'equals',
                'value': 'active',
            }]),
            {'status__exact': 'active'},
        )

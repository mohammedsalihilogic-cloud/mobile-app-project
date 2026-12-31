from django.contrib.auth import get_user_model
from django.test import TestCase
from django.core.files.uploadedfile import SimpleUploadedFile
from rest_framework.test import APIClient
from unittest.mock import patch

from api.models import Customer
from .models import VoiceActionDraft


class VoiceAITests(TestCase):
    def setUp(self):
        self.staff = get_user_model().objects.create_user(
            username='voice-staff',
            password='test-password',
            is_staff=True,
        )
        self.client = APIClient()
        self.client.force_authenticate(self.staff)

    def test_unsupported_audio_format_returns_clean_error(self):
        upload = SimpleUploadedFile(
            'recording.txt',
            b'not audio',
            content_type='text/plain',
        )
        response = self.client.post(
            '/api/voice/transcribe/',
            {'file': upload, 'language': 'en'},
            format='multipart',
        )
        self.assertEqual(response.status_code, 400)
        self.assertIn('Unsupported audio format', str(response.data))

    @patch('apps.voice_ai.views.get_visible_voice_names', return_value=[])
    @patch('apps.voice_ai.views.transcribe_audio', return_value='Customer Acme')
    def test_transcribe_returns_text_and_name_match_options(
        self,
        transcribe,
        visible_names,
    ):
        upload = SimpleUploadedFile(
            'recording.wav',
            b'RIFF',
            content_type='audio/wav',
        )
        response = self.client.post(
            '/api/voice/transcribe/',
            {'file': upload, 'language': 'en'},
            format='multipart',
        )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(
            response.data,
            {'text': 'Customer Acme', 'name_matches': []},
        )
        transcribe.assert_called_once()
        self.assertEqual(transcribe.call_args.args[0].name, upload.name)
        self.assertEqual(
            transcribe.call_args.kwargs,
            {'language': 'en', 'hotwords': ''},
        )
        visible_names.assert_called_once_with(self.staff)

    @patch('apps.voice_ai.views.get_visible_voice_names', return_value=[])
    @patch('apps.voice_ai.views.transcribe_audio', return_value='வணக்கம்')
    def test_tamil_transcription_passes_the_selected_language(
        self,
        transcribe,
        visible_names,
    ):
        upload = SimpleUploadedFile(
            'recording.wav',
            b'RIFF',
            content_type='audio/wav',
        )
        response = self.client.post(
            '/api/voice/transcribe/',
            {'file': upload, 'language': 'ta'},
            format='multipart',
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data['text'], 'வணக்கம்')
        transcribe.assert_called_once()
        self.assertEqual(transcribe.call_args.args[0].name, upload.name)
        self.assertEqual(
            transcribe.call_args.kwargs,
            {'language': 'ta', 'hotwords': ''},
        )
        visible_names.assert_called_once_with(self.staff)

    @patch('apps.voice_ai.views.grok_service.extract_customer_info')
    @patch('apps.voice_ai.views.grok_service.classify_voice_intent')
    def test_customer_command_returns_draft_without_saving(
        self,
        classify,
        extract,
    ):
        classify.return_value = {
            'ok': True,
            'data': {'intent': 'customer_entry', 'confidence': 0.99},
        }
        extract.return_value = {
            'ok': True,
            'data': {'company_name': 'Acme', 'contact_person': 'Ravi'},
        }

        response = self.client.post(
            '/api/voice/command/',
            {'transcript': 'Add customer Acme contact Ravi', 'language': 'en'},
            format='json',
        )

        self.assertEqual(response.status_code, 200)
        self.assertTrue(response.data['requires_confirmation'])
        self.assertEqual(response.data['proposed_action']['operation'], 'create_customer')
        self.assertEqual(VoiceActionDraft.objects.count(), 1)

    @patch('apps.voice_ai.views.grok_service.chat')
    @patch('apps.voice_ai.views.grok_service.classify_voice_intent')
    def test_tamil_conversation_requests_latin_tanglish_reply(
        self,
        classify,
        chat,
    ):
        transcript = 'எனக்கு active customers count சொல்லுங்க'
        classify.return_value = {
            'ok': True,
            'data': {'intent': 'ai_assistant_input', 'confidence': 0.99},
        }
        chat.return_value = {'reply': 'Rendu active customers irukanga.'}

        response = self.client.post(
            '/api/voice/command/',
            {'transcript': transcript, 'language': 'ta'},
            format='json',
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(
            response.data['proposed_action']['reply'],
            'Rendu active customers irukanga.',
        )
        classify.assert_called_once_with(transcript, language='ta')
        chat.assert_called_once_with(
            transcript,
            language='ta',
            reply_style='tanglish',
        )

    def test_confirm_saves_edited_customer_only_after_confirmation(self):
        draft = VoiceActionDraft.objects.create(
            user=self.staff,
            intent='customer_entry',
            transcript='Add customer Acme',
            proposed_action={
                'operation': 'create_customer',
                'data': {'company_name': 'Acme'},
            },
        )
        created_customer = Customer(id=345, company_name='Edited Customer')

        with patch(
            'apps.voice_ai.views.CustomerSerializer.create',
            return_value=created_customer,
        ):
            response = self.client.post(
                '/api/voice/confirm/',
                {
                    'draft_id': str(draft.draft_id),
                    'confirmed': True,
                    'reviewed_data': {
                        'company_name': 'Edited Customer',
                        'contact_person': 'Ravi',
                        'phone': '9876543210',
                    },
                },
                format='json',
            )

        self.assertEqual(response.status_code, 201)
        self.assertEqual(response.data['record_id'], 345)
        draft.refresh_from_db()
        self.assertEqual(draft.status, VoiceActionDraft.STATUS_CONFIRMED)

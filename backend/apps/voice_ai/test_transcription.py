from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace
from unittest.mock import Mock, patch

from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import SimpleTestCase, override_settings

from services import faster_whisper_service
from services.faster_whisper_service import VoiceAudioError, transcribe_audio


def _wav_upload(payload=b'\x00\x00\x01\x00'):
    wav = b'RIFF' + b'\x00\x00\x00\x00' + b'WAVE' + payload
    return SimpleUploadedFile(
        'voice.wav',
        wav,
        content_type='audio/wav',
    )


class FasterWhisperTranscriptionTests(SimpleTestCase):
    def test_model_is_cached_and_transcribes_all_segments_with_required_options(self):
        observed_segments = []

        def segment_stream():
            observed_segments.append('first')
            yield SimpleNamespace(text=' Add customer ')
            observed_segments.append('second')
            yield SimpleNamespace(text='Acme')

        model = Mock()
        model.transcribe.side_effect = [
            (segment_stream(), object()),
            (iter([]), object()),
        ]
        with (
            override_settings(WHISPER_MODEL_DIR=r'E:\whisper-models'),
            patch.object(faster_whisper_service, '_model', None),
            patch.object(
                faster_whisper_service,
                'WhisperModel',
                return_value=model,
            ) as model_factory,
        ):
            self.assertEqual(
                transcribe_audio(_wav_upload(), hotwords='Ravi, Meena'),
                'Add customer Acme',
            )
            self.assertEqual(transcribe_audio(_wav_upload()), '')

        model_factory.assert_called_once_with(
            'small',
            device='cpu',
            compute_type='int8',
            download_root=r'E:\whisper-models',
            local_files_only=True,
        )
        self.assertEqual(observed_segments, ['first', 'second'])
        self.assertEqual(model.transcribe.call_count, 2)
        options = model.transcribe.call_args_list[0].kwargs
        self.assertEqual(options['language'], 'en')
        self.assertTrue(options['vad_filter'])
        self.assertEqual(options['beam_size'], 5)
        self.assertFalse(options['condition_on_previous_text'])
        for term in ('employee', 'intern', 'customer', 'AMC', 'licence', 'attendance'):
            self.assertIn(term, options['initial_prompt'])
        self.assertEqual(options['hotwords'], 'Ravi, Meena')

    def test_tamil_language_is_passed_to_whisper(self):
        model = Mock()
        model.transcribe.return_value = (iter([]), object())
        with patch.object(faster_whisper_service, '_model', model):
            self.assertEqual(
                transcribe_audio(_wav_upload(), language='ta'),
                '',
            )

        options = model.transcribe.call_args.kwargs
        self.assertEqual(options['language'], 'ta')
        self.assertIn('employee', options['initial_prompt'])

    def test_audio_temporary_directory_is_removed_after_transcription(self):
        model = Mock()
        model.transcribe.return_value = (iter([]), object())
        real_temporary_directory = TemporaryDirectory
        temp_paths = []

        def track_temporary_directory(*args, **kwargs):
            context = real_temporary_directory(*args, **kwargs)
            temp_paths.append(Path(context.name))
            return context

        with (
            patch.object(faster_whisper_service, '_model', model),
            patch.object(
                faster_whisper_service,
                'TemporaryDirectory',
                side_effect=track_temporary_directory,
            ),
        ):
            self.assertEqual(transcribe_audio(_wav_upload()), '')

        self.assertEqual(len(temp_paths), 1)
        self.assertFalse(temp_paths[0].exists())

    def test_audio_mime_must_match_extension(self):
        upload = SimpleUploadedFile(
            'voice.wav',
            b'RIFF\x00\x00\x00\x00WAVE',
            content_type='audio/mpeg',
        )
        with self.assertRaisesRegex(VoiceAudioError, 'MIME type does not match'):
            transcribe_audio(upload)

    @override_settings(AI_VOICE_MAX_UPLOAD_BYTES=16)
    def test_audio_size_is_limited_before_model_loading(self):
        with self.assertRaisesRegex(VoiceAudioError, 'too large'):
            transcribe_audio(_wav_upload(b'\x00' * 16))

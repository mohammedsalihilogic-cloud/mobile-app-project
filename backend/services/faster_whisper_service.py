from pathlib import Path
from tempfile import TemporaryDirectory
from threading import Lock

from django.conf import settings
from faster_whisper import WhisperModel

from .ai_provider import AIProviderUnavailable


ALLOWED_AUDIO_FORMATS = {
    '.wav': {'audio/wav', 'audio/x-wav', 'audio/wave'},
    '.mp3': {'audio/mpeg', 'audio/mp3'},
    '.m4a': {'audio/mp4', 'audio/x-m4a', 'application/octet-stream'},
    '.ogg': {'audio/ogg', 'application/ogg'},
}

INITIAL_PROMPT = (
    'Office terms may include employee, intern, customer, AMC, licence, '
    'and attendance.'
)
TAMIL_INITIAL_PROMPT = (
    'அலுவலக வார்த்தைகள் employee, intern, customer, AMC, licence, attendance.'
)


class VoiceAudioError(ValueError):
    pass


class AudioProcessingError(RuntimeError):
    pass


class LocalSpeechUnavailable(AIProviderUnavailable):
    pass


_model = None
_model_lock = Lock()


def _get_model():
    global _model
    if _model is None:
        with _model_lock:
            if _model is None:
                try:
                    _model = WhisperModel(
                        'small',
                        device='cpu',
                        compute_type='int8',
                        download_root=settings.WHISPER_MODEL_DIR,
                        local_files_only=True,
                    )
                except (OSError, RuntimeError, ValueError) as exc:
                    raise LocalSpeechUnavailable(
                        'The local faster-whisper small model is unavailable or incomplete. '
                        'Check WHISPER_MODEL_DIR; model downloads are disabled.'
                    ) from exc
    return _model


def _validate_audio(upload):
    extension = Path(upload.name).suffix.lower()
    if extension not in ALLOWED_AUDIO_FORMATS:
        raise VoiceAudioError(
            'Unsupported audio format. Allowed formats: wav, mp3, m4a, ogg.'
        )
    content_type = (upload.content_type or '').lower()
    if content_type not in ALLOWED_AUDIO_FORMATS[extension]:
        raise VoiceAudioError(
            f'Audio MIME type does not match the {extension.lstrip(".")} extension.'
        )
    if upload.size > settings.AI_VOICE_MAX_UPLOAD_BYTES:
        raise VoiceAudioError(
            f'Audio file is too large (maximum {settings.AI_VOICE_MAX_UPLOAD_BYTES} bytes).'
        )
    if extension == '.wav':
        header = upload.read(12)
        upload.seek(0)
        if len(header) < 12 or header[:4] != b'RIFF' or header[8:12] != b'WAVE':
            raise VoiceAudioError('The uploaded WAV file is invalid.')
    return extension


def transcribe_audio(upload, *, language='en', hotwords=None):
    extension = _validate_audio(upload)
    with TemporaryDirectory(prefix='ilogic-whisper-') as temp_dir:
        audio_path = Path(temp_dir) / f'audio{extension}'
        try:
            with audio_path.open('wb') as audio_file:
                for chunk in upload.chunks():
                    audio_file.write(chunk)
            options = {
                'language': language,
                'vad_filter': True,
                'beam_size': 5,
                'condition_on_previous_text': False,
                'initial_prompt': (
                    TAMIL_INITIAL_PROMPT if language == 'ta' else INITIAL_PROMPT
                ),
            }
            if hotwords:
                options['hotwords'] = hotwords
            segments, _info = _get_model().transcribe(
                str(audio_path),
                **options,
            )
            all_segments = list(segments)
        except LocalSpeechUnavailable:
            raise
        except (OSError, RuntimeError, ValueError) as exc:
            raise AudioProcessingError(
                'Local speech recognition failed while processing the recording.'
            ) from exc
        return ' '.join(
            segment.text.strip()
            for segment in all_segments
            if segment.text.strip()
        )

import shutil
import subprocess
import tempfile
from pathlib import Path

from django.conf import settings

from .ai_provider import AIProviderUnavailable


ALLOWED_AUDIO_FORMATS = {
    '.wav': {'audio/wav', 'audio/x-wav', 'audio/wave'},
    '.mp3': {'audio/mpeg', 'audio/mp3'},
    '.m4a': {'audio/mp4', 'audio/x-m4a', 'application/octet-stream'},
    '.ogg': {'audio/ogg', 'application/ogg'},
}


class VoiceAudioError(ValueError):
    pass


class GrokAudioProcessingError(RuntimeError):
    pass


class LocalSpeechUnavailable(AIProviderUnavailable):
    pass


def transcribe_audio(upload, language='auto'):
    extension = Path(upload.name).suffix.lower()
    if extension not in ALLOWED_AUDIO_FORMATS:
        raise VoiceAudioError(
            'Unsupported audio format. Allowed formats: wav, mp3, m4a, ogg.'
        )
    if (upload.content_type or '').lower() not in ALLOWED_AUDIO_FORMATS[extension]:
        raise VoiceAudioError(
            f'Audio MIME type does not match the {extension.lstrip(".")} extension.'
        )
    if upload.size > settings.AI_VOICE_MAX_UPLOAD_BYTES:
        raise VoiceAudioError(
            f'Audio file is too large (maximum {settings.AI_VOICE_MAX_UPLOAD_BYTES} bytes).'
        )
    if language not in ('en', 'ta', 'auto'):
        raise VoiceAudioError('Language must be one of: en, ta, auto.')

    executable_setting = settings.WHISPER_CPP_EXECUTABLE
    model_path = Path(settings.WHISPER_CPP_MODEL)
    executable = shutil.which(executable_setting) if executable_setting else None
    if not executable or not model_path.is_file():
        raise LocalSpeechUnavailable(
            'Local speech recognition is not configured. Install whisper.cpp and its '
            'model, then set WHISPER_CPP_EXECUTABLE and WHISPER_CPP_MODEL.'
        )

    with tempfile.TemporaryDirectory(prefix='ilogic-whisper-') as temp_dir:
        temp_path = Path(temp_dir)
        input_path = temp_path / f'audio{extension}'
        output_prefix = temp_path / 'transcript'
        with input_path.open('wb') as audio_file:
            for chunk in upload.chunks():
                audio_file.write(chunk)

        command = [
            executable,
            '--model', str(model_path),
            '--file', str(input_path),
            '--threads', str(settings.WHISPER_CPP_THREADS),
            '--output-txt',
            '--output-file', str(output_prefix),
            '--no-prints',
        ]
        if language != 'auto':
            command.extend(['--language', language])
        try:
            completed = subprocess.run(
                command,
                check=False,
                capture_output=True,
                text=True,
                timeout=settings.WHISPER_CPP_TIMEOUT_SECONDS,
                shell=False,
            )
        except subprocess.TimeoutExpired as exc:
            raise GrokAudioProcessingError(
                'Local speech recognition exceeded its time limit.'
            ) from exc
        except OSError as exc:
            raise LocalSpeechUnavailable(
                'Could not start the configured local whisper.cpp executable.'
            ) from exc

        transcript_path = output_prefix.with_suffix('.txt')
        if completed.returncode != 0 or not transcript_path.is_file():
            raise GrokAudioProcessingError(
                'Local speech recognition failed. Verify the audio and whisper.cpp model.'
            )
        try:
            transcript = transcript_path.read_text(encoding='utf-8').strip()
        except (OSError, UnicodeDecodeError) as exc:
            raise GrokAudioProcessingError(
                'Local speech recognition produced an unreadable transcript.'
            ) from exc
        if not transcript:
            raise GrokAudioProcessingError('Local speech recognition returned no transcript.')
        return transcript

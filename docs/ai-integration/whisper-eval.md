# Local Voice Assistant Transcription

The Voice Assistant records English audio in Flutter, uploads WAV to Django, and
uses the local faster-whisper `small` model. No remote speech service or database
schema change is required.

## Audio capture

- Tap the microphone to start; tap again to stop. Recording stops automatically
  after 60 seconds.
- Audio is streamed as PCM16 at 16 kHz, mono, with noise suppression, echo
  cancellation, and automatic gain enabled where supported. Flutter wraps the
  stream in a WAV container before upload.
- Django validates the extension, MIME type, and `AI_VOICE_MAX_UPLOAD_BYTES`.
  The uploaded file is held in a temporary directory that is removed after
  transcription.

## Backend model

- `faster-whisper==1.2.1` and `av==18.1.1` are pinned in
  `backend/requirements.txt`.
- `WHISPER_MODEL_DIR` defaults to `E:\whisper-models`.
- Django creates one thread-safe `WhisperModel("small", device="cpu",
  compute_type="int8")` per process and reuses it.
- Transcription uses English, VAD, beam size 5, no previous-text conditioning,
  and a prompt with the app's business vocabulary. All segments are consumed
  before the transcript is returned. A short hotword list is built from names
  the authenticated staff user can see in the employee, intern, and customer
  lists, capped at 24 names and 256 characters.
- Local model downloads are disabled. Restore the complete model cache before
  using transcription; missing model files produce an explicit service error.

## API and confirmation

- `POST /api/voice/transcribe/`: authenticated multipart `file` and `language=en`.
  Returns the transcript plus uncertain name matches. Candidate matches are
  drawn only from the same records available to the user through the staff
  lists.
- The app displays and allows editing the transcript before sending it to
  `POST /api/voice/command/`. Analysis stays disabled until the user chooses
  a record for each uncertain name or explicitly keeps the recognized text.
- Data-changing proposals remain drafts until the user reviews and confirms
  them through `POST /api/voice/confirm/`.

## Manual quality check

Record a short, clearly spoken English request in a quiet room and repeat it with
ordinary background noise. For each clip, note the recognized text and
transcription duration. Do not confirm a proposed action during a transcription
quality check.

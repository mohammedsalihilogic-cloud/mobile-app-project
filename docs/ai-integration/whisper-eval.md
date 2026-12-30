# Legacy Whisper.cpp Evaluation

The app's current speech-to-text integration uses the Grok voice transcription API.
This document is retained only as a historical Whisper.cpp evaluation.

## API contract

- `POST /api/voice/transcribe/` multipart fields: `file`, `language` (`en`, `ta`, or `auto`)
- Response: `{ "text": "<editable transcript>" }`
- `POST /api/voice/command/` JSON: `{ "transcript": "...", "language": "en|ta|auto" }`
- Response includes `intent`, `transcript`, `requires_confirmation`, and `proposed_action`.
- Mutating actions have a `draft_id`; no database change occurs at this stage.
- `POST /api/voice/confirm/` JSON: `{ "draft_id": "...", "confirmed": true, "reviewed_data": {...} }`
- `reviewed_data` is the editable copy submitted by the user. The voice customer is saved only after this call.

## Hardware baseline

- Host CPU: Intel Core i5-12450H
- Host RAM: approximately 16 GB
- No ffmpeg/Whisper executable was detected before installation.

## Model comparison

| Model | English | Tamil | Relative CPU speed | Approx. RAM | Typical use |
|---|---:|---:|---:|---:|---|
| tiny (multilingual) | Lower | Poor/low confidence | Fastest | ~1 GB | Quick testing |
| base (multilingual) | Good | Low to moderate; errors expected | Fast | ~1 GB | Recommended starting point for this 16 GB Windows host |
| small (multilingual) | Better | Better than base, but still lower than English | Moderate | ~2 GB | Preferred if benchmarked clips are acceptable |
| medium (multilingual) | Best | Strongest among these, but slower | Slowest | ~5 GB | Optional if CPU benchmark is acceptable |

The exact recommendations above require a measured test set. Small and medium names here
refer to multilingual Whisper GGML/GGUF models. Tamil accuracy is lower than English,
especially for tiny/base models and names/numbers/accented speech. Do not report Tamil
recognition as reliable without clip-level evaluation.

## Provisional recommendation

Start with **base (multilingual)** on this i5-12450H/16 GB host. It provides the best
low-RAM, low-latency fit for interactive office use. If the base model misses Tamil names
or repeated business terms and CPU latency remains acceptable, evaluate **small
(multilingual)**; prefer small only if Tamil WER and edit time improve measurably.
Medium should not be the default until the test set proves it is worth the slower response.

## Manual evaluation procedure

1. Prepare 10-20 English and 10-20 Tamil clips: 10-30 seconds each, office noise and clean variants.
2. Record ground-truth text.
3. Run tiny, base, small, and medium.
4. Record for each clip:
   - word error rate for English and Tamil
   - character error rate for Tamil
   - wall-clock seconds
   - peak RAM
   - hallucinations and missing names/numbers
5. Record the 95th-percentile latency and use the best model that remains interactive on this hardware.

## Commands

Windows/PowerShell:

```powershell
winget install Gyan.FFmpeg
cd whisper.cpp
cmake -S . -B build -DWHISPER_BUILD_SERVER=ON
cmake --build build --config Release
```

Whisper.cpp Linux/container build:

```bash
docker compose -f docker-compose.voice.yml build
```

Model download:

```powershell
cd whisper.cpp
New-Item -ItemType Directory -Force models | Out-Null
bash ./models/download-ggml-model.sh base
Copy-Item .\models\ggml-base.bin .\models\ggml-model.bin
```

For a manually downloaded model, place it at `whisper.cpp/models/ggml-model.bin`.
The service binds only to `127.0.0.1:8081` in Docker Compose.

## Manual test steps

1. Install ffmpeg and build/start Whisper.cpp.
2. Copy a base multilingual model to `whisper.cpp/models/ggml-model.bin`.
3. Run `docker compose -f docker-compose.voice.yml up -d`.
4. Start Django and authenticate to obtain a token.
5. Upload a supported WAV:
   `curl -F "file=@clip.wav" -F "language=en" http://127.0.0.1:8000/api/voice/transcribe/`
6. Repeat with `.txt` and verify a 400 unsupported-format response.
7. Send the transcript to `/api/voice/command/`.
8. Edit the transcript and proposed data before confirmation.
9. Confirm a customer with `/api/voice/confirm/`; verify exactly one new customer row.
10. Call the confirm endpoint again and verify 409 because the draft is no longer pending.

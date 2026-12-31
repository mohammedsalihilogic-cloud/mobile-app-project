# iLogic Setup Guide

## Verified machine setup

- Flutter 3.32.7 and Dart 3.8.1.
- Android SDK copied to E:\ilogic-android-sdk; Flutter and this app point there.
- JDK 17 selected by Flutter.
- Backend environment: backend/.venv-ai-phase1 (Python 3.13.7), already on E: with project dependencies.
- Gradle cache for builds: E:\ilogic-gradle-home. The previously configured migrated Gradle cache has inaccessible launcher JARs.
- Ollama 0.40.26 with qwen3:0.6b (522 MB).
- At the latest check C: had 9,677,529,088 bytes free and E: had 45,577,154,560 bytes free; recheck before large downloads.

## Start Django

In PowerShell:

    Set-Location -LiteralPath 'E:\ilogic mobile app merged\ilogic_mobile_app_full_fixed (2)\ilogic_mobile_app_full_fixed\ilogic_mobile_app\backend'
    .\.venv-ai-phase1\Scripts\python.exe manage.py check
    .\.venv-ai-phase1\Scripts\python.exe manage.py runserver 0.0.0.0:8000

backend/.env is loaded by Django settings. Keep its values private. MySQL must be available at the configured host and port. Do not run migrations until there is a verified backup/restoration and an approved schema plan.

The backend/start_server.bat script now activates .venv-ai-phase1 and starts Django on 0.0.0.0:8000.

## Start Flutter

In another PowerShell window:

    Set-Location -LiteralPath 'E:\ilogic mobile app merged\ilogic_mobile_app_full_fixed (2)\ilogic_mobile_app_full_fixed\ilogic_mobile_app'
    flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api

For Chrome on this same PC, run:

    flutter run -d chrome --web-port 8080 --dart-define=API_BASE_URL=http://127.0.0.1:8000/api

Port 8080 serves the Flutter web UI; Django's API remains on port 8000. This local Django + Ollama setup does not require an external AI API key in Flutter. Keep any backend credentials in `backend/.env`.

For a physical phone on the same Wi-Fi, set API_BASE_URL to http://<PC-LAN-IPv4>:8000/api and add that IP to DJANGO_ALLOWED_HOSTS in backend/.env. No current phone or AVD is available, so these journeys remain unverified. Existing Android licenses still need acceptance before standard Android SDK use.

## AI services

Ollama should remain on the PC at localhost:11434. The phone should call Django only. The configured model qwen3:0.6b is present. PaddleOCR and its cached English models are installed and locally verified as described below. faster-whisper 1.2.1 and av 18.1.1 are installed; the model cache path is `E:\whisper-models`. Redis server is not detected. n8n files exist but Docker is not detected; keep n8n internal unless its licence and use are reviewed.

PaddleOCR 3.8.0 and PaddlePaddle 3.2.0 are installed in `backend\.venv-ai-phase1`; the PP-OCRv4 English models are cached in `backend\.paddlex` (12.78 MB). Real OCR inference through the Django service passed on 2026-12-30. Start Django with `backend\start_server.bat`; it verifies that the correct environment and PaddleOCR import are available before serving. If the mobile app still reports that PaddleOCR is missing, stop any older Django process and restart it with this script.

## Verified artifacts

The latest debug APK build produced `build/app/outputs/flutter-apk/app-debug.apk` (113,798,801 bytes). The release APK is `build/app/outputs/flutter-apk/app-release.apk` (26,410,147 bytes) and is signed with the debug key, not a production keystore. See TEST_REPORT.md for checked and untested areas.

## Current machine check — 2026-12-29

- Free space at the latest check: C: 9,677,529,088 bytes; D: 980,897,792 bytes; E: 45,577,154,560 bytes. RAM: 15.7 GiB total, 4.36 GiB free at measurement.
- The project venv at `backend\.venv-ai-phase1` uses Python 3.13.7 and includes Django 6.0.11, DRF 3.18.3, PyMySQL 2.2.8, PaddleOCR 3.8.0, PaddlePaddle 3.2.0, scikit-learn 1.7.2, Celery 5.7.0 and Redis client 8.2.1.
- Ollama lists `qwen3:0.6b` (522 MB); real inference passed as recorded below.
- Ollama and Django local AI inference passed (5.49 seconds via CLI; 2.15 seconds through the Django AI client). The client verification disabled usage-record persistence.
- Local PaddleOCR inference passed in 49.32 seconds, recognizing ephemeral test text with 0.986 average confidence. Cached PP-OCRv4 models total 12,783,196 bytes; no model download was required.
- No AVD or Android device was listed by `emulator -list-avds` / `adb devices -l`. Android SDK licenses are still pending. The Android 37.0 Google APIs x86_64 image is 2,143,899,425 bytes; destination would be `E:\ilogic-android-sdk\system-images\android-37.0\google_apis\x86_64`. Await user approval before downloading. AVD data can be stored at `E:\ilogic-avd`.
- Docker, a native Redis server and n8n were not detected. WSL is not installed. Do not treat these optional runtimes as available.
- The E: Gradle cache `E:\ilogic-gradle-home` previously enabled the successful debug build. Another existing cache, `E:\ilogic-gradle-home-migrated`, had inaccessible Gradle launcher JARs; set `GRADLE_USER_HOME` to the verified cache in the build shell and recheck before use.
- Mobile default API base is `http://10.0.2.2:8000/api` for the Android emulator. For a physical phone, pass `--dart-define=API_BASE_URL=http://<PC-LAN-IP>:8000/api`; the current private Wi-Fi host was added to ignored `backend/.env`, but no private-only firewall rule has been opened and no phone is connected.
- Release API traffic must use HTTPS. The produced release APK currently defaults to the emulator address and is not configured for phone/backend reachability. Build a phone release only after the backend has a reachable HTTPS URL: `flutter build apk --release --dart-define="API_BASE_URL=https://your-backend.example/api"`.
- The existing Gradle release build signs with the Android debug key. For store or production distribution, create/use a private release keystore and keep its passwords out of source control. No production signing key was supplied or created.
- Current `flutter analyze`, `flutter test` (27 tests), Django check and Django test suite (67 tests) passed. The test suite used a distinct, initially absent `test_ilogic_db`.
- A fresh debug APK build passed: `build\app\outputs\flutter-apk\app-debug.apk`, 113,798,801 bytes. It emitted an NDK version warning (plugins request 27.0.12077973; current 26.3.11579264).
- Authentication is existing DRF token auth (no JWT refresh/expiry). Available account roles are Admin, Staff, and general User; separate Manager/Employee/Intern roles are not implemented.
- Development mode currently has `DEBUG=True` and `CORS_ALLOW_ALL_ORIGINS=True`; do not expose it to untrusted networks.
- Celery task execution is eager in this local config; Redis, Docker, WSL2 and n8n runtimes are absent. Scheduled Celery Beat and n8n workflow delivery remain unverified. n8n is configured to loopback only and was not started.
- `backend\api\management\commands\run_ai_scheduler.py` provides a no-Redis reminder poller (`manage.py run_ai_scheduler --once`) but writes notifications. Do not schedule it against production until behavior is reviewed on an approved isolated database.
- No WhatsApp/Twilio/SMTP settings are configured. A legacy Grok key exists in local environment settings but active code does not read it; the secret was left untouched. No paid provider was used.

## Latest Android setup verification — 2026-12-29

- Android SDK licenses are accepted.
- Android 37 Google APIs x86_64 image is installed. Pixel 6 AVD `ilogic_api37` lives under `E:\ilogic-avd` and completed boot as `emulator-5554`.
- The debug APK was installed and launched on the emulator. Android reported the foreground `MainActivity` and no fatal runtime log entry.
- `iLogic Django API (Private)` inbound TCP port 8000 firewall rule is enabled for the Private profile only and restricted to `LocalSubnet`. No Public-profile rule was added.
- Django is running from the project virtual environment on `0.0.0.0:8000`. At the latest check, both `http://127.0.0.1:8000/` and `http://192.168.0.11:8000/` returned HTTP 200. This LAN address can change; detect the current Wi-Fi IPv4 and update the ignored `backend\.env` `DJANGO_ALLOWED_HOSTS` entry if needed.
- Physical phone: not detected by ADB; phone testing is not verified. Connect/unlock it, enable USB debugging, approve this PC, and verify `adb devices -l` shows it as `device`.
- Gradle user cache is now `E:\ilogic-gradle-home-user`; the verified 7.117 GB cache was copied from C: and Gradle 8.10.2 ran successfully from E:. A new shell uses the persistent user setting.
- Emulator URL remains `http://10.0.2.2:8000/api`; physical phone debug builds must use the current PC Wi-Fi IPv4, for example `flutter run --dart-define=API_BASE_URL=http://192.168.0.11:8000/api`. The server and firewall are intended only for trusted local development.
- The debug APK built and installed in this session. A transient first retry encountered DNS/timeouts fetching Flutter engine artifacts; the subsequent retry succeeded. Existing NDK warning remains (plugins request 27.0.12077973 while the project selects 26.3.11579264).

## Document upload MIME error — 2026-12-30

The shared Flutter multipart client now derives the correct MIME type from the selected filename (`.jpg`/`.jpeg`, `.png`, `.pdf`, and supported audio types). This fixes server rejection of uploaded files that were previously sent with the default `application/octet-stream`. The backend still checks both the declared MIME and file contents. Rebuild/restart the Flutter app to apply this source change; a debug APK was built at `build\app\outputs\flutter-apk\app-debug.apk`.


# iLogic Test Report

Date: 2026-12-29
Scope: baseline and Phase 1 environment verification

| Area | Result | Evidence |
|---|---|---|
| Django system checks | PASS | python manage.py check; also passed in backend/.venv-ai-phase1. |
| Django automated suite | PASS | 67 tests. Django used a separate, initially absent MySQL test_ilogic_db and removed it after the run. Production ilogic_db was not used for test writes. |
| Flutter static analysis | PASS | flutter analyze: no issues found. |
| Flutter widget tests | PASS | flutter test: all 27 tests passed. |
| Android debug build | PASS | flutter build apk --debug; build/app/outputs/flutter-apk/app-debug.apk; 113,803,429 bytes. Build used the E: SDK and a fresh E: Gradle cache. |
| API endpoint matrix | NOT TESTED | No exhaustive success/invalid/no-token/wrong-role test for every endpoint was run. |
| Live MySQL CRUD / production data | NOT TESTED | A read-only information_schema query succeeded. No production CRUD or schema changes were performed. |
| AI inference | NOT TESTED | qwen3:0.6b is present locally (522 MB), but no inference request was sent. |
| OCR inference | NOT TESTED | PaddleOCR 3.8.0 and PaddlePaddle 3.2.0 are installed; inference was not run. |
| Voice / Whisper | NOT TESTED | Whisper executable and model were not detected. |
| Emulator / physical phone | BLOCKED | No AVD and no connected phone. Android licenses are not accepted. |
| Release APK / signing | NOT TESTED | Only a debug APK was built. |
| NDK compatibility | PASS WITH WARNING | Build succeeded using NDK 26.3.11579264; several plugins request 27.0.12077973. |

No migration, schema change, database reset, or production record mutation occurred.

## Current session verification — 2026-12-29

| Area | Result | Evidence |
|---|---|---|
| Flutter static analysis | PASS | `flutter analyze`: no issues found. |
| Flutter tests | PASS | `flutter test`: all 27 tests passed. |
| Django system check | PASS | `backend/.venv-ai-phase1\Scripts\python.exe manage.py check`: no issues. |
| Django automated suite | PASS | 67 tests passed. Confirmed MySQL `ilogic_db` is distinct from initially absent `test_ilogic_db`; Django created and destroyed the test schema. |
| Production DB | NOT TESTED beyond metadata | A read-only schema-name existence check succeeded. No production CRUD, migrations or record writes were run. |
| Android debug build | PASS WITH WARNING | Rebuilt successfully: `build\app\outputs\flutter-apk\app-debug.apk`, 113,798,801 bytes. NDK 26.3.11579264 is selected while plugins request 27.0.12077973. |
| Android release build | PASS WITH BLOCKERS | `build\app\outputs\flutter-apk\app-release.apk`, 26,410,147 bytes; `apksigner` verified the APK and its signer is Android Debug. The release was built with the default emulator URL, not a reachable HTTPS phone backend. The first attempt failed on a transient DNS resolution error for Google's artifact host; retry passed. Not suitable for production distribution. |
| Android device journey | BLOCKED | Licenses remain unaccepted. `flutter devices --machine` and `adb devices -l` showed no Android device; no AVD was listed. An Android 37.0 Google APIs x86_64 image is available but would download 2,143,899,425 bytes; awaiting approval. |
| API base URL | PASS | Default emulator host is now `10.0.2.2`; full widget suite passed and the phone `API_BASE_URL` override passed the targeted widget test. The private Wi-Fi host was added to ignored Django `.env`; firewall and phone journey are not verified. |
| Local Ollama inference | PASS | Real Qwen3 inference completed in 5.49 seconds using the CLI and 2.15 seconds through the Django local AI client. Usage-record persistence was disabled in the isolated client check; no database write occurred. |
| Local OCR inference | PASS | PaddleOCR recognized ephemeral test text `ILOGIC QA 2468` in 49.32 seconds with average confidence 0.986. The temporary image was deleted; cached model assets were used without download. |
| External AI/provider use | NOT USED | Application uses loopback Ollama. External Grok provider is disabled in code; no paid AI or messaging API was called. |
| API role/invalid-input matrix | NOT TESTED | Full per-endpoint success, invalid input, unauthenticated and wrong-role matrix remains to be run. |
| Scheduled reminder runtime | NOT TESTED | Celery Beat/Redis is absent. The existing no-Redis `run_ai_scheduler --once` command writes notification records and was not run against production data. |
| Phone installation | BLOCKED | No Android device is connected. |

No schema change, migration, database reset, production CRUD, Python/Flutter package installation, or AI model download was performed. Gradle fetched the release-only engine artifacts required for the release APK.

## Android setup and emulator verification — 2026-12-29

| Area | Result | Evidence |
|---|---|---|
| Android SDK licenses | PASS | All eight SDK license files present; `flutter doctor --android-licenses` reports all accepted. |
| Emulator image and AVD | PASS | Approved Android 37 Google APIs x86_64 image installed. Pixel 6 AVD `ilogic_api37` booted to `sys.boot_completed=1` on `emulator-5554`. |
| Debug APK installation | PASS | Rebuilt `build\app\outputs\flutter-apk\app-debug.apk`, installed successfully, and launched package `com.example.ilogic_mobile_app`. |
| Main activity launch | PASS | `MainActivity` reported as top resumed activity; app process present; checked Android runtime log had no fatal entries. |
| Emulator host network | PASS | Emulator reached host gateway `10.0.2.2` and a TCP connection to Django port 8000 succeeded. |
| Django development server | PASS | User-approved restart with `.venv-ai-phase1`; `manage.py check` passed and root HTTP request returned 200 from loopback and current LAN host `192.168.0.11`. |
| Private network firewall | PASS | Verified enabled inbound TCP 8000 rule, Private profile only, RemoteAddress `LocalSubnet`. No Public-profile rule. |
| Physical phone | BLOCKED | ADB lists the emulator only; USB phone login and app journey were not tested. |
| App login, role, and module journeys | NOT TESTED | App startup on the emulator is verified; no credentials or user journey were exercised. |
| Flutter engine artifact downloads | PASS AFTER RETRY | First attempt had DNS/timeouts; retry completed the debug build. |
| Gradle cache relocation | PASS | Copied 7.117 GB from C: to E:, verified copy with Robocopy dry run, removed only the verified original Gradle cache, and verified Gradle 8.10.2 from E:. C: free space increased from 0.88 GiB to 10.75 GiB. |

No schema change, migration, production CRUD, or database reset was performed. The development server and emulator remain running.

## Mobile upload validation fix — 2026-12-30

| Area | Result | Evidence |
|---|---|---|
| Upload MIME construction | PASS | Multipart requests now set `image/jpeg`, `image/png`, `application/pdf`, or supported audio MIME based on the selected filename extension. |
| MIME regression tests | PASS | Focused tests cover JPG, uppercase JPEG, PNG, PDF, MP3 and generic fallback mappings. |
| Flutter analysis | PASS | `flutter analyze`: no issues. |
| Flutter tests | PASS | All 30 widget/unit tests passed, including service-error visibility. |
| Document AI backend tests | PASS | 13 tests passed in Django's isolated `test_ilogic_db`; confirmed absent before the run and removed by Django afterward. |
| Android debug build | PASS | `flutter build apk --debug`; APK size 104,193,377 bytes. Wrapper uses Gradle 8.10.2. |
| Flutter web build | PASS | `flutter build web`; app compiled for the Chrome/mobile viewport shown in the screenshot. |
| Authenticated browser/emulator upload | NOT TESTED | No staff login credentials were supplied; backend success paths are covered by isolated automated tests. |
| Production database | NOT CHANGED | No migration, production CRUD, schema change, or database reset. |


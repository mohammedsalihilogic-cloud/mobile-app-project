# iLogic Application Audit Report

Audit date: 2026-12-29
Target: `ilogic_mobile_app_full_fixed (2)\ilogic_mobile_app_full_fixed\ilogic_mobile_app` (the adjacent complete checkout selected by the user)

## Project map

- Flutter root: repository target root; Flutter 3.32.7, Dart 3.8.1; Android project under `android/`; app code under `lib/`; tests under `test/`.
- Django root: `backend/`; settings `backend/config/settings.py`; URL configuration `backend/config/urls.py`; models/serializers/views under `backend/api/` and feature apps under `backend/apps/`.
- Database: MySQL configured. Resolved name `ilogic_db`, host `127.0.0.1:3306`. Read-only metadata query succeeded. No migration was run.
- Core models found: Employee, Customer, Intern, Record, AI quotas/usage/notifications/drafts/consent, AuditLog, and automation task logs. Licence and AMC fields are on Customer.
- Authentication routes include login/logout and admin user management. Role permissions are present in code; enforcement has not yet been independently audited endpoint by endpoint.
- Primary API groups found: employees, customers, interns, records, alerts, autofill, admin users/audit logs, AI assistant, document AI, voice AI, machine learning, and automation.
- Environment template exists at `backend/.env.example`. The real `.env` was not displayed or changed. `backend/.gitignore` ignores `.env` and `db.sqlite3`.

## Baseline checks

| Check | Result |
|---|---|
| `flutter doctor -v` | FAIL with issues: Android licenses not accepted; Visual Studio C++ desktop components missing. Flutter, Android SDK, JDK 17 and Android Studio are detected. |
| `flutter analyze` | PASS: no issues found. |
| `flutter test` | PASS: 27 tests. |
| `python manage.py check` | PASS: no issues. Ran with system Python 3.13. |
| `python manage.py test` | PASS: 67 tests. Confirmed `ilogic_db` vs separate `test_ilogic_db`; the test DB did not exist before the run and was destroyed by Django after success. |
| Git checkpoint | PASS: `8ffebc5` (`checkpoint existing app state before audit`). |

The backend project venv at `backend/.venv` is stale and points to another Windows user’s Python 3.12 path. System Python 3.13.7 has Django 6.0.11, DRF 3.18.3 and PyMySQL 1.2.4 and was used for checks/tests.

## Environment inventory

- RAM: 15.7 GB.
- Free disk: C: 39,432,192 bytes (about 37.6 MB); D: 980,897,792 bytes (about 0.91 GB); E: 73,105,196,240 bytes (about 68.1 GB).
- Present: Flutter/Dart, Android SDK/platform tools/emulator binary, Android Studio, JDK 17 configured for Flutter, Python 3.13, MySQL client, Ollama 0.40.26, WSL.
- Android AVDs: none listed. Connected Android devices: none.
- Not found on PATH: Docker, Redis server, n8n, Whisper CLI, CMake, standalone Gradle. The Android project has its Gradle wrapper.
- Existing E: locations: Ollama models, Flutter pub cache, Gradle home, TEMP/TMP. Android SDK remains on C:.
- Ollama model present: `qwen3:0.6b`, 522 MB.
- Python packages observed: PaddlePaddle 3.2.0, scikit-learn 1.7.2, Celery 5.7.0, Redis client 8.2.1. PaddleOCR Python package is missing. No additional model or dependency was downloaded.

## AI feature inventory

| AI feature | Existing screen/API evidence | Tool needed | Install/storage size observed or estimate |
|---|---|---|---|
| AI auto-fill | Employee, intern and customer flows; `/api/autofill/` | Local Ollama Qwen3 | `qwen3:0.6b` installed, 522 MB. Inference not run yet. |
| Assistant, drafts, reports, insights, smart search | AI center/workspace; `/api/ai/assistant/`, generate, insights and search routes | Local Ollama Qwen3; backend AI service | Same installed 522 MB model. Feature behavior not yet verified. |
| OCR/document analysis | Document AI app/routes and AI workspace screens | PaddleOCR + PaddlePaddle, OCR model assets | PaddlePaddle 3.2.0 installed; PaddleOCR package missing. Latest PyPI wheel is about 148 KB, but runtime dependencies and downloaded OCR model assets are additional and not measured. Python 3.13 is listed as supported by current PyPI metadata: https://pypi.org/project/paddleocr/ |
| Prediction/insights | Machine-learning app/routes; AI workspace | scikit-learn/joblib and sufficient historical data | scikit-learn 1.7.2 installed; model/data size not measured. Historical-data sufficiency not assessed. |
| Voice assistant | Voice API/app and Flutter voice UI | Whisper.cpp executable and local model, or device speech service | Whisper source directory exists; executable and model not detected. Model size not established. |
| Scheduled notifications/automation | Automation app, task logs, Celery settings | Celery plus Redis server | Celery and Redis Python client installed; Redis server not found. WSL exists; Docker absent. |
| n8n workflows | n8n compose/config files exist | Docker or another supported runtime | Not installed/detected; no image size checked. Existing setup should remain internal use unless licensing is reviewed. |

## Modules

| Module | Audit status |
|---|---|
| Login/authentication | IMPLEMENTED in code; end-to-end role checks remain. |
| Employee, intern, customer, records | IMPLEMENTED in code. |
| Licence and AMC management/alerts | IMPLEMENTED in customer fields and alert screen/routes. |
| Dashboard | IMPLEMENTED screen found. |
| AI auto-fill | IMPLEMENTED in code; runtime inference not yet verified. |
| Attendance | NOT IMPLEMENTED as a dedicated module; only generic records/intern attendance fields were found. |
| Tasks | NOT IMPLEMENTED as a user task module; task assignment suggestion and automation task logs are not task CRUD. |
| Projects | NOT IMPLEMENTED as a dedicated module; intern project fields/records exist. |
| Leave | NOT IMPLEMENTED. |
| Calendar | NOT IMPLEMENTED as a dedicated module. |
| Reports | NOT IMPLEMENTED as a dedicated user report module; AI daily report generation exists in code. |
| Profile | NOT IMPLEMENTED as a dedicated user profile module. |
| Settings | NOT IMPLEMENTED as general app settings; AI settings exist. |

Per the request, do not build the missing modules until the user asks for them.

## Priority findings

1. RESOLVED: the checkout is writable. The pre-existing startup-script change and four untracked requested reports were preserved in checkpoint commit `c942660`; `.env` and the local database were excluded.
2. HIGH: C: has about 38 MB free, so Android/Python/OCR installation or model downloads must use E: and be verified there. D: has about 0.91 GB free.
3. HIGH: there is no emulator AVD and no connected Android device, so Android journey validation cannot run yet.
4. HIGH: backend/.venv is stale. Recreate/use a Python environment on E: before dependency repairs; do not install into global Python.
5. MEDIUM: PaddleOCR package is absent and Whisper executable/model and Redis server are absent, so these features are not runtime verified.
6. MEDIUM: Android licenses are not accepted; Flutter Doctor reports Visual Studio desktop components missing (not needed for Android builds).
7. MEDIUM: backend API permission boundaries and live AI behavior still require targeted verification.

No schema changes, migrations, dependency installs, environment edits, or app code changes were made during this audit.

## Current verification refresh — 2026-12-29

This section supersedes earlier conflicting environment observations where values differ.

| Check | Current result |
|---|---|
| Flutter | 3.32.7; Dart 3.8.1. `flutter analyze` PASS (no issues); `flutter test` PASS (27 tests). |
| Django | Python 3.13.7 in `backend/.venv-ai-phase1`; Django 6.0.11, DRF 3.18.3, PyMySQL 2.2.8. `manage.py check` PASS; 67 tests PASS. |
| Test DB safety | MySQL production schema `ilogic_db`; Django test schema `test_ilogic_db`. Names verified distinct and test schema absent before running tests. Django created and destroyed only the separate test schema. |
| RAM and free disk | 15.7 GiB RAM total, 4.36 GiB free at measurement; C: 9,677,529,088 bytes free, D: 980,897,792 bytes, E: 45,577,154,560 bytes. |
| Android | SDK at `E:\ilogic-android-sdk`; JDK 17 at `E:\ilogic-jdk\jdk-17.0.21.1+2`. Android SDK licenses remain unaccepted. `emulator -list-avds` returned none and `adb devices -l` returned no devices. `flutter doctor -v` transiently listed an emulator, but `flutter devices --machine` did not; device status is unverified/blocked. |
| Local AI | Ollama reports `qwen3:0.6b` (522 MB). Real inference passed through the Django local AI service. PaddleOCR 3.8.0, PaddlePaddle 3.2.0, scikit-learn 1.7.2, Celery 5.7.0 and Redis Python client 8.2.1 exist in the E: venv. |
| Optional runtimes | Docker, native Redis server, n8n, Whisper CLI and CMake are not on PATH. WSL executable exists but `wsl --status` reports WSL is not installed. |
| Build and device | Debug build PASS: `build\app\outputs\flutter-apk\app-debug.apk`, 113,798,801 bytes. Release build PASS: `build\app\outputs\flutter-apk\app-release.apk`, 26,410,147 bytes, signed with the Android debug key. NDK 26.3.11579264 works but plugins request 27.0.12077973. No Android device was available for installation or journey testing. |

`GRADLE_USER_HOME` has an existing migrated cache with previously documented access-denied launcher JARs; the separate `E:\ilogic-gradle-home` cache exists and was used for the earlier successful debug build. Re-verify the active process value before building.

### Authentication, authorization and network configuration

- The existing authentication is Django REST Framework token authentication, not JWT. Login returns a persistent token; logout deletes it. No refresh-token or expiry flow is implemented.
- Existing user roles are Admin and Staff for admin-managed accounts; the general role helper also reports User. Admin is based on `is_superuser`, Staff on `is_staff`. There are no distinct Manager, Employee, or Intern account roles in the inspected model/API. Do not change the existing login/role model without user scope.
- Current development settings resolve to `DEBUG=True` and `CORS_ALLOW_ALL_ORIGINS=True`. Treat this as local-development configuration only; do not expose the server to untrusted networks.
- Mobile API fallback now uses the Android emulator host gateway `10.0.2.2`; physical phones must compile with `API_BASE_URL=http://<PC-LAN-IP>:8000/api`. The actual private Wi-Fi host was added only to ignored `backend/.env`, preserving all other bytes. No firewall rule was added; the host must be restricted to the Private profile before phone testing.
- The release APK uses the default emulator API URL and debug signing. Release phone use requires a reachable HTTPS API URL and a production release keystore; neither was configured. Cleartext HTTP is enabled only in the debug manifest.
- Uploaded-document processing treats OCR text as untrusted source data, delimits it for the local model, validates structured output against schemas, and returns a reviewable draft. Query plans are constrained by allowlisted fields/operators and are compiled by application code; the model is instructed not to emit or execute SQL. No record is written from a document draft until explicit confirmation.
- Endpoint-by-endpoint invalid-input, unauthenticated, and wrong-role coverage remains NOT TESTED beyond the existing passing suite.

### AI, automation and external-service status

- Actual local Qwen3 inference passed in 5.49 seconds via Ollama CLI and 2.15 seconds through the Django AI service. The service check disabled usage-record persistence for that isolated verification; no database row was written.
- Actual PaddleOCR inference passed in 49.32 seconds on a temporary QA image, recognizing `ILOGIC QA 2468` at average confidence 0.986. The image was removed after the check; cached PP-OCRv4 assets already existed (12,783,196 bytes) and no model download was needed.
- `AI_PROVIDER=ollama`, and the configured Ollama URL is loopback-only. A legacy Grok API-key environment value is present but no active application code reads it; the external Grok client raises an explicit disabled-provider error. The value was not displayed, changed, or copied.
- WhatsApp, Twilio, and SMTP credentials are not configured. No paid messaging provider was used. Manual review/copy of drafts is the available local alternative.
- The n8n URL and secret are configured locally, but the URL is loopback and no n8n runtime is installed; no external host was contacted. n8n is fair-code and has not been started or used. Keep any future use internal unless licensing is reviewed.
- Celery tasks are configured eager in this local environment. Redis server, Docker, and WSL2 are absent, so scheduled Celery Beat operation is NOT TESTED. The current no-Redis mode is not evidence that scheduled tasks work.
- The existing `manage.py run_ai_scheduler --once` command processes built-in expiry/scheduled reminders without Redis, but it writes in-app notification records and was not run against production data. It is a possible Windows Task Scheduler alternative after isolated-database verification.

### Remaining Phase 1 gate

The Android 37.0 Google APIs x86_64 system image package is available but not installed. Official repository metadata reports an archive size of 2,143,899,425 bytes (about 2.14 GB decimal); destination would be `E:\ilogic-android-sdk\system-images\android-37.0\google_apis\x86_64`. AVD data can be placed at `E:\ilogic-avd`. Do not download this >1 GB package without user approval. Android SDK license acceptance also requires user action.

No Python/Flutter package installation, AI model download, production CRUD, migration, schema change, or database reset was performed in this refresh. Gradle downloaded the release-only Flutter engine artifacts required to complete the release build.

## Supplemental environment verification (supersedes earlier inventory lines)

A usable backend/.venv-ai-phase1 environment exists on E: and uses Python 3.13.7. It contains Django 6.0.11, DRF 3.18.3, PyMySQL 1.2.4, PaddleOCR 3.8.0, PaddlePaddle 3.2.0, scikit-learn 1.7.2, Celery 5.7.0 and Redis client 8.2.1. Django check passed under this environment. The configured backend/.paddlex directory contains 30 files totaling 12.2 MB. OCR inference was not run and no model download was made. The stale backend/.venv points to another user and backend/venv points to a missing Python 3.14 install; use .venv-ai-phase1 for this checkout. This corrects the earlier inventory statements that PaddleOCR was missing and that no usable E: project venv was available.

## Phase 1 update

The Android SDK copy at E:\ilogic-android-sdk was verified against C: at 98,118 files and 9,492,422,571 bytes. Flutter config, persistent user ANDROID_HOME and ANDROID_SDK_ROOT, and the app android/local.properties now point to E:. Flutter Doctor confirms Android SDK at E:. The old C: SDK contents were removed after verification, freeing C: to about 9.03 GB. Three platform-tools files remain because adb.exe is running from the old C: path; do not stop/restart ADB until the user approves the restart. E: now has about 54.99 GB free.

A debug build succeeded using E:\ilogic-android-sdk and a fresh E:\ilogic-gradle-home cache: build/app/outputs/flutter-apk/app-debug.apk (113,803,429 bytes). The prior E:\ilogic-gradle-home-migrated cache produced Access Denied for Gradle launcher JAR files. The successful build warns plugins request NDK 27.0.12077973 while the app selects 26.3.11579264; build still passed. Android licenses remain unaccepted and there is no AVD or attached phone.


ADB move verification: the user approved an ADB restart. The old C: ADB server was stopped and ADB was started from E:\ilogic-android-sdk; the running process path was verified on E:. The three residual old C: platform-tools files were then removed. No AVD or physical Android device is connected.

## Android device setup refresh — 2026-12-29

- Android SDK licenses: ACCEPTED; all eight SDK package license markers are present and `flutter doctor --android-licenses` reports all accepted.
- Emulator image: PASS; installed approved `system-images;android-37.0;google_apis;x86_64` package (Google APIs image, archive about 2.14 GB).
- AVD: PASS; `ilogic_api37` Pixel 6 AVD is stored under `E:\ilogic-avd`, completed Android boot, and is discoverable as `emulator-5554`.
- App: PASS; rebuilt debug APK installed and launched on the emulator. Android reported the app process and resumed `MainActivity`; no fatal `AndroidRuntime` entries were present in the checked log.
- Emulator networking: PASS; emulator reached host gateway `10.0.2.2`, and a TCP connection to Django port 8000 succeeded.
- Phone firewall: PASS; enabled `iLogic Django API (Private)` inbound TCP 8000 rule restricted to the Private profile and `LocalSubnet`. No Public-profile rule was added.
- Backend: PASS; restarted the existing Django development server with `backend\.venv-ai-phase1` after user approval. HTTP 200 from both loopback and current Wi-Fi host `192.168.0.11`. The current Wi-Fi host was added to ignored local `backend\.env`; it was not added to tracked settings.
- Physical phone: BLOCKED; the user said they would reconnect/approve USB debugging, but ADB still lists only the emulator. No phone login or physical-device journey was tested.
- Gradle storage: the old `C:\Users\SALIH\.gradle` cache had ACLs that denied the active tool process access. Copied and verified its full 7.117 GB contents to `E:\ilogic-gradle-home-user`, changed the persistent user `GRADLE_USER_HOME`, removed only the verified original Gradle cache, then ran Gradle 8.10.2 successfully from E:. C: free space rose from 0.88 GiB to 10.75 GiB.
- Build network: one fresh debug build initially hit DNS/timeouts while resolving Flutter engine artifacts. A retry used recovered networking and succeeded. Existing NDK warning remains: plugins request 27.0.12077973 while the project selects 26.3.11579264; build passed.
- Django `manage.py check` passed after the environment-correct server restart. No migration, schema change, production CRUD, or database reset was performed.

## Mobile upload error fix — 2026-12-30

- The user-provided screenshots showed Document Scanner and AI Resume Analyzer returning `File MIME type does not match its JPG, PNG, or PDF extension.` This is the backend's explicit upload validation response, not an offline/model error.
- Root cause: Flutter created multipart files with `MultipartFile.fromBytes` but omitted `contentType`, so `package:http` sent the default `application/octet-stream`; the server correctly requires an extension-matching MIME type and separately validates file signatures.
- Fixed the shared multipart API client to send the MIME matching JPG/JPEG, PNG, PDF, and supported audio extensions. The backend's security validation was not weakened.
- The AI error panel now exposes the underlying service/API message rather than hiding it behind a generic connection message. Retry now reselects an upload when the scan never produced a draft, and retries analysis from already extracted resume text when available.
- The Android Gradle wrapper is pinned to 8.10.2, compatible with the installed Flutter SDK; 9.7.1 had failed compiling Flutter's included Gradle plugin.
- Validation: Flutter analyze PASS; all 30 Flutter tests PASS; 13 isolated `apps.document_ai` backend tests PASS using the absent-at-start `test_ilogic_db`; debug APK build PASS (104,193,377 bytes); Flutter web build PASS. The rebuilt APK was installed/launched on the Android emulator and Django returned HTTP 200 on loopback and LAN. The full authenticated upload-to-OCR journey was not repeated because no staff credentials were supplied. No production database data was changed.

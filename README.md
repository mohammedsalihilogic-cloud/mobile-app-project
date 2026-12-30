# iLogic Tech Office App

Flutter mobile/web app + Django REST backend (MySQL).
Implemented modules: Login, Dashboard, Employees, Customers (licence / AMC / payments / follow-ups),
Interns, generic Records, and Licence / AMC expiry alerts. Attendance and project information
exists as record or intern fields, not as dedicated modules. A dedicated Tasks, Projects,
Leave, Calendar, Reports, Profile, and general Settings module is NOT IMPLEMENTED.
The AI workspace includes assistant/search, document/resume analysis, editable drafts,
insights, and report generation. WhatsApp sending is not configured.

## 1. Backend

Keep database and AI settings in the ignored `backend/.env`; never put secrets in
Flutter or commit them. Use `backend/.env.example` for the supported variable names.
For the verified Windows setup, use the existing `backend/.venv-ai-phase1` environment:

```
Set-Location -LiteralPath 'E:\ilogic mobile app merged\ilogic_mobile_app_full_fixed (2)\ilogic_mobile_app_full_fixed\ilogic_mobile_app\backend'
.\.venv-ai-phase1\Scripts\python.exe manage.py check
.\.venv-ai-phase1\Scripts\python.exe manage.py runserver 0.0.0.0:8000
```

The configured database is MySQL. Do not run `migrate`, `setup_db`, or other schema
changes until a production backup has been restored into a separate test database
and the migration plan is approved. The local backend is currently in development
mode; do not expose it to untrusted networks.

## 2. Local AI

Text generation uses only the local Ollama service (`AI_PROVIDER=ollama`) and the
configured local Qwen3 model. Django rejects non-loopback Ollama URLs. No xAI/Grok
provider is active in the application code; legacy external-provider settings are
not needed. Audio transcription is separate and requires a locally installed
whisper.cpp executable and model. The phone communicates with Django, not Ollama.

For emulator and physical-device API URLs, see `SETUP_GUIDE.md`. Chat history is
private to the authenticated user. AI-generated actions remain proposals until a
user reviews and confirms them.

Manual smoke test (PowerShell; use an existing Admin or Staff development account and keep the token private):

```
curl.exe -X POST http://127.0.0.1:8000/api/login/ -H "Content-Type: application/json" -d "{\"username\":\"your-username\",\"password\":\"your-password\"}"
$token = "paste-token-here"
curl.exe -X POST http://127.0.0.1:8000/api/ai/chat/ -H "Authorization: Token $token" -H "Content-Type: application/json" -d "{\"message\":\"வணக்கம், summarize the open customer follow-ups\"}"
curl.exe -X POST http://127.0.0.1:8000/api/ai/resume-analyze/ -H "Authorization: Token $token" -H "Content-Type: application/json" -d "{\"text\":\"Software engineer with Python and Django experience.\"}"
curl.exe -X POST http://127.0.0.1:8000/api/ai/extract/ -H "Authorization: Token $token" -H "Content-Type: application/json" -d "{\"text\":\"Company: Example Ltd; Contact: Arun; City: Chennai\"}"
curl.exe -X POST http://127.0.0.1:8000/api/ai/summarize/ -H "Authorization: Token $token" -H "Content-Type: application/json" -d "{\"text\":\"Quarterly notes to summarize\"}"
curl.exe -X POST http://127.0.0.1:8000/api/ai/query/ -H "Authorization: Token $token" -H "Content-Type: application/json" -d "{\"question\":\"Show customers in Chennai\"}"
```

### Celery + Redis automation

The current local development configuration runs Celery tasks eagerly. A Redis
server, Docker, and WSL2 are not currently available. Scheduled Celery Beat jobs
therefore have not been verified. Windows development requires an approved Docker
or WSL2 setup; do not install or start one without checking download size, storage,
and restart requirements. Keep Redis bound to localhost/private interfaces only.
Do not run migrations to seed schedules without the required database backup,
separate restore verification, and approved migration plan.

An existing `manage.py run_ai_scheduler --once` command provides a no-Redis polling
path for built-in expiry and scheduled-customer reminders. It writes notification
records, so it was not run against production data during this audit; test it only
with an approved isolated database before scheduling it.

Only after a Redis runtime is available and approved, start the worker and beat
in separate terminals from `backend/`:

```
# Windows PowerShell
celery -A config.celery_app:app worker --loglevel=INFO --pool=solo
celery -A config.celery_app:app beat --loglevel=INFO --scheduler django_celery_beat.schedulers:DatabaseScheduler

# Linux
celery -A config.celery_app:app worker --loglevel=INFO
celery -A config.celery_app:app beat --loglevel=INFO --scheduler django_celery_beat.schedulers:DatabaseScheduler
```

Set `REDIS_URL`, `CELERY_BROKER_URL`, and `CELERY_RESULT_BACKEND` as needed.
Tasks retry failures with exponential backoff (default 3 retries, 30-second initial
delay); see `/api/automation/task-logs/` as a staff admin or the Django Admin
**Task execution logs** view.

Document scans now queue asynchronously and return `202` with a `scan_id` and
`poll_url`. Poll that URL until `status` is `draft` or `failed`, then review the
draft and call `/api/document-ai/confirm/`. For a synchronous fallback, include
`process_async=false` in the multipart scan request. Celery/Redis must be running
for queued scans.

### Machine learning

The ML endpoints are restricted to authenticated staff admins. Training reads
only the existing MySQL business tables; if their labels or row counts are not
sufficient, the API and training command report `insufficient_data` and do not
create a model artifact. Lead scoring requires explicit `Customer.status`
outcome mappings (`ML_LEAD_POSITIVE_STATUSES` and
`ML_LEAD_NEGATIVE_STATUSES`); do not configure these until the real status
values have been reviewed. Employee performance is not scored because the
current schema has no validated performance outcome. Attendance analytics use
only the Intern attendance percentage snapshot; there is no dated attendance
history, and sales trends are aggregated from Customer purchase dates/amounts
because no transaction table is present. Employee/intern insights include a
high-impact-use disclaimer.

No model training was run as part of this audit. First assess real row counts and
label sufficiency; training may write a local model artifact. Do not run any
schema migration without the approved backup/restore procedure.
`GET /api/ml/models/` lists registered model versions, metrics, and training
row counts. Predictions use `POST /api/ml/predict/<use_case>/`; all use cases
return an explicit insufficient-data result until an eligible model or
descriptive dataset exists. Retraining is also scheduled weekly through the
database-backed Celery Beat schedule.

Configure these optional variables in `backend/.env`:

```
ML_MIN_TRAINING_ROWS=30
ML_LEAD_POSITIVE_STATUSES=
ML_LEAD_NEGATIVE_STATUSES=
AI_MODEL_STORAGE_ROOT=private_ml_models
```

Training splits hold out test rows before fitting feature encoders/scalers.
Classification and regression use stratified/random holdouts with fixed seeds;
sales forecasting uses a chronological holdout (later periods are never used
to fit the model). Metrics are calculated only on held-out data and stored with
the model version. Employee- or intern-related results must not be used as the
sole basis for hiring, firing, or other high-impact decisions.

Payment reminders use the existing Customer balance fields: a positive
`purchase_amount - received_amount` is treated as due because the current customer
schema has no separate payment due-date field. Reminder creation is idempotent by
entity, reminder type, and local date.

### PaddleOCR document scanning

PaddleOCR and PaddlePaddle are present in the existing E: Python environment.
Local inference passed on 2026-12-29 using cached models; the cache occupies
12,783,196 bytes. No model download was required. Do not perform a database
migration without the approved backup/restore procedure.

The first OCR request loads PaddleOCR once. The configured PP-OCRv4 models are
already cached locally; selecting a different language or model version may require
additional downloads. Configure these optional settings in `backend/.env`:

```
AI_DOCUMENT_MAX_UPLOAD_BYTES=8388608
AI_DOCUMENT_MAX_PDF_PAGES=20
AI_DOCUMENT_LOW_CONFIDENCE_THRESHOLD=0.75
AI_DOCUMENT_STORAGE_ROOT=private_document_uploads
PADDLE_OCR_LANG=en
PADDLE_OCR_VERSION=PP-OCRv4
PADDLE_OCR_CPU_THREADS=2
PADDLE_OCR_MODEL_CACHE=.paddlex
```

`PP-OCRv4` uses lightweight English/Chinese mobile models and is the tested default.
For PaddleOCR languages that require a newer model family (for example Tamil), select
`PP-OCRv5` and verify the host has enough memory for its models.

Uploads accept JPG/JPEG, PNG, and PDF only. They are written with random names under
the private backend storage directory while scanning and deleted afterward. Scanning
returns a draft; it does not create a Customer, Employee, or Intern. Review and edit
the returned `data` before sending it to the confirm endpoint.

Manual visiting-card test (PowerShell; replace the login values, token, and image path):

```
curl.exe -X POST http://127.0.0.1:8000/api/login/ -H "Content-Type: application/json" -d "{\"username\":\"manager\",\"password\":\"your-password\"}"
$token = "paste-token-here"
curl.exe -X POST http://127.0.0.1:8000/api/document-ai/scan/ -H "Authorization: Token $token" -F "document_type=visiting_card" -F "file=@C:\temp\visiting-card.jpg;type=image/jpeg"
```

Copy the returned `scan_id`, review/edit the extracted fields, then explicitly confirm
the Customer draft. The example below is illustrative; send the reviewed values from
your scan response:

```
$reviewed = '{"scan_id":1,"target":"customer","reviewed_data":{"company_name":"Acme Systems","contact_person":"Ravi","phone":"9876543210","whatsapp":null,"email":"ravi@example.com","website":null,"address":null,"city":"Chennai","job_title":null}}'
curl.exe -X POST http://127.0.0.1:8000/api/document-ai/confirm/ -H "Authorization: Token $token" -H "Content-Type: application/json" -d $reviewed
```

Unsupported type, MIME/extension mismatch, and oversized uploads return HTTP 400.
Unreadable scans return a clear HTTP 422 response; low-confidence OCR lines and
extracted fields are marked in the scan response.

Email, WhatsApp, and SMS delivery are optional integrations and are not configured
for this environment. Do not enable a paid provider. The local replacement is to
review and copy the generated draft for manual delivery. WhatsApp draft generation
does not itself send a message.

Scheduled expiry tasks are not verified; see the Celery/Redis note above.

## 2. Flutter app

1. Set the single `API_BASE_URL` compile-time value (do not edit the Dart source):
   - Android emulator: `--dart-define=API_BASE_URL=http://10.0.2.2:8000/api`
   - Android phone on the same Wi-Fi: `--dart-define=API_BASE_URL=http://<PC-LAN-IP>:8000/api`
     (add that IP to `DJANGO_ALLOWED_HOSTS` in `.env`; firewall access should be private-network only)
   - Chrome on the same PC: `--dart-define=API_BASE_URL=http://127.0.0.1:8000/api`
2. `flutter run -d chrome --web-port 8080` for the web app, then open
   `http://localhost:8080`. For Android, run `flutter run` with a device or emulator.

The Django service at `http://127.0.0.1:8000/` serves an API status/index response;
it is not the Flutter UI. Use `/api/login/` for the API or `/admin/` for Django Admin.

Only open port 8000 to private networks if phone testing requires it. Voice
transcription requires local whisper.cpp and a local model, which are not currently installed.

For release builds, compile with the reachable backend's HTTPS API URL; release
Android networking intentionally does not allow cleartext HTTP:

```
flutter build apk --release --dart-define="API_BASE_URL=https://your-backend.example/api"
```

The current Gradle release signing configuration uses the Android debug key. This
APK can be used for local evaluation but is not production/store signing. Configure
a private release keystore before distribution; do not commit its credentials.

Open **AI Center** in the bottom navigation for assistant/search, editable drafts,
insights, notifications, and feature switches. Drafts are suggestions: review them
before saving, assigning, or sending.

## API

`POST /api/login/` -> token (send `Authorization: Token <token>`)
`/api/employees/`, `/api/customers/`, `/api/interns/` (GET, POST, PUT, DELETE, `?search=`)
`/api/records/?entity=customer&entity_id=1` history rows
`/api/alerts/` licence / AMC expired or expiring within 30 days (with WhatsApp link data)
`/api/ai/features/`, `/api/ai/search/`, `/api/ai/assistant/`, `/api/ai/generate/`
`/api/ai/insights/`, `/api/ai/duplicates/`, `/api/ai/notifications/`, `/api/ai/reminders/`
`/api/ai/whatsapp/queue/` and `/api/ai/whatsapp/consent/`
`/api/document-ai/scan/` and `/api/document-ai/confirm/`
#   m o b i l e - a p p - p r o j e c t  
 
# n8n Community Integration

n8n is the external-delivery layer for email and alerts only. Django/Celery remain
responsible for schedules, retries, reminder calculations, report facts, and AI drafts.

## Files

- `docker-compose.n8n.yml`
- `n8n/.env.n8n.example`
- `automation/n8n-workflows/*.json`
- `backend/apps/automation/n8n_client.py`
- `backend/apps/automation/models.py`
- `backend/apps/automation/views.py`
- `backend/apps/automation/signals.py`
- `backend/apps/automation/tasks.py`

## Environment variables

Django `.env`:

```text
N8N_WEBHOOK_BASE_URL=http://127.0.0.1:5678/webhook
N8N_WEBHOOK_SECRET=replace-with-long-random-hmac-secret
N8N_WEBHOOK_TIMEOUT_SECONDS=20
N8N_CALLBACK_TIMESTAMP_TOLERANCE_SECONDS=300
```

n8n `n8n/.env.n8n`:

```text
N8N_BASIC_AUTH_ACTIVE=true
N8N_BASIC_AUTH_USER=admin
N8N_BASIC_AUTH_PASSWORD=<long random password>
N8N_ENCRYPTION_KEY=<32-byte random encryption key>
N8N_HMAC_SECRET=<same HMAC secret as Django>
N8N_SMTP_FROM=<approved sender>
N8N_ADMIN_EMAIL=<admin recipient>
N8N_DJANGO_CALLBACK_URL=http://host.docker.internal:8000/api/automation/n8n/callback/
N8N_DJANGO_API_BASE_URL=http://host.docker.internal:8000
N8N_DJANGO_API_TOKEN=<staff Django token>
```

Never put n8n secrets or SMTP credentials in Flutter or the Flutter environment.

## Docker commands

```powershell
Copy-Item n8n\.env.n8n.example n8n\.env.n8n
docker compose -f docker-compose.n8n.yml up -d
docker compose -f docker-compose.n8n.yml logs -f n8n
docker compose -f docker-compose.n8n.yml down
```

Open `http://127.0.0.1:5678`.

## Import workflows

1. Open n8n and log in.
2. Import each JSON file from `automation/n8n-workflows/`.
3. Configure the SMTP credential inside n8n and assign it to every email node.
4. Set `N8N_SMTP_FROM` and `N8N_ADMIN_EMAIL`.
5. Activate only approved workflows.

For the AI-generated email workflow, configure `N8N_DJANGO_API_TOKEN` as a staff
Django token. This workflow calls `/api/ai/generate/` and creates an AI draft;
it does not send the draft automatically. A human must approve and send it later.

## Signed webhook format

Django sends:

- `X-iLogic-Timestamp`: Unix seconds
- `X-iLogic-Idempotency-Key`: unique event key
- `X-iLogic-Signature`: `sha256=<HMAC-SHA256(timestamp + "." + raw JSON body)>`

The callback endpoint is:

```text
POST /api/automation/n8n/callback/
```

It rejects invalid signatures, timestamp windows outside the configured tolerance,
and repeated idempotency keys.

## Admin logs

```text
GET /api/automation/n8n/logs/
GET /api/automation/task-logs/
```

Both endpoints require an admin Django token.

## Manual test steps

1. Set matching Django/n8n HMAC secrets.
2. Start Django and n8n.
3. Import and activate `admin_alert.json`.
4. Trigger the workflow twice with the same idempotency key.
5. Confirm only one workflow execution appears.
6. POST an invalid signature to the callback endpoint and confirm HTTP 401.
7. POST an old timestamp and confirm HTTP 401.
8. POST the same valid callback twice and confirm the second response is HTTP 409.
9. Open `/api/automation/n8n/logs/` and verify execution status/result/error fields.

## Tests

```powershell
cd backend
$env:DB_ENGINE="sqlite"
python manage.py test apps.automation.tests
```

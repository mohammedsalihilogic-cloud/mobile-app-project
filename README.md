# iLogic Tech Office App

Flutter mobile/web app + Django REST backend (MySQL).
Modules: Login, Dashboard, Employees, Customers (licence / AMC / payments / follow-ups),
Interns (attendance / projects / feedback), Licence & AMC expiry alerts with WhatsApp reminder.

## 1. Backend (one-time setup)

Open a terminal in `backend/` (use your existing `venv`, or create one and run
`pip install -r requirements.txt`).

```
python manage.py check_connection     # shows "Connection OK" + row counts for MySQL
python manage.py migrate              # login / token tables
python manage.py setup_db             # creates missing tables, ADDS missing columns (no data loss)
python manage.py createsuperuser      # the username/password you use to login in the app
python manage.py runserver 0.0.0.0:8000
```

Database settings are in `backend/.env` (not in code). Keep that file private.

Daily expiry list (schedule with Windows Task Scheduler if you want):
`python manage.py send_expiry_alerts`

## 2. Flutter app

1. Set the server address in `lib/services/api_service.dart` (`baseUrl`)
   - Android phone on same Wi-Fi: `http://<PC-IP>:8000/api`  (add the IP to `DJANGO_ALLOWED_HOSTS` in `.env`)
   - Chrome on the same PC: `http://127.0.0.1:8000/api`
2. `flutter pub get`
3. `flutter run`

Allow port 8000 in Windows Firewall if the phone cannot reach the server.

## API

`POST /api/login/` -> token (send `Authorization: Token <token>`)
`/api/employees/`, `/api/customers/`, `/api/interns/` (GET, POST, PUT, DELETE, `?search=`)
`/api/records/?entity=customer&entity_id=1` history rows
`/api/alerts/` licence / AMC expired or expiring within 30 days (with WhatsApp link data)
"# mobile-app-project" 

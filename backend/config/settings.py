"""Django settings for the iLogic Tech office app backend."""
import os
from pathlib import Path
from ipaddress import ip_address
from urllib.parse import urlsplit

BASE_DIR = Path(__file__).resolve().parent.parent


def _load_env_file():
    """Tiny .env loader (no extra dependency). Real env vars win."""
    path = BASE_DIR / '.env'
    if not path.exists():
        return
    for line in path.read_text(encoding='utf-8').splitlines():
        line = line.strip()
        if not line or line.startswith('#') or '=' not in line:
            continue
        key, value = line.split('=', 1)
        os.environ.setdefault(key.strip(), value.strip())


_load_env_file()


def env(name, default=''):
    return os.environ.get(name, default)


SECRET_KEY = env('DJANGO_SECRET_KEY', 'django-insecure-dev-only-change-me')
FIELD_ENCRYPTION_KEY = env('FIELD_ENCRYPTION_KEY', '')
DEBUG = env('DJANGO_DEBUG', 'True').lower() == 'true'
ALLOWED_HOSTS = [h.strip() for h in env(
    'DJANGO_ALLOWED_HOSTS',
    '127.0.0.1,localhost,10.0.2.2',
).split(',') if h.strip()]

INSTALLED_APPS = [
    'django.contrib.admin',
    'django.contrib.auth',
    'django.contrib.contenttypes',
    'django.contrib.sessions',
    'django.contrib.messages',
    'django.contrib.staticfiles',
    'corsheaders',
    'rest_framework',
    'rest_framework.authtoken',
    'django_celery_beat',
    'api',
    'apps.ai_assistant.apps.AIAssistantConfig',
    'apps.document_ai.apps.DocumentAIConfig',
    'apps.automation.apps.AutomationConfig',
    'apps.machine_learning.apps.MachineLearningConfig',
    'apps.voice_ai.apps.VoiceAIConfig',
]

MIDDLEWARE = [
    'corsheaders.middleware.CorsMiddleware',   # must be first
    'django.middleware.security.SecurityMiddleware',
    'django.contrib.sessions.middleware.SessionMiddleware',
    'django.middleware.common.CommonMiddleware',
    'django.middleware.csrf.CsrfViewMiddleware',
    'django.contrib.auth.middleware.AuthenticationMiddleware',
    'api.middleware.AuditLogMiddleware',
    'django.contrib.messages.middleware.MessageMiddleware',
    'django.middleware.clickjacking.XFrameOptionsMiddleware',
]

ROOT_URLCONF = 'config.urls'

TEMPLATES = [
    {
        'BACKEND': 'django.template.backends.django.DjangoTemplates',
        'DIRS': [],
        'APP_DIRS': True,
        'OPTIONS': {
            'context_processors': [
                'django.template.context_processors.request',
                'django.contrib.auth.context_processors.auth',
                'django.contrib.messages.context_processors.messages',
            ],
        },
    },
]

WSGI_APPLICATION = 'config.wsgi.application'

if env('DB_ENGINE', 'mysql') == 'sqlite':      # used only for quick local tests
    DATABASES = {'default': {
        'ENGINE': 'django.db.backends.sqlite3',
        'NAME': BASE_DIR / 'db.sqlite3',
    }}
else:
    DATABASES = {'default': {
        'ENGINE': 'django.db.backends.mysql',
        'NAME': env('DB_NAME', 'ilogic_db'),
        'USER': env('DB_USER', 'root'),
        'PASSWORD': env('DB_PASSWORD'),
        'HOST': env('DB_HOST', '127.0.0.1'),
        'PORT': env('DB_PORT', '3306'),
        'OPTIONS': {'charset': 'utf8mb4'},
    }}

AI_PROVIDER = env('AI_PROVIDER', 'ollama').strip().lower()
OLLAMA_BASE_URL = env('OLLAMA_BASE_URL', 'http://127.0.0.1:11434').rstrip('/')
OLLAMA_MODEL = env('OLLAMA_MODEL', 'qwen3:0.6b').strip()
OLLAMA_TIMEOUT_SECONDS = int(env('OLLAMA_TIMEOUT_SECONDS', '180'))
OLLAMA_NUM_CTX = int(env('OLLAMA_NUM_CTX', '2048'))
OLLAMA_MAX_OUTPUT_TOKENS = int(env('OLLAMA_MAX_OUTPUT_TOKENS', '1024'))

AUTH_PASSWORD_VALIDATORS = [
    {'NAME': 'django.contrib.auth.password_validation.UserAttributeSimilarityValidator'},
    {'NAME': 'django.contrib.auth.password_validation.MinimumLengthValidator'},
    {'NAME': 'django.contrib.auth.password_validation.CommonPasswordValidator'},
    {'NAME': 'django.contrib.auth.password_validation.NumericPasswordValidator'},
]

LANGUAGE_CODE = 'en-us'
TIME_ZONE = 'Asia/Kolkata'
USE_I18N = True
USE_TZ = True

STATIC_URL = 'static/'
DEFAULT_AUTO_FIELD = 'django.db.models.AutoField'

# Photos are sent as base64 inside JSON, so allow bigger request bodies.
DATA_UPLOAD_MAX_MEMORY_SIZE = 15 * 1024 * 1024

REST_FRAMEWORK = {
    'DEFAULT_AUTHENTICATION_CLASSES': [
        'rest_framework.authentication.TokenAuthentication',
    ],
    'DEFAULT_PERMISSION_CLASSES': [
        'rest_framework.permissions.IsAuthenticated',
    ],
    'DEFAULT_THROTTLE_RATES': {
        'ai_assistant': env('AI_ASSISTANT_RATE_LIMIT', '20/hour'),
    },
}

AI_VOICE_MAX_UPLOAD_BYTES = int(env('AI_VOICE_MAX_UPLOAD_BYTES', '26214400'))

# Phase 6 n8n external integrations (credentials stay on backend/n8n).
N8N_WEBHOOK_BASE_URL = env('N8N_WEBHOOK_BASE_URL', '')
N8N_WEBHOOK_SECRET = env('N8N_WEBHOOK_SECRET', '')
N8N_WEBHOOK_TIMEOUT_SECONDS = int(env('N8N_WEBHOOK_TIMEOUT_SECONDS', '20'))
N8N_CALLBACK_TIMESTAMP_TOLERANCE_SECONDS = int(
    env('N8N_CALLBACK_TIMESTAMP_TOLERANCE_SECONDS', '300')
)

CELERY_BROKER_URL = env('CELERY_BROKER_URL', env('REDIS_URL', 'redis://127.0.0.1:6379/0'))
CELERY_RESULT_BACKEND = env(
    'CELERY_RESULT_BACKEND',
    env('REDIS_URL', 'redis://127.0.0.1:6379/1'),
)
CELERY_BEAT_SCHEDULER = 'django_celery_beat.schedulers:DatabaseScheduler'
CELERY_TIMEZONE = TIME_ZONE
CELERY_TASK_TRACK_STARTED = True
CELERY_TASK_ACKS_LATE = True
CELERY_TASK_REJECT_ON_WORKER_LOST = True
CELERY_TASK_ALWAYS_EAGER = env('CELERY_TASK_ALWAYS_EAGER', 'False').lower() == 'true'
CELERY_TASK_EAGER_PROPAGATES = env('CELERY_TASK_EAGER_PROPAGATES', 'True').lower() == 'true'
CELERY_TASK_DEFAULT_RETRY_DELAY = int(env('CELERY_TASK_DEFAULT_RETRY_DELAY', '30'))
CELERY_TASK_MAX_RETRIES = int(env('CELERY_TASK_MAX_RETRIES', '3'))
CELERY_TASK_SOFT_TIME_LIMIT = int(env('CELERY_TASK_SOFT_TIME_LIMIT', '300'))
CELERY_TASK_TIME_LIMIT = int(env('CELERY_TASK_TIME_LIMIT', '360'))

# Flutter web (Chrome) calls the API from another origin.
CORS_ALLOW_ALL_ORIGINS = DEBUG

DEFAULT_COUNTRY_CODE = env('DEFAULT_COUNTRY_CODE', '91')
EXPIRY_ALERT_DAYS = int(env('EXPIRY_ALERT_DAYS', '30'))
AI_EXPIRY_REMINDER_DAYS = tuple(
    int(value.strip())
    for value in env('AI_EXPIRY_REMINDER_DAYS', '30,15,7,1').split(',')
    if value.strip()
)

AI_DOCUMENT_MAX_UPLOAD_BYTES = int(env('AI_DOCUMENT_MAX_UPLOAD_BYTES', str(8 * 1024 * 1024)))
AI_DOCUMENT_MAX_PDF_PAGES = int(env('AI_DOCUMENT_MAX_PDF_PAGES', '20'))
AI_DOCUMENT_LOW_CONFIDENCE_THRESHOLD = float(
    env('AI_DOCUMENT_LOW_CONFIDENCE_THRESHOLD', '0.75')
)
AI_DOCUMENT_STORAGE_ROOT = env(
    'AI_DOCUMENT_STORAGE_ROOT',
    str(BASE_DIR / 'private_document_uploads'),
)
WHISPER_CPP_EXECUTABLE = env('WHISPER_CPP_EXECUTABLE', '').strip()
WHISPER_CPP_MODEL = env('WHISPER_CPP_MODEL', '').strip()
WHISPER_CPP_TIMEOUT_SECONDS = int(env('WHISPER_CPP_TIMEOUT_SECONDS', '120'))
WHISPER_CPP_THREADS = int(env('WHISPER_CPP_THREADS', '2'))
if WHISPER_CPP_TIMEOUT_SECONDS <= 0 or not 1 <= WHISPER_CPP_THREADS <= 16:
    raise ValueError('Whisper timeout and thread count are out of range.')
ML_MIN_TRAINING_ROWS = int(env('ML_MIN_TRAINING_ROWS', '30'))
ML_LEAD_POSITIVE_STATUSES = tuple(
    value.strip().casefold()
    for value in env('ML_LEAD_POSITIVE_STATUSES', '').split(',')
    if value.strip()
)
ML_LEAD_NEGATIVE_STATUSES = tuple(
    value.strip().casefold()
    for value in env('ML_LEAD_NEGATIVE_STATUSES', '').split(',')
    if value.strip()
)
AI_MODEL_STORAGE_ROOT = env(
    'AI_MODEL_STORAGE_ROOT',
    str(BASE_DIR / 'private_ml_models'),
)
PADDLE_OCR_LANG = env('PADDLE_OCR_LANG', 'en')
PADDLE_OCR_VERSION = env('PADDLE_OCR_VERSION', 'PP-OCRv4')
PADDLE_OCR_CPU_THREADS = int(env('PADDLE_OCR_CPU_THREADS', '2'))
PADDLE_OCR_MODEL_CACHE = Path(
    env('PADDLE_OCR_MODEL_CACHE', str(BASE_DIR / '.paddlex'))
).expanduser()
if not PADDLE_OCR_MODEL_CACHE.is_absolute():
    PADDLE_OCR_MODEL_CACHE = BASE_DIR / PADDLE_OCR_MODEL_CACHE
if AI_DOCUMENT_MAX_UPLOAD_BYTES <= 0 or AI_DOCUMENT_MAX_PDF_PAGES <= 0:
    raise ValueError('Document upload size and PDF page limits must be positive.')
if ML_MIN_TRAINING_ROWS < 4:
    raise ValueError('ML_MIN_TRAINING_ROWS must be at least 4.')
if set(ML_LEAD_POSITIVE_STATUSES) & set(ML_LEAD_NEGATIVE_STATUSES):
    raise ValueError('Lead outcome status mappings must not overlap.')
if not 0 <= AI_DOCUMENT_LOW_CONFIDENCE_THRESHOLD <= 1:
    raise ValueError('AI_DOCUMENT_LOW_CONFIDENCE_THRESHOLD must be between 0 and 1.')
if not 1 <= PADDLE_OCR_CPU_THREADS <= 16:
    raise ValueError('PADDLE_OCR_CPU_THREADS must be between 1 and 16.')
if PADDLE_OCR_VERSION not in ('PP-OCRv3', 'PP-OCRv4', 'PP-OCRv5', 'PP-OCRv6'):
    raise ValueError('PADDLE_OCR_VERSION must be PP-OCRv3, PP-OCRv4, PP-OCRv5, or PP-OCRv6.')
if AI_PROVIDER != 'ollama':
    raise ValueError('AI_PROVIDER must be ollama; paid AI providers are not supported.')
ollama_url = urlsplit(OLLAMA_BASE_URL)
if (
    ollama_url.scheme not in {'http', 'https'}
    or not ollama_url.hostname
    or ollama_url.username
    or ollama_url.password
):
    raise ValueError('OLLAMA_BASE_URL must be an HTTP(S) URL without credentials.')
try:
    ollama_is_local = (
        ollama_url.hostname.lower() == 'localhost'
        or ip_address(ollama_url.hostname).is_loopback
    )
except ValueError:
    ollama_is_local = False
if not ollama_is_local:
    raise ValueError('OLLAMA_BASE_URL must point to this machine only.')
if not OLLAMA_MODEL or OLLAMA_TIMEOUT_SECONDS <= 0:
    raise ValueError('OLLAMA_MODEL and a positive OLLAMA_TIMEOUT_SECONDS are required.')
if not 512 <= OLLAMA_NUM_CTX <= 32768:
    raise ValueError('OLLAMA_NUM_CTX must be between 512 and 32768.')
if not 1 <= OLLAMA_MAX_OUTPUT_TOKENS <= 8192:
    raise ValueError('OLLAMA_MAX_OUTPUT_TOKENS must be between 1 and 8192.')
AI_FEATURE_FLAGS = {
    feature: env(f'AI_{feature.upper()}_ENABLED', 'true').lower() == 'true'
    for feature in (
        'autofill', 'document_analyzer', 'resume_analyzer', 'smart_search',
        'assistant', 'content_generation', 'daily_report', 'customer_follow_up',
        'intern_summary', 'business_email', 'meeting_notes', 'voice_assistant',
        'enquiry_classification', 'task_assignment', 'skill_gap',
        'business_recommendations', 'duplicate_detection', 'analytics',
        'reminders', 'whatsapp', 'llm_test',
    )
}
WHATSAPP_ACCESS_TOKEN = env('WHATSAPP_ACCESS_TOKEN', '')
WHATSAPP_PHONE_NUMBER_ID = env('WHATSAPP_PHONE_NUMBER_ID', '')
WHATSAPP_TEMPLATE_NAME = env('WHATSAPP_TEMPLATE_NAME', '')
WHATSAPP_TEMPLATE_LANGUAGE = env('WHATSAPP_TEMPLATE_LANGUAGE', 'en')
WHATSAPP_API_VERSION = env('WHATSAPP_API_VERSION', 'v22.0')
TWILIO_ACCOUNT_SID = env('TWILIO_ACCOUNT_SID', '')
TWILIO_AUTH_TOKEN = env('TWILIO_AUTH_TOKEN', '')
TWILIO_FROM_NUMBER = env('TWILIO_FROM_NUMBER', '')
EMAIL_HOST = env('EMAIL_HOST', '')
EMAIL_PORT = int(env('EMAIL_PORT', '587'))
EMAIL_HOST_USER = env('EMAIL_HOST_USER', '')
EMAIL_HOST_PASSWORD = env('EMAIL_HOST_PASSWORD', '')
EMAIL_USE_TLS = env('EMAIL_USE_TLS', 'True').lower() == 'true'
DEFAULT_FROM_EMAIL = env('DEFAULT_FROM_EMAIL', '')

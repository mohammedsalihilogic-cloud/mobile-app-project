from django.urls import include, path

from . import ai_views, views
from apps.automation import views as automation_views

urlpatterns = [
    # auth
    path('login/', views.login),
    path('logout/', views.logout),

    # employees
    path('employees/', views.EmployeeListCreateAPI.as_view()),
    path('employees/<int:pk>/', views.EmployeeDetailAPI.as_view()),

    # customers
    path('customers/', views.CustomerListCreateAPI.as_view()),
    path('customers/<int:pk>/', views.CustomerDetailAPI.as_view()),

    # interns
    path('interns/', views.InternListCreateAPI.as_view()),
    path('interns/<int:pk>/', views.InternDetailAPI.as_view()),

    # history records (payments, follow-ups, attendance, ...)
    path('records/', views.RecordListCreateAPI.as_view()),
    path('records/<int:pk>/', views.RecordDetailAPI.as_view()),

    # administrator-only staff management and audit visibility
    path('admin/users/', views.AdminUserListCreateAPI.as_view()),
    path('admin/users/<int:pk>/', views.AdminUserDetailAPI.as_view()),
    path('admin/audit-logs/', views.AdminAuditLogAPI.as_view()),

    # licence / AMC expiry alerts
    path('alerts/', views.alerts),

    # AI auto-fill (employee / intern / customer; file or pasted text)
    path('autofill/', views.autofill),
    path('resume-parse/', views.resume_parse),   # old name, same view

    # next free ID (CLI-001, EMP-001, INT-001)
    path('next-code/', views.next_code),

    # AI features and automations
    path('ai/', include('apps.ai_assistant.urls')),
    path('document-ai/', include('apps.document_ai.urls')),
    path('voice/', include('apps.voice_ai.urls')),
    path('automation/task-logs/', automation_views.task_logs),
    path('automation/n8n/callback/', automation_views.n8n_callback),
    path('automation/n8n/logs/', automation_views.n8n_workflow_logs),
    path('ml/', include('apps.machine_learning.urls')),
    path('ai/features/', ai_views.ai_features),
    path('ai/llm/test/', ai_views.llm_test),
    path('ai/search/', ai_views.smart_search),
    path('ai/assistant/', ai_views.office_assistant),
    path('ai/generate/', ai_views.generate_draft),
    path('ai/insights/', ai_views.business_insights),
    path('ai/duplicates/', ai_views.duplicate_candidates),
    path('ai/notifications/', ai_views.notifications),
    path('ai/usage/quota/', ai_views.ai_quota_settings),
    path('ai/notifications/<int:pk>/read/', ai_views.mark_notification_read),
    path('ai/notifications/<int:pk>/approve/', ai_views.approve_whatsapp_draft),
    path('ai/drafts/', ai_views.output_drafts),
    path('ai/reminders/', ai_views.schedule_reminder),
    path('ai/whatsapp/queue/', ai_views.queue_whatsapp_draft),
    path('ai/whatsapp/consent/', ai_views.whatsapp_consent),
]

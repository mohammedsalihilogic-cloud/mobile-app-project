from django.contrib import admin

from .models import (
    AIContactConsent,
    AIDeliveryLog,
    AIFeatureFlag,
    AIOutputDraft,
    AIUsageLog,
    AINotification,
    AIScheduledJob,
    Customer,
    Employee,
    Intern,
    Record,
)
from apps.automation.models import ReminderLog, TaskExecutionLog

for m in (Employee, Customer, Intern, Record):
    admin.site.register(m)


@admin.register(AIUsageLog)
class AIUsageLogAdmin(admin.ModelAdmin):
    list_display = ('feature', 'user', 'model', 'succeeded', 'duration_ms', 'created_at')
    list_filter = ('feature', 'succeeded', 'created_at')
    readonly_fields = ('user', 'feature', 'model', 'succeeded', 'duration_ms',
                       'input_tokens', 'output_tokens', 'error_code', 'created_at')

    def has_add_permission(self, request):
        return False

    def has_view_permission(self, request, obj=None):
        return request.user.is_staff

    def has_change_permission(self, request, obj=None):
        return False

    def has_delete_permission(self, request, obj=None):
        return False


@admin.register(AIFeatureFlag)
class AIFeatureFlagAdmin(admin.ModelAdmin):
    list_display = ('feature', 'enabled', 'updated_at', 'updated_by')
    list_editable = ('enabled',)
    readonly_fields = ('updated_at',)


@admin.register(AIScheduledJob)
class AIScheduledJobAdmin(admin.ModelAdmin):
    list_display = ('job_type', 'scheduled_for', 'status', 'attempts', 'updated_at')
    list_filter = ('job_type', 'status')
    readonly_fields = ('job_type', 'scheduled_for', 'payload', 'dedupe_key',
                       'attempts', 'last_error', 'created_at', 'updated_at')


for model in (AINotification, AIDeliveryLog, AIOutputDraft, AIContactConsent):
    admin.site.register(model)


@admin.register(ReminderLog)
class ReminderLogAdmin(admin.ModelAdmin):
    list_display = ('entity_type', 'entity_id', 'reminder_type', 'reminder_date', 'notification')
    list_filter = ('reminder_type', 'reminder_date')
    readonly_fields = ('entity_type', 'entity_id', 'reminder_type', 'reminder_date',
                       'notification', 'created_at')

    def has_add_permission(self, request):
        return False

    def has_change_permission(self, request, obj=None):
        return False


@admin.register(TaskExecutionLog)
class TaskExecutionLogAdmin(admin.ModelAdmin):
    list_display = ('task_name', 'status', 'started_at', 'ended_at', 'retries')
    list_filter = ('task_name', 'status')
    readonly_fields = ('celery_task_id', 'task_name', 'status', 'started_at',
                       'ended_at', 'error', 'retries')

    def has_add_permission(self, request):
        return False

    def has_change_permission(self, request, obj=None):
        return False

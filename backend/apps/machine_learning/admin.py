from django.contrib import admin

from .models import ModelRegistry


@admin.register(ModelRegistry)
class ModelRegistryAdmin(admin.ModelAdmin):
    list_display = (
        'use_case', 'version', 'algorithm', 'training_rows', 'is_active',
        'created_at',
    )
    list_filter = ('use_case', 'is_active')
    readonly_fields = (
        'version', 'algorithm', 'artifact_name', 'artifact_sha256',
        'training_rows', 'feature_names', 'metrics', 'created_by', 'created_at',
    )
    search_fields = ('use_case', 'algorithm')

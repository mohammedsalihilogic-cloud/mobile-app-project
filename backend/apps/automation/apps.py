from django.apps import AppConfig


class AutomationConfig(AppConfig):
    default_auto_field = 'django.db.models.AutoField'
    name = 'apps.automation'

    def ready(self):
        from . import signals

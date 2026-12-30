from django.apps import AppConfig


class MachineLearningConfig(AppConfig):
    default_auto_field = 'django.db.models.AutoField'
    name = 'apps.machine_learning'
    verbose_name = 'Machine learning'

    def ready(self):
        from . import signals


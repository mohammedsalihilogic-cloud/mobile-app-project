import api.models
from django.db import migrations, models


def add_exhausted_threshold(apps, schema_editor):
    quota_settings = apps.get_model('api', 'AIQuotaSettings')
    for config in quota_settings.objects.all().iterator():
        warnings = config.warning_percentages
        if isinstance(warnings, list) and set(warnings) == {80, 90}:
            config.warning_percentages = [80, 90, 100]
            config.save(update_fields=['warning_percentages'])


class Migration(migrations.Migration):

    dependencies = [
        ('api', '0003_aiquotasettings'),
    ]

    operations = [
        migrations.AddField(
            model_name='aiquotasettings',
            name='sms_enabled',
            field=models.BooleanField(default=True),
        ),
        migrations.RunPython(add_exhausted_threshold, migrations.RunPython.noop),
        migrations.AlterField(
            model_name='aiquotasettings',
            name='warning_percentages',
            field=models.JSONField(default=api.models.default_ai_quota_warnings),
        ),
        migrations.AlterField(
            model_name='ainotification',
            name='channel',
            field=models.CharField(
                choices=[
                    ('in_app', 'In app'),
                    ('email', 'Email'),
                    ('whatsapp', 'WhatsApp'),
                    ('sms', 'SMS'),
                ],
                default='in_app',
                max_length=12,
            ),
        ),
        migrations.AlterField(
            model_name='aideliverylog',
            name='channel',
            field=models.CharField(
                choices=[
                    ('in_app', 'In app'),
                    ('email', 'Email'),
                    ('whatsapp', 'WhatsApp'),
                    ('sms', 'SMS'),
                ],
                max_length=12,
            ),
        ),
    ]

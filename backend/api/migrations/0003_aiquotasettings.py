from django.db import migrations, models


def default_warning_percentages():
    return [80, 90]


class Migration(migrations.Migration):

    dependencies = [
        ('api', '0002_customer_employee_intern_record_and_more'),
    ]

    operations = [
        migrations.CreateModel(
            name='AIQuotaSettings',
            fields=[
                ('id', models.AutoField(auto_created=True, primary_key=True, serialize=False, verbose_name='ID')),
                ('monthly_token_limit', models.PositiveBigIntegerField(default=0)),
                ('warning_percentages', models.JSONField(default=default_warning_percentages)),
                ('in_app_enabled', models.BooleanField(default=True)),
                ('email_enabled', models.BooleanField(default=True)),
                ('whatsapp_enabled', models.BooleanField(default=True)),
                ('whatsapp_phone', models.CharField(blank=True, max_length=32)),
                ('sms_phone', models.CharField(blank=True, max_length=32)),
                ('updated_at', models.DateTimeField(auto_now=True)),
            ],
            options={
                'verbose_name': 'AI quota settings',
                'verbose_name_plural': 'AI quota settings',
            },
        ),
    ]

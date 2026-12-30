from django.conf import settings
from django.db import migrations, models


class Migration(migrations.Migration):
    initial = True

    dependencies = [
        migrations.swappable_dependency(settings.AUTH_USER_MODEL),
    ]

    operations = [
        migrations.SeparateDatabaseAndState(
            database_operations=[
                migrations.RunSQL(
                    sql=(
                        'CREATE TABLE [authtoken_token] ('
                        '[key] nvarchar(40) NOT NULL PRIMARY KEY, '
                        '[created] datetimeoffset NOT NULL, '
                        '[user_id] bigint NOT NULL UNIQUE, '
                        'CONSTRAINT [authtoken_token_user_id_auth_user_id_fk] '
                        'FOREIGN KEY ([user_id]) REFERENCES [auth_user] ([id])'
                        ')'
                    ),
                    reverse_sql='DROP TABLE [authtoken_token]',
                ),
            ],
            state_operations=[
                migrations.CreateModel(
                    name='Token',
                    fields=[
                        ('key', models.CharField(
                            max_length=40, primary_key=True, serialize=False,
                            verbose_name='Key')),
                        ('created', models.DateTimeField(
                            auto_now_add=True, verbose_name='Created')),
                        ('user', models.OneToOneField(
                            on_delete=models.deletion.CASCADE,
                            related_name='auth_token',
                            to=settings.AUTH_USER_MODEL,
                            verbose_name='User')),
                    ],
                    options={
                        'verbose_name': 'Token',
                        'verbose_name_plural': 'Tokens',
                    },
                ),
                migrations.CreateModel(
                    name='TokenProxy',
                    fields=[],
                    options={
                        'verbose_name': 'Token',
                        'verbose_name_plural': 'Tokens',
                        'proxy': True,
                        'indexes': [],
                        'constraints': [],
                    },
                    bases=('authtoken.token',),
                ),
            ],
        ),
    ]

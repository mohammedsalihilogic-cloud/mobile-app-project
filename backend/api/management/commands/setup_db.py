from django.apps import apps
from django.core.management.base import BaseCommand
from django.db import connection


class Command(BaseCommand):
    help = ('Create missing tables and add missing columns for the api app. '
            'Existing data is never modified or dropped.')

    def handle(self, *args, **options):
        models = list(apps.get_app_config('api').get_models())
        with connection.cursor() as cursor:
            existing = set(connection.introspection.table_names(cursor))

        for model in models:
            table = model._meta.db_table
            if table not in existing:
                with connection.schema_editor() as editor:
                    editor.create_model(model)
                self.stdout.write(self.style.SUCCESS(f'created table  {table}'))
                continue

            with connection.cursor() as cursor:
                columns = {c.name for c in
                           connection.introspection.get_table_description(cursor, table)}
            added = []
            for field in model._meta.local_fields:
                if field.column not in columns:
                    with connection.schema_editor() as editor:
                        editor.add_field(model, field)
                    added.append(field.column)
            if added:
                self.stdout.write(self.style.SUCCESS(
                    f'updated table {table}: added {", ".join(added)}'))
            else:
                self.stdout.write(f'ok            {table}')

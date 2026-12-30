from django.core.management.base import BaseCommand
from django.db import connection

from api.models import Customer, Employee, Intern


class Command(BaseCommand):
    help = 'Verify the Django <-> database connection and show row counts.'

    def handle(self, *args, **options):
        s = connection.settings_dict
        self.stdout.write(f"Engine : {s['ENGINE']}")
        self.stdout.write(f"DB     : {s['NAME']} @ {s.get('HOST') or ''}:{s.get('PORT') or ''} "
                          f"(user {s.get('USER') or '-'})")
        try:
            with connection.cursor() as cur:
                cur.execute('SELECT 1')
            self.stdout.write(self.style.SUCCESS('Connection OK'))
        except Exception as exc:                       # noqa: BLE001
            self.stdout.write(self.style.ERROR(f'Connection FAILED: {exc}'))
            return
        for model in (Employee, Customer, Intern):
            try:
                self.stdout.write(f'{model._meta.db_table:<10} rows: {model.objects.count()}')
            except Exception as exc:                   # noqa: BLE001
                self.stdout.write(self.style.WARNING(
                    f'{model._meta.db_table:<10} problem: {exc}  -> run: python manage.py setup_db'))

from django.core.management.base import BaseCommand

from api.views import build_alerts


class Command(BaseCommand):
    help = ('Print licence/AMC expiry alerts with ready-to-open WhatsApp links. '
            'Schedule daily (Windows Task Scheduler / cron).')

    def add_arguments(self, parser):
        parser.add_argument('--days', type=int, default=None)

    def handle(self, *args, **options):
        items = build_alerts(options['days'])
        if not items:
            self.stdout.write('No licence / AMC expiries in the alert window.')
            return
        from urllib.parse import quote
        for a in items:
            link = (f"https://wa.me/{a['whatsapp_number']}?text={quote(a['message'])}"
                    if a['whatsapp_number'] else '(no WhatsApp/phone number)')
            self.stdout.write(f"[{a['state'].upper():8}] {a['company_name']} - {a['type']} "
                              f"{a['expiry_date']} ({a['days_left']}d)\n    {link}")

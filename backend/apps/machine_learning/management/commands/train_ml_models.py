import json

from django.core.management.base import BaseCommand

from services.prediction_service import USE_CASES, train_all_models, train_model


class Command(BaseCommand):
    help = 'Train eligible ML models from validated application data.'

    def add_arguments(self, parser):
        parser.add_argument(
            '--use-case',
            choices=sorted(USE_CASES),
            help='Train only the selected use case.',
        )

    def handle(self, *args, **options):
        if options['use_case']:
            results = {
                options['use_case']: train_model(options['use_case']),
            }
        else:
            results = train_all_models()
        self.stdout.write(json.dumps(results, ensure_ascii=False, sort_keys=True))


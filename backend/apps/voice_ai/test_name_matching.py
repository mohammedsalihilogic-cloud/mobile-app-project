from types import SimpleNamespace
from unittest.mock import patch

from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import SimpleTestCase
from rest_framework.test import APIRequestFactory, force_authenticate

from apps.voice_ai.views import transcribe
from apps.voice_ai.name_matching import (
    build_voice_hotwords,
    find_uncertain_voice_name_matches,
    get_visible_voice_names,
)


class VoiceNameMatchingTests(SimpleTestCase):
    def test_only_staff_and_admin_users_load_names(self):
        user = SimpleNamespace(
            is_authenticated=True,
            is_staff=False,
            is_superuser=False,
        )
        with patch('apps.voice_ai.name_matching.Employee.objects') as employees:
            self.assertEqual(get_visible_voice_names(user), [])
            employees.order_by.assert_not_called()

    def test_visible_names_cover_all_three_allowed_record_types(self):
        user = SimpleNamespace(
            is_authenticated=True,
            is_staff=True,
            is_superuser=False,
        )
        with (
            patch('apps.voice_ai.name_matching.Employee.objects') as employees,
            patch('apps.voice_ai.name_matching.Intern.objects') as interns,
            patch('apps.voice_ai.name_matching.Customer.objects') as customers,
        ):
            employees.order_by.return_value.values_list.return_value = [(1, 'Ravi')]
            interns.order_by.return_value.values_list.return_value = [(2, 'Meena')]
            customers.order_by.return_value.values_list.return_value = [(3, 'Acme Ltd')]

            records = get_visible_voice_names(user)

        self.assertEqual(
            records,
            [
                {'id': 1, 'entity_type': 'employee', 'name': 'Ravi'},
                {'id': 2, 'entity_type': 'intern', 'name': 'Meena'},
                {'id': 3, 'entity_type': 'customer', 'name': 'Acme Ltd'},
            ],
        )
        employees.order_by.assert_called_once_with('-id')
        interns.order_by.assert_called_once_with('-id')
        customers.order_by.assert_called_once_with('-id')

    def test_transcribe_returns_fuzzy_record_choices(self):
        user = SimpleNamespace(
            pk=42,
            is_authenticated=True,
            is_staff=True,
            is_superuser=False,
        )
        request = APIRequestFactory().post(
            '/api/voice/transcribe/',
            {
                'file': SimpleUploadedFile(
                    'voice.wav',
                    b'RIFF\x00\x00\x00\x00WAVE',
                    content_type='audio/wav',
                ),
                'language': 'en',
            },
            format='multipart',
        )
        force_authenticate(request, user=user)
        records = [
            {'id': 7, 'entity_type': 'employee', 'name': 'Ravi'},
        ]
        with (
            patch(
                'apps.voice_ai.views.get_visible_voice_names',
                return_value=records,
            ),
            patch(
                'apps.voice_ai.views.transcribe_audio',
                return_value='Mark attendance for employee ruby.',
            ) as transcribe_audio,
        ):
            response = transcribe(request)

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data['text'], 'Mark attendance for employee ruby.')
        self.assertEqual(response.data['name_matches'][0]['recognized_text'], 'ruby')
        self.assertEqual(
            response.data['name_matches'][0]['options'][0]['name'],
            'Ravi',
        )
        transcribe_audio.assert_called_once()
        self.assertEqual(
            transcribe_audio.call_args.kwargs['hotwords'],
            'Ravi',
        )

    def test_hotwords_are_short_and_include_each_record_type(self):
        records = [
            {'id': index, 'entity_type': entity_type, 'name': f'{entity_type} {index}'}
            for entity_type in ('employee', 'intern', 'customer')
            for index in range(1, 20)
        ]

        hotwords = build_voice_hotwords(records)

        self.assertLessEqual(len(hotwords), 256)
        self.assertIn('employee 1', hotwords)
        self.assertIn('intern 1', hotwords)
        self.assertIn('customer 1', hotwords)

    def test_fuzzy_name_is_returned_as_a_user_choice_not_auto_selected(self):
        records = [
            {'id': 7, 'entity_type': 'employee', 'name': 'Ravi'},
        ]

        matches = find_uncertain_voice_name_matches(
            'Mark attendance for employee ruby.',
            records,
        )

        self.assertEqual(len(matches), 1)
        self.assertEqual(matches[0]['recognized_text'], 'ruby')
        self.assertEqual(
            matches[0]['options'],
            [{'id': 7, 'entity_type': 'employee', 'name': 'Ravi'}],
        )

    def test_phonetic_matches_surface_misheard_employee_and_intern_names(self):
        records = [
            {'id': 7, 'entity_type': 'employee', 'name': 'Ravi'},
            {'id': 9, 'entity_type': 'intern', 'name': 'Meena'},
        ]

        matches = find_uncertain_voice_name_matches(
            'Mark attendance for employee ruby and the intern may not.',
            records,
        )

        self.assertEqual(
            [(match['recognized_text'], match['options'][0]['name']) for match in matches],
            [('ruby', 'Ravi'), ('may not', 'Meena')],
        )

    def test_duplicate_exact_names_are_disambiguated_but_unique_exact_is_not(self):
        duplicates = [
            {'id': 7, 'entity_type': 'employee', 'name': 'Ravi'},
            {'id': 8, 'entity_type': 'employee', 'name': 'Ravi'},
        ]

        matches = find_uncertain_voice_name_matches(
            'Show employee Ravi attendance.',
            duplicates,
        )
        self.assertEqual([option['id'] for option in matches[0]['options']], [7, 8])
        self.assertEqual(
            find_uncertain_voice_name_matches(
                'Show employee Ravi attendance.',
                duplicates[:1],
            ),
            [],
        )

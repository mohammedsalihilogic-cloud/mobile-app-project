from unittest.mock import Mock, patch
from urllib.parse import parse_qs
from types import SimpleNamespace

from django.contrib.auth import get_user_model
from django.db import connection
from django.test import SimpleTestCase, TestCase, override_settings
from rest_framework.test import APIClient
from cryptography.fernet import Fernet

from . import ai_service
from .models import Customer, Employee, Intern, Record
from .views import _ai_parse, _is_image_upload, _redact_identity_and_bank_data


class SensitiveAutofillTests(SimpleTestCase):
    def test_redacts_pan_and_bank_identifiers_before_autofill(self):
        source = 'PAN: ABCDE1234F; bank account: ' + ''.join(['7'] * 12)
        clean = _redact_identity_and_bank_data(source)
        self.assertNotIn('ABCDE1234F', clean)
        self.assertNotIn(''.join(['7'] * 12), clean)

    def test_resume_image_upload_is_identified_for_rejection(self):
        self.assertTrue(_is_image_upload('resume.PNG'))
        self.assertFalse(_is_image_upload('resume.pdf'))

    def test_customer_image_upload_is_rejected_before_ai_processing(self):
        with self.assertRaisesRegex(ValueError, 'Customer image uploads are disabled'):
            _ai_parse(
                'customer',
                SimpleNamespace(name='card.PNG'),
                b'raw-image',
                '',
                user=None,
            )


class QuotaSmsDeliveryTests(SimpleTestCase):
    @override_settings(
        TWILIO_ACCOUNT_SID='AC' + '1' * 32,
        TWILIO_AUTH_TOKEN='test-token',
        TWILIO_FROM_NUMBER='+15005550006',
    )
    @patch('api.ai_service._record_delivery')
    @patch('api.ai_service.urlopen')
    def test_sends_sms_through_twilio(self, urlopen, record_delivery):
        response = Mock()
        urlopen.return_value.__enter__.return_value = response
        notification = Mock(body='Quota is nearly reached.')

        ai_service._send_quota_sms(notification, '+919876543210')

        request = urlopen.call_args.args[0]
        self.assertIn('/Messages.json', request.full_url)
        self.assertEqual(request.get_method(), 'POST')
        self.assertEqual(
            request.headers['Content-type'],
            'application/x-www-form-urlencoded',
        )
        self.assertEqual(
            parse_qs(request.data.decode('utf-8')),
            {
                'From': ['+15005550006'],
                'To': ['+919876543210'],
                'Body': ['Quota is nearly reached.'],
            },
        )
        self.assertTrue(request.headers['Authorization'].startswith('Basic '))
        self.assertEqual(notification.status, 'sent')
        notification.save.assert_called_once_with(update_fields=['status', 'sent_at'])
        record_delivery.assert_called_once_with(
            notification, 'sms', 'sent', 'Twilio accepted the SMS message.')

    @override_settings(
        TWILIO_ACCOUNT_SID='',
        TWILIO_AUTH_TOKEN='',
        TWILIO_FROM_NUMBER='',
    )
    @patch('api.ai_service._record_delivery')
    @patch('api.ai_service.urlopen')
    def test_missing_twilio_settings_records_failure(self, urlopen, record_delivery):
        notification = Mock(body='Quota is nearly reached.')

        ai_service._send_quota_sms(notification, '+919876543210')

        urlopen.assert_not_called()
        self.assertEqual(notification.status, 'failed')
        record_delivery.assert_called_once_with(
            notification, 'sms', 'failed', 'SMS recipient or Twilio settings are missing.')


class EmployeeSchemaApiTests(TestCase):
    """Exercise optional Employee columns in an isolated unmanaged-table fixture."""

    @classmethod
    def setUpClass(cls):
        cls._created_employee_table = (
            Employee._meta.db_table
            not in connection.introspection.table_names()
        )
        if cls._created_employee_table:
            with connection.schema_editor() as schema_editor:
                schema_editor.create_model(Employee)
        super().setUpClass()

    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        if cls._created_employee_table:
            with connection.schema_editor() as schema_editor:
                schema_editor.delete_model(Employee)

    def setUp(self):
        self.client = APIClient()
        staff = get_user_model().objects.create_user(
            username='employee-schema-staff',
            password='test-password',
            is_staff=True,
        )
        self.client.force_authenticate(staff)

    def test_add_edit_and_view_new_fields_with_legacy_employee(self):
        old = Employee.objects.create(
            employee_code='EMP-LEGACY-091',
            employee_name='Legacy Employee',
            phone='9876543210',
        )

        old_response = self.client.get(f'/api/employees/{old.pk}/')
        self.assertEqual(old_response.status_code, 200)
        self.assertIsNone(old_response.data['work_location'])
        self.assertIsNone(old_response.data['probation_end_date'])

        edited = self.client.patch(
            f'/api/employees/{old.pk}/',
            {
                'work_location': 'Hybrid',
                'probation_end_date': '2027-01-31',
                'emergency_contact_relation': 'Parent',
                'offer_letter_given': True,
                'nda_signed': True,
                'assets_issued': 'Laptop',
            },
            format='json',
        )
        self.assertEqual(edited.status_code, 200)
        self.assertEqual(edited.data['work_location'], 'Hybrid')

        viewed = self.client.get(f'/api/employees/{old.pk}/')
        self.assertEqual(viewed.status_code, 200)
        self.assertEqual(viewed.data['emergency_contact_relation'], 'Parent')
        self.assertTrue(viewed.data['offer_letter_given'])

        added = self.client.post(
            '/api/employees/',
            {
                'employee_code': 'EMP-NEW-092',
                'employee_name': 'New Employee',
                'phone': '9876543211',
                'work_location': 'Office',
            },
            format='json',
        )
        self.assertEqual(added.status_code, 201)
        self.assertEqual(added.data['work_location'], 'Office')

    def test_employee_search_delete_and_database_persistence(self):
        employee = Employee.objects.create(
            employee_code='EMP-CRUD-101',
            employee_name='Persistent Employee',
            phone='9876543290',
            job_role='Django Engineer',
        )

        search = self.client.get(
            '/api/employees/',
            {'search': 'Django Engineer'},
        )
        self.assertEqual(search.status_code, 200)
        self.assertTrue(
            any(row['employee_code'] == 'EMP-CRUD-101' for row in search.data)
        )

        deleted = self.client.delete(
            f'/api/employees/{employee.pk}/',
        )
        self.assertEqual(deleted.status_code, 204)
        self.assertFalse(Employee.objects.filter(pk=employee.pk).exists())
        self.assertFalse(
            Employee.objects.filter(employee_code='EMP-CRUD-101').exists()
        )

        persisted = Employee.objects.create(
            employee_code='EMP-CRUD-102',
            employee_name='Restart Persisted Employee',
            phone='9876543291',
        )
        restart_client = APIClient()
        staff = get_user_model().objects.get(username='employee-schema-staff')
        restart_client.force_authenticate(staff)
        viewed = restart_client.get(f'/api/employees/{persisted.pk}/')
        self.assertEqual(viewed.status_code, 200)
        self.assertEqual(viewed.data['employee_name'], 'Restart Persisted Employee')

    def test_staff_cannot_write_admin_identity_or_bank_fields(self):
        response = self.client.post(
            '/api/employees/',
            {
                'employee_code': 'EMP-STAFF-093',
                'employee_name': 'Staff Employee',
                'phone': '9876543212',
                'aadhaar_last4': '1234',
            },
            format='json',
        )
        self.assertEqual(response.status_code, 403)

    @override_settings(FIELD_ENCRYPTION_KEY='')
    def test_admin_secrets_are_encrypted_and_only_last_four_are_returned(self):
        admin = get_user_model().objects.create_superuser(
            username='employee-schema-admin',
            password='test-password',
        )
        self.client.force_authenticate(admin)
        key = Fernet.generate_key().decode('ascii')
        with self.settings(FIELD_ENCRYPTION_KEY=key):
            response = self.client.post(
                '/api/employees/',
                {
                    'employee_code': 'EMP-ADMIN-094',
                    'employee_name': 'Admin Employee',
                    'phone': '9876543213',
                    'aadhaar_last4': '4321',
                    'pan': 'ABCDE1234F',
                    'account_number': '123456789012',
                },
                format='json',
            )
        self.assertEqual(response.status_code, 201, response.data)
        self.assertEqual(response.data['pan_last4'], '234F')
        self.assertEqual(response.data['account_last4'], '9012')
        self.assertNotIn('pan_encrypted', response.data)
        self.assertNotIn('bank_account_encrypted', response.data)
        self.assertNotIn('pan', response.data)
        self.assertNotIn('account_number', response.data)
        stored = Employee.objects.get(employee_code='EMP-ADMIN-094')
        cipher = Fernet(key.encode('ascii'))
        self.assertEqual(cipher.decrypt(stored.pan_encrypted.encode()).decode(), 'ABCDE1234F')
        self.assertEqual(cipher.decrypt(stored.bank_account_encrypted.encode()).decode(), '123456789012')


class CustomerSchemaApiTests(TestCase):
    @classmethod
    def setUpClass(cls):
        cls._created_customer_table = (
            Customer._meta.db_table not in connection.introspection.table_names()
        )
        if cls._created_customer_table:
            with connection.schema_editor() as schema_editor:
                schema_editor.create_model(Customer)
        cls._created_record_table = (
            Record._meta.db_table not in connection.introspection.table_names()
        )
        if cls._created_record_table:
            with connection.schema_editor() as schema_editor:
                schema_editor.create_model(Record)
        super().setUpClass()

    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        if cls._created_customer_table:
            with connection.schema_editor() as schema_editor:
                schema_editor.delete_model(Customer)
        if cls._created_record_table:
            with connection.schema_editor() as schema_editor:
                schema_editor.delete_model(Record)

    def setUp(self):
        self.client = APIClient()
        staff = get_user_model().objects.create_user(
            username='customer-schema-staff', password='test-password', is_staff=True)
        self.client.force_authenticate(staff)

    def test_add_edit_and_view_new_fields_with_legacy_customer(self):
        old = Customer.objects.create(client_code='CLI-LEGACY-091', company_name='Legacy Customer')
        old_response = self.client.get(f'/api/customers/{old.pk}/')
        self.assertEqual(old_response.status_code, 200)
        self.assertIsNone(old_response.data['website'])

        edited = self.client.patch(
            f'/api/customers/{old.pk}/',
            {
                'website': 'https://example.test',
                'contact_designation': 'Owner',
                'alternate_phone': '9876543214',
                'payment_mode': 'UPI',
                'payment_terms': 'Net 30',
                'follow_up_status': 'Contacted',
                'notes': 'Asked for a call next week',
                'whatsapp_consent': True,
            },
            format='json',
        )
        self.assertEqual(edited.status_code, 200, edited.data)
        viewed = self.client.get(f'/api/customers/{old.pk}/')
        self.assertEqual(viewed.data['payment_mode'], 'UPI')
        self.assertTrue(viewed.data['whatsapp_consent'])

        added = self.client.post(
            '/api/customers/',
            {
                'client_code': 'CLI-NEW-092',
                'company_name': 'New Customer',
                'contact_person': 'A Person',
                'phone': '9876543215',
                'website': 'https://customer.example',
            },
            format='json',
        )
        self.assertEqual(added.status_code, 201, added.data)
        self.assertEqual(added.data['website'], 'https://customer.example')

    def test_customer_search_delete_and_database_persistence(self):
        customer = Customer.objects.create(
            client_code='CLI-CRUD-101',
            company_name='Persistent Customer',
            contact_person='Search Contact',
            phone='9876543280',
            status='Active',
        )

        search = self.client.get(
            '/api/customers/',
            {'search': 'Search Contact'},
        )
        self.assertEqual(search.status_code, 200)
        self.assertTrue(
            any(row['client_code'] == 'CLI-CRUD-101' for row in search.data)
        )

        deleted = self.client.delete(f'/api/customers/{customer.pk}/')
        self.assertEqual(deleted.status_code, 204)
        self.assertFalse(Customer.objects.filter(pk=customer.pk).exists())

        persisted = Customer.objects.create(
            client_code='CLI-CRUD-102',
            company_name='Restart Persisted Customer',
            contact_person='Restart Contact',
            phone='9876543281',
        )
        restart_client = APIClient()
        staff = get_user_model().objects.get(username='customer-schema-staff')
        restart_client.force_authenticate(staff)
        viewed = restart_client.get(f'/api/customers/{persisted.pk}/')
        self.assertEqual(viewed.status_code, 200)
        self.assertEqual(viewed.data['company_name'], 'Restart Persisted Customer')

    def test_company_pan_is_admin_only_and_encrypted(self):
        denied = self.client.post(
            '/api/customers/',
            {
                'company_name': 'Restricted PAN Customer',
                'phone': '9876543216',
                'company_pan': 'ABCDE1234F',
            },
            format='json',
        )
        self.assertEqual(denied.status_code, 403)

        admin = get_user_model().objects.create_superuser(
            username='customer-schema-admin', password='test-password')
        self.client.force_authenticate(admin)
        key = Fernet.generate_key().decode('ascii')
        with self.settings(FIELD_ENCRYPTION_KEY=key):
            response = self.client.post(
                '/api/customers/',
                {
                    'company_name': 'Admin PAN Customer',
                    'contact_person': 'A Person',
                    'phone': '9876543217',
                    'company_pan': 'ABCDE1234F',
                },
                format='json',
            )
        self.assertEqual(response.status_code, 201, response.data)
        self.assertEqual(response.data['company_pan_last4'], '234F')
        self.assertNotIn('company_pan_encrypted', response.data)
        stored = Customer.objects.get(company_name='Admin PAN Customer')
        self.assertEqual(
            Fernet(key.encode('ascii')).decrypt(stored.company_pan_encrypted.encode()).decode(),
            'ABCDE1234F',
        )


class InternSchemaApiTests(TestCase):
    @classmethod
    def setUpClass(cls):
        cls._created_intern_table = (
            Intern._meta.db_table not in connection.introspection.table_names()
        )
        if cls._created_intern_table:
            with connection.schema_editor() as schema_editor:
                schema_editor.create_model(Intern)
        cls._created_record_table = (
            Record._meta.db_table not in connection.introspection.table_names()
        )
        if cls._created_record_table:
            with connection.schema_editor() as schema_editor:
                schema_editor.create_model(Record)
        super().setUpClass()

    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        if cls._created_intern_table:
            with connection.schema_editor() as schema_editor:
                schema_editor.delete_model(Intern)
        if cls._created_record_table:
            with connection.schema_editor() as schema_editor:
                schema_editor.delete_model(Record)

    def setUp(self):
        self.client = APIClient()
        staff = get_user_model().objects.create_user(
            username='intern-schema-staff', password='test-password', is_staff=True)
        self.client.force_authenticate(staff)

    def test_add_edit_and_view_new_fields_with_legacy_intern(self):
        old = Intern.objects.create(
            intern_code='INT-LEGACY-091', intern_name='Legacy Intern',
            phone='9876543220', college='Legacy College')
        old_response = self.client.get(f'/api/interns/{old.pk}/')
        self.assertEqual(old_response.status_code, 200)
        self.assertIsNone(old_response.data['gender'])
        self.assertIsNone(old_response.data['task_status'])

        edited = self.client.patch(
            f'/api/interns/{old.pk}/',
            {
                'gender': 'Other',
                'date_of_birth': '2005-03-10',
                'city': 'Chennai',
                'pincode': '600001',
                'guardian_name': 'Guardian',
                'emergency_contact_relation': 'Parent',
                'cgpa': '8.4',
                'internship_type': 'Academic',
                'github_link': 'https://github.com/example',
                'linkedin_link': 'https://linkedin.com/in/example',
                'task_status': 'In Progress',
                'college_noc_received': True,
                'id_proof_received': True,
                'nda_signed': True,
            },
            format='json',
        )
        self.assertEqual(edited.status_code, 200, edited.data)
        viewed = self.client.get(f'/api/interns/{old.pk}/')
        self.assertEqual(viewed.data['task_status'], 'In Progress')
        self.assertTrue(viewed.data['college_noc_received'])

        added = self.client.post(
            '/api/interns/',
            {
                'intern_code': 'INT-NEW-092',
                'intern_name': 'New Intern',
                'phone': '9876543221',
                'college': 'New College',
                'internship_type': 'Project-based',
            },
            format='json',
        )
        self.assertEqual(added.status_code, 201, added.data)
        self.assertEqual(added.data['internship_type'], 'Project-based')

    def test_intern_search_delete_and_database_persistence(self):
        intern = Intern.objects.create(
            intern_code='INT-CRUD-101',
            intern_name='Persistent Intern',
            phone='9876543270',
            college='Persistent College',
            domain='Flutter',
        )

        search = self.client.get(
            '/api/interns/',
            {'search': 'Flutter'},
        )
        self.assertEqual(search.status_code, 200)
        self.assertTrue(
            any(row['intern_code'] == 'INT-CRUD-101' for row in search.data)
        )

        deleted = self.client.delete(f'/api/interns/{intern.pk}/')
        self.assertEqual(deleted.status_code, 204)
        self.assertFalse(Intern.objects.filter(pk=intern.pk).exists())

        persisted = Intern.objects.create(
            intern_code='INT-CRUD-102',
            intern_name='Restart Persisted Intern',
            phone='9876543271',
            college='Restart College',
        )
        restart_client = APIClient()
        staff = get_user_model().objects.get(username='intern-schema-staff')
        restart_client.force_authenticate(staff)
        viewed = restart_client.get(f'/api/interns/{persisted.pk}/')
        self.assertEqual(viewed.status_code, 200)
        self.assertEqual(viewed.data['intern_name'], 'Restart Persisted Intern')

    def test_aadhaar_last_four_are_admin_only(self):
        denied = self.client.post(
            '/api/interns/',
            {
                'intern_name': 'Restricted Intern',
                'phone': '9876543222',
                'college': 'College',
                'aadhaar_last4': '4321',
            },
            format='json',
        )
        self.assertEqual(denied.status_code, 403)

        admin = get_user_model().objects.create_superuser(
            username='intern-schema-admin', password='test-password')
        self.client.force_authenticate(admin)
        response = self.client.post(
            '/api/interns/',
            {
                'intern_name': 'Admin Intern',
                'phone': '9876543223',
                'college': 'College',
                'aadhaar_last4': '4321',
            },
            format='json',
        )
        self.assertEqual(response.status_code, 201, response.data)
        self.assertEqual(response.data['aadhaar_last4'], '4321')

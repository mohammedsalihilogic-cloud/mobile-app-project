import json
import re
from decimal import Decimal, InvalidOperation

from django.contrib.auth import get_user_model
from django.db import transaction
from django.utils.dateparse import parse_date

from rest_framework import serializers
from rest_framework.exceptions import PermissionDenied

from .models import AuditLog, Customer, Employee, Intern, Record
from .permissions import user_role
from .secure_fields import EncryptedAccountInput, EncryptedPanInput


class SkillsField(serializers.Field):
    """Stored as JSON text in the DB, exposed as [{"name":..,"level":..}]."""

    def to_representation(self, value):
        if not value:
            return []
        try:
            data = json.loads(value)
            if isinstance(data, list):
                return data
        except (TypeError, ValueError):
            pass
        # old rows may hold plain text such as "Python, Django"
        return [{'name': s.strip(), 'level': 'Medium'}
                for s in str(value).split(',') if s.strip()]

    def to_internal_value(self, data):
        if data in (None, ''):
            return None
        if isinstance(data, str):
            return data
        if isinstance(data, list):
            clean = [{'name': str(s.get('name', '')).strip(),
                      'level': str(s.get('level', 'Medium'))}
                     for s in data if isinstance(s, dict) and str(s.get('name', '')).strip()]
            return json.dumps(clean)
        raise serializers.ValidationError('Invalid skills format.')


class BlankToNullMixin:
    """The app sends '' for empty inputs; DRF would reject '' for dates/numbers."""
    _non_text = (serializers.DateField, serializers.DateTimeField,
                 serializers.DecimalField, serializers.IntegerField,
                 serializers.BooleanField)

    def to_internal_value(self, data):
        data = dict(data)
        for name, field in self.fields.items():
            if isinstance(field, self._non_text) and data.get(name) == '':
                data[name] = None
        return super().to_internal_value(data)


def validate_contact_fields(attrs):
    """Keep optional contact fields empty-friendly while validating supplied values."""
    phone = (attrs.get('phone') or '').strip()
    email = (attrs.get('email') or '').strip()
    errors = {}
    phone_digits = re.sub(r'\D', '', phone)
    if phone and (not re.fullmatch(r'[+()\d\s.-]{7,20}', phone) or
                  not 10 <= len(phone_digits) <= 15):
        errors['phone'] = 'Enter a valid phone number.'
    if email and not re.fullmatch(r'[^\s@]+@[^\s@]+\.[^\s@]+', email):
        errors['email'] = 'Enter a valid email address.'
    if errors:
        raise serializers.ValidationError(errors)


class EmployeeSerializer(BlankToNullMixin, serializers.ModelSerializer):
    skills = SkillsField(required=False, allow_null=True)
    pan = EncryptedPanInput()
    account_number = EncryptedAccountInput()

    ADMIN_ONLY_FIELDS = {
        'aadhaar_last4', 'pan', 'pan_last4', 'account_holder', 'bank_name',
        'account_number', 'account_last4', 'ifsc', 'uan', 'esi_number',
    }
    ENCRYPTED_STORAGE_FIELDS = {'pan_encrypted', 'bank_account_encrypted'}

    class Meta:
        model = Employee
        fields = '__all__'
        read_only_fields = [
            'created_at', 'pan_last4', 'account_last4',
            'pan_encrypted', 'bank_account_encrypted',
        ]

    def get_fields(self):
        fields = super().get_fields()
        for name in self.ENCRYPTED_STORAGE_FIELDS:
            fields.pop(name, None)
        request = self.context.get('request')
        if not (request and request.user.is_superuser):
            for name in self.ADMIN_ONLY_FIELDS:
                fields.pop(name, None)
        return fields

    def validate(self, attrs):
        request = self.context.get('request')
        submitted = set(getattr(self, 'initial_data', {}))
        if not (request and request.user.is_superuser) and submitted & self.ADMIN_ONLY_FIELDS:
            raise PermissionDenied('Identity and bank fields are restricted to admins.')
        validate_contact_fields(attrs)
        errors = {}
        if self.instance is None and not (attrs.get('phone') or '').strip():
            errors['phone'] = 'Phone number is required.'
        for field in ('alternate_phone', 'emergency_contact_phone'):
            phone = (attrs.get(field) or '').strip()
            digits = re.sub(r'\D', '', phone)
            if phone and not 10 <= len(digits) <= 15:
                errors[field] = 'Enter a valid phone number.'
        for field in ('office_email',):
            email = (attrs.get(field) or '').strip()
            if email and not re.fullmatch(r'[^\s@]+@[^\s@]+\.[^\s@]+', email):
                errors[field] = 'Enter a valid email address.'
        pincode = (attrs.get('pincode') or '').strip()
        if pincode and not re.fullmatch(r'\d{6}', pincode):
            errors['pincode'] = 'Pincode must be 6 digits.'
        aadhaar_last4 = attrs.get('aadhaar_last4')
        if aadhaar_last4 and not re.fullmatch(r'\d{4}', aadhaar_last4):
            errors['aadhaar_last4'] = 'Enter only the last 4 Aadhaar digits.'
        ifsc = (attrs.get('ifsc') or '').strip().upper()
        if ifsc:
            if not re.fullmatch(r'[A-Z]{4}0[A-Z0-9]{6}', ifsc):
                errors['ifsc'] = 'Enter a valid IFSC code.'
            else:
                attrs['ifsc'] = ifsc
        if errors:
            raise serializers.ValidationError(errors)
        return attrs


class CustomerSerializer(BlankToNullMixin, serializers.ModelSerializer):
    pending_amount = serializers.SerializerMethodField()
    company_pan = EncryptedPanInput(
        encrypted_field='company_pan_encrypted',
        last4_field='company_pan_last4',
    )
    ADMIN_ONLY_FIELDS = {'company_pan', 'company_pan_last4'}
    ENCRYPTED_STORAGE_FIELDS = {'company_pan_encrypted'}

    class Meta:
        model = Customer
        fields = '__all__'
        read_only_fields = ['created_at', 'company_pan_last4', 'company_pan_encrypted']

    def get_fields(self):
        fields = super().get_fields()
        for name in self.ENCRYPTED_STORAGE_FIELDS:
            fields.pop(name, None)
        request = self.context.get('request')
        if not (request and request.user.is_superuser):
            for name in self.ADMIN_ONLY_FIELDS:
                fields.pop(name, None)
        return fields

    def get_pending_amount(self, obj):
        return float((obj.purchase_amount or 0) - (obj.received_amount or 0))

    def validate(self, attrs):
        request = self.context.get('request')
        submitted = set(getattr(self, 'initial_data', {}))
        if not (request and request.user.is_superuser) and submitted & self.ADMIN_ONLY_FIELDS:
            raise PermissionDenied('Company PAN is restricted to admins.')
        validate_contact_fields(attrs)
        errors = {}
        if self.instance is None:
            if not (attrs.get('phone') or '').strip():
                errors['phone'] = 'Phone number is required.'
            if not (attrs.get('contact_person') or '').strip():
                errors['contact_person'] = 'Contact person is required.'
        for field in ('alternate_phone', 'whatsapp'):
            phone_value = (attrs.get(field) or '').strip()
            digits = re.sub(r'\D', '', phone_value)
            if phone_value and not 10 <= len(digits) <= 15:
                errors[field] = 'Enter a valid phone number.'
        total = attrs.get('purchase_amount')
        got = attrs.get('received_amount')
        if total is not None and got is not None and got > total:
            raise serializers.ValidationError(
                {'received_amount': 'Received amount cannot exceed total amount.'})
        phone = (attrs.get('phone') or '').strip()
        email = (attrs.get('email') or '').strip().lower()
        gst = (attrs.get('gst_number') or '').strip().upper()
        pincode = (attrs.get('pincode') or '').strip()
        if gst and not re.fullmatch(
            r'\d{2}[A-Z]{5}\d{4}[A-Z][1-9A-Z]Z[0-9A-Z]', gst
        ):
            errors['gst_number'] = 'Enter a valid 15-character GST number.'
        if pincode and not re.fullmatch(r'\d{6}', pincode):
            errors['pincode'] = 'Pincode must be 6 digits.'
        if errors:
            raise serializers.ValidationError(errors)
        return attrs


class InternSerializer(BlankToNullMixin, serializers.ModelSerializer):
    skills = SkillsField(required=False, allow_null=True)
    ADMIN_ONLY_FIELDS = {'aadhaar_last4'}

    class Meta:
        model = Intern
        fields = '__all__'
        read_only_fields = ['created_at']

    def get_fields(self):
        fields = super().get_fields()
        request = self.context.get('request')
        if not (request and request.user.is_superuser):
            for name in self.ADMIN_ONLY_FIELDS:
                fields.pop(name, None)
        return fields

    def validate(self, attrs):
        request = self.context.get('request')
        submitted = set(getattr(self, 'initial_data', {}))
        if not (request and request.user.is_superuser) and submitted & self.ADMIN_ONLY_FIELDS:
            raise PermissionDenied('Intern identity fields are restricted to admins.')
        validate_contact_fields(attrs)
        errors = {}
        if self.instance is None:
            if not (attrs.get('phone') or '').strip():
                errors['phone'] = 'Phone number is required.'
            if not (attrs.get('college') or '').strip():
                errors['college'] = 'College is required.'
        for field in ('whatsapp', 'emergency_contact_phone'):
            phone = (attrs.get(field) or '').strip()
            digits = re.sub(r'\D', '', phone)
            if phone and not 10 <= len(digits) <= 15:
                errors[field] = 'Enter a valid phone number.'
        pincode = (attrs.get('pincode') or '').strip()
        if pincode and not re.fullmatch(r'\d{6}', pincode):
            errors['pincode'] = 'Pincode must be 6 digits.'
        aadhaar_last4 = attrs.get('aadhaar_last4')
        if aadhaar_last4 and not re.fullmatch(r'\d{4}', aadhaar_last4):
            errors['aadhaar_last4'] = 'Enter only the last 4 Aadhaar digits.'
        if errors:
            raise serializers.ValidationError(errors)
        return attrs


class RecordSerializer(serializers.ModelSerializer):
    class Meta:
        model = Record
        fields = ['id', 'entity', 'entity_id', 'category', 'text', 'created_at']
        read_only_fields = ['created_at']

    def validate(self, attrs):
        allowed = {
            'customer': {'payments', 'maintenance', 'followUps', 'documents'},
            'intern': {'attendanceRecords', 'projectRecords', 'feedbackRecords', 'documents'},
        }
        entity = attrs.get('entity') or (self.instance.entity if self.instance else None)
        if entity not in allowed:
            raise serializers.ValidationError({'entity': 'Must be customer or intern.'})
        category = attrs.get('category') or (self.instance.category if self.instance else None)
        if category not in allowed[entity]:
            raise serializers.ValidationError({'category': 'Invalid category.'})
        if entity == 'customer' and category == 'payments':
            payment = self._payment_data(attrs.get('text', ''))
            if payment is not None:
                amount, payment_date, note = payment
                attrs['text'] = json.dumps({
                    'type': 'payment',
                    'amount': str(amount.quantize(Decimal('0.01'))),
                    'date': payment_date.isoformat(),
                    'note': note,
                })
            else:
                raise serializers.ValidationError({
                    'text': 'Payment must include a valid amount and payment date.'})
        if entity == 'intern' and category == 'attendanceRecords' and 'text' in attrs:
            attrs['text'] = self._normalize_attendance_record(attrs.get('text', ''))
        return attrs

    @staticmethod
    def _normalize_attendance_record(raw):
        try:
            data = json.loads(raw)
        except (TypeError, ValueError):
            return raw  # preserve legacy free-text records
        if not isinstance(data, dict) or data.get('record_type') not in {
                'attendance', 'leave'}:
            return raw
        note = str(data.get('note', '')).strip()[:500]
        if data['record_type'] == 'attendance':
            day = parse_date(str(data.get('date', '')))
            attendance_status = str(data.get('status', '')).strip()
            if day is None:
                raise serializers.ValidationError({'text': 'Attendance date is invalid.'})
            if attendance_status not in {'Present', 'Absent', 'Late', 'Half Day'}:
                raise serializers.ValidationError({'text': 'Attendance status is invalid.'})
            return json.dumps({
                'record_type': 'attendance',
                'date': day.isoformat(),
                'status': attendance_status,
                'note': note,
            })

        start = parse_date(str(data.get('start_date', '')))
        end = parse_date(str(data.get('end_date', '')))
        leave_type = str(data.get('leave_type', '')).strip()
        if start is None or end is None or end < start:
            raise serializers.ValidationError({'text': 'Leave dates are invalid.'})
        if leave_type not in {'Casual', 'Sick', 'Personal', 'Unpaid', 'Other'}:
            raise serializers.ValidationError({'text': 'Leave type is invalid.'})
        if not note:
            raise serializers.ValidationError({'text': 'Leave reason is required.'})
        return json.dumps({
            'record_type': 'leave',
            'start_date': start.isoformat(),
            'end_date': end.isoformat(),
            'leave_type': leave_type,
            'status': 'Pending',
            'note': note,
        })

    @staticmethod
    def _payment_data(raw):
        try:
            data = json.loads(raw)
            if not isinstance(data, dict) or data.get('type') != 'payment':
                return None
            amount = Decimal(str(data.get('amount', '')))
            payment_date = parse_date(str(data.get('date', '')))
            note = str(data.get('note', '')).strip()[:500]
        except (TypeError, ValueError, InvalidOperation):
            return None
        if (not amount.is_finite() or amount <= 0 or
                amount > Decimal('9999999999.99') or payment_date is None):
            return None
        if amount.as_tuple().exponent < -2:
            return None
        return amount, payment_date, note

    @classmethod
    def payment_amount(cls, raw):
        payment = cls._payment_data(raw)
        return payment[0] if payment else None

    def create(self, validated_data):
        if not (validated_data.get('entity') == 'customer' and
                validated_data.get('category') == 'payments'):
            return super().create(validated_data)
        amount = self.payment_amount(validated_data['text'])
        with transaction.atomic():
            customer = Customer.objects.select_for_update().filter(
                pk=validated_data['entity_id']).first()
            if customer is None:
                raise serializers.ValidationError({
                    'entity_id': 'Customer was not found.'})
            balance = (customer.purchase_amount or Decimal('0')) - (
                customer.received_amount or Decimal('0'))
            if amount > balance:
                raise serializers.ValidationError({
                    'amount': 'Payment amount cannot exceed the remaining balance.'})
            customer.received_amount = (customer.received_amount or Decimal('0')) + amount
            customer.save(update_fields=['received_amount'])
            return super().create(validated_data)


class UserRoleField(serializers.Field):
    def to_representation(self, user):
        return user_role(user)

    def to_internal_value(self, value):
        if value not in {'Admin', 'Staff'}:
            raise serializers.ValidationError('Role must be Admin or Staff.')
        return {'role': value}


class AdminUserSerializer(serializers.ModelSerializer):
    role = UserRoleField(source='*', required=False)
    password = serializers.CharField(write_only=True, required=False, min_length=8)

    class Meta:
        model = get_user_model()
        fields = [
            'id', 'username', 'email', 'first_name', 'last_name',
            'is_active', 'role', 'password',
        ]
        read_only_fields = ['id']

    def validate(self, attrs):
        request = self.context.get('request')
        if self.instance and request and self.instance.pk == request.user.pk:
            if attrs.get('role', 'Admin') != 'Admin' or attrs.get('is_active') is False:
                raise serializers.ValidationError(
                    'You cannot deactivate or demote your own admin account.')
        if not self.instance and not attrs.get('password'):
            raise serializers.ValidationError({'password': 'A password is required.'})
        return attrs

    def create(self, validated_data):
        role = validated_data.pop('role')
        password = validated_data.pop('password')
        user = get_user_model()(**validated_data)
        user.is_staff = True
        user.is_superuser = role == 'Admin'
        user.set_password(password)
        user.save()
        return user

    def update(self, instance, validated_data):
        role = validated_data.pop('role', None)
        password = validated_data.pop('password', None)
        for name, value in validated_data.items():
            setattr(instance, name, value)
        if role is not None:
            instance.is_staff = True
            instance.is_superuser = role == 'Admin'
        if password:
            instance.set_password(password)
        instance.save()
        return instance


class AuditLogSerializer(serializers.ModelSerializer):
    actor_username = serializers.CharField(source='actor.username', read_only=True, default='')

    class Meta:
        model = AuditLog
        fields = [
            'id', 'actor_username', 'role', 'action', 'path', 'status_code',
            'entity_type', 'entity_id', 'source_ip', 'user_agent', 'created_at',
        ]

from django.conf import settings
from django.db import models
from django.utils import timezone

# NOTE: the three main tables (employees, customers, interns) already exist in
# MySQL, so the models are unmanaged.  Run `python manage.py setup_db` once: it
# creates anything missing and ADDS any missing columns (it never drops data).


class Employee(models.Model):
    id = models.AutoField(primary_key=True)
    employee_code = models.CharField(max_length=30, unique=True, null=True, blank=True)
    employee_name = models.CharField(max_length=150)
    joining_date = models.DateField(null=True, blank=True)
    college = models.CharField(max_length=150, null=True, blank=True)
    phone = models.CharField(max_length=20, null=True, blank=True)
    email = models.CharField(max_length=150, null=True, blank=True)
    passed_out_year = models.PositiveSmallIntegerField(null=True, blank=True)
    highest_qualification = models.CharField(max_length=100, null=True, blank=True)
    job_role = models.CharField(max_length=100, null=True, blank=True)
    address = models.TextField(null=True, blank=True)
    experience = models.CharField(max_length=50, null=True, blank=True)
    date_of_birth = models.DateField(null=True, blank=True)
    gender = models.CharField(max_length=20, null=True, blank=True)
    marital_status = models.CharField(max_length=30, null=True, blank=True)
    blood_group = models.CharField(max_length=4, null=True, blank=True)
    skills = models.TextField(null=True, blank=True)          # JSON: [{"name","level"}]
    skill_level = models.CharField(max_length=30, null=True, blank=True)
    resume_name = models.CharField(max_length=255, null=True, blank=True)   # added
    photo = models.TextField(null=True, blank=True)                         # added (base64)
    department = models.CharField(max_length=100, null=True, blank=True)
    employment_status = models.CharField(max_length=30, null=True, blank=True)
    employment_type = models.CharField(max_length=30, null=True, blank=True)
    reporting_manager = models.CharField(max_length=150, null=True, blank=True)
    emergency_contact_name = models.CharField(max_length=150, null=True, blank=True)
    emergency_contact_relation = models.CharField(max_length=50, null=True, blank=True)
    emergency_contact_phone = models.CharField(max_length=20, null=True, blank=True)
    alternate_phone = models.CharField(max_length=20, null=True, blank=True)
    office_email = models.CharField(max_length=150, null=True, blank=True)
    permanent_address = models.TextField(null=True, blank=True)
    city = models.CharField(max_length=100, null=True, blank=True)
    state = models.CharField(max_length=100, null=True, blank=True)
    pincode = models.CharField(max_length=10, null=True, blank=True)
    guardian_name = models.CharField(max_length=150, null=True, blank=True)
    cgpa_or_percentage = models.CharField(max_length=20, null=True, blank=True)
    previous_company = models.CharField(max_length=150, null=True, blank=True)
    previous_role = models.CharField(max_length=120, null=True, blank=True)
    work_location = models.CharField(max_length=120, null=True, blank=True)
    probation_end_date = models.DateField(null=True, blank=True)
    offer_letter_given = models.BooleanField(null=True, blank=True)
    nda_signed = models.BooleanField(null=True, blank=True)
    assets_issued = models.TextField(null=True, blank=True)
    certificates_issued = models.TextField(null=True, blank=True)
    laptop_issued = models.BooleanField(null=True, blank=True)
    id_card_issued = models.BooleanField(null=True, blank=True)
    access_card_issued = models.BooleanField(null=True, blank=True)
    consent = models.BooleanField(null=True, blank=True)
    # Restricted fields. PAN and account number contain authenticated ciphertext.
    aadhaar_last4 = models.CharField(max_length=4, null=True, blank=True)
    pan_encrypted = models.CharField(max_length=512, null=True, blank=True)
    pan_last4 = models.CharField(max_length=4, null=True, blank=True)
    account_holder = models.CharField(max_length=150, null=True, blank=True)
    bank_name = models.CharField(max_length=150, null=True, blank=True)
    bank_account_encrypted = models.CharField(max_length=512, null=True, blank=True)
    account_last4 = models.CharField(max_length=4, null=True, blank=True)
    ifsc = models.CharField(max_length=11, null=True, blank=True)
    uan = models.CharField(max_length=32, null=True, blank=True)
    esi_number = models.CharField(max_length=32, null=True, blank=True)
    created_at = models.DateTimeField(null=True, blank=True, default=timezone.now)

    class Meta:
        managed = False
        db_table = 'employees'

    def __str__(self):
        return self.employee_name


class Customer(models.Model):
    id = models.AutoField(primary_key=True)
    client_code = models.CharField(max_length=30, null=True, blank=True)
    company_name = models.CharField(max_length=150)
    website = models.CharField(max_length=255, null=True, blank=True)
    company_pan_encrypted = models.CharField(max_length=512, null=True, blank=True)
    company_pan_last4 = models.CharField(max_length=4, null=True, blank=True)
    contact_person = models.CharField(max_length=150, null=True, blank=True)
    contact_designation = models.CharField(max_length=100, null=True, blank=True)
    phone = models.CharField(max_length=20, null=True, blank=True)
    alternate_phone = models.CharField(max_length=20, null=True, blank=True)
    whatsapp = models.CharField(max_length=20, null=True, blank=True)
    email = models.CharField(max_length=150, null=True, blank=True)
    address = models.TextField(null=True, blank=True)
    city = models.CharField(max_length=100, null=True, blank=True)
    gst_number = models.CharField(max_length=30, null=True, blank=True)
    business_type = models.CharField(max_length=100, null=True, blank=True)
    status = models.CharField(max_length=30, null=True, blank=True)
    product = models.CharField(max_length=150, null=True, blank=True)
    purchase_amount = models.DecimalField(max_digits=12, decimal_places=2, null=True, blank=True)
    received_amount = models.DecimalField(max_digits=12, decimal_places=2, null=True, blank=True)
    licence_expiry = models.DateField(null=True, blank=True)
    covered_users = models.PositiveIntegerField(null=True, blank=True)
    amc_expiry = models.DateField(null=True, blank=True)
    referral_source = models.CharField(max_length=150, null=True, blank=True)   # referral person
    lead_source = models.CharField(max_length=150, null=True, blank=True)
    demo_date = models.DateField(null=True, blank=True)
    # --- columns added by setup_db ---
    purchase_date = models.DateField(null=True, blank=True)
    licence_type = models.CharField(max_length=30, null=True, blank=True)
    licence_number = models.CharField(max_length=150, null=True, blank=True)
    licence_start = models.DateField(null=True, blank=True)
    amc_status = models.CharField(max_length=30, null=True, blank=True)
    amc_start = models.DateField(null=True, blank=True)
    demo_given_by = models.CharField(max_length=150, null=True, blank=True)
    payment_due_date = models.DateField(null=True, blank=True)
    next_follow_up_date = models.DateField(null=True, blank=True)
    account_manager = models.CharField(max_length=150, null=True, blank=True)
    priority = models.CharField(max_length=30, null=True, blank=True)
    amc_amount = models.DecimalField(max_digits=12, decimal_places=2, null=True, blank=True)
    state = models.CharField(max_length=100, null=True, blank=True)
    pincode = models.CharField(max_length=10, null=True, blank=True)
    payment_mode = models.CharField(max_length=40, null=True, blank=True)
    payment_terms = models.CharField(max_length=150, null=True, blank=True)
    follow_up_status = models.CharField(max_length=30, null=True, blank=True)
    notes = models.TextField(null=True, blank=True)
    whatsapp_consent = models.BooleanField(null=True, blank=True)
    created_at = models.DateTimeField(null=True, blank=True, default=timezone.now)

    class Meta:
        managed = False
        db_table = 'customers'

    def __str__(self):
        return self.company_name


class Intern(models.Model):
    id = models.AutoField(primary_key=True)
    intern_code = models.CharField(max_length=30, null=True, blank=True)
    intern_name = models.CharField(max_length=150)
    gender = models.CharField(max_length=20, null=True, blank=True)
    date_of_birth = models.DateField(null=True, blank=True)
    phone = models.CharField(max_length=20, null=True, blank=True)
    whatsapp = models.CharField(max_length=20, null=True, blank=True)
    email = models.CharField(max_length=150, null=True, blank=True)
    college = models.CharField(max_length=150, null=True, blank=True)
    department = models.CharField(max_length=100, null=True, blank=True)
    passed_out_year = models.PositiveSmallIntegerField(null=True, blank=True)
    qualification = models.CharField(max_length=100, null=True, blank=True)
    address = models.TextField(null=True, blank=True)
    city = models.CharField(max_length=100, null=True, blank=True)
    state = models.CharField(max_length=100, null=True, blank=True)
    pincode = models.CharField(max_length=10, null=True, blank=True)
    domain = models.CharField(max_length=100, null=True, blank=True)
    joining_date = models.DateField(null=True, blank=True)
    duration = models.CharField(max_length=50, null=True, blank=True)
    end_date = models.DateField(null=True, blank=True)
    mentor = models.CharField(max_length=150, null=True, blank=True)
    project_name = models.CharField(max_length=150, null=True, blank=True)
    skills = models.TextField(null=True, blank=True)          # JSON: [{"name","level"}]
    skill_level = models.CharField(max_length=30, null=True, blank=True)
    attendance_percentage = models.DecimalField(max_digits=5, decimal_places=2, null=True, blank=True)
    performance_rating = models.CharField(max_length=50, null=True, blank=True)
    feedback = models.TextField(null=True, blank=True)
    status = models.CharField(max_length=30, null=True, blank=True)
    certificate_status = models.CharField(max_length=50, null=True, blank=True)
    full_time_opportunity = models.BooleanField(null=True, blank=True)
    opportunity = models.CharField(max_length=50, null=True, blank=True)    # added
    photo = models.TextField(null=True, blank=True)                         # added (base64)
    emergency_contact_name = models.CharField(max_length=150, null=True, blank=True)
    emergency_contact_phone = models.CharField(max_length=20, null=True, blank=True)
    register_number = models.CharField(max_length=100, null=True, blank=True)
    work_mode = models.CharField(max_length=30, null=True, blank=True)
    stipend = models.DecimalField(max_digits=12, decimal_places=2, null=True, blank=True)
    profile_link = models.CharField(max_length=500, null=True, blank=True)
    certificate_issue_date = models.DateField(null=True, blank=True)
    guardian_name = models.CharField(max_length=150, null=True, blank=True)
    emergency_contact_relation = models.CharField(max_length=50, null=True, blank=True)
    cgpa = models.CharField(max_length=20, null=True, blank=True)
    internship_type = models.CharField(max_length=40, null=True, blank=True)
    resume_name = models.CharField(max_length=255, null=True, blank=True)
    github_link = models.CharField(max_length=500, null=True, blank=True)
    linkedin_link = models.CharField(max_length=500, null=True, blank=True)
    task_status = models.CharField(max_length=50, null=True, blank=True)
    college_noc_received = models.BooleanField(null=True, blank=True)
    id_proof_received = models.BooleanField(null=True, blank=True)
    nda_signed = models.BooleanField(null=True, blank=True)
    aadhaar_last4 = models.CharField(max_length=4, null=True, blank=True)
    created_at = models.DateTimeField(null=True, blank=True, default=timezone.now)

    class Meta:
        managed = False
        db_table = 'interns'

    def __str__(self):
        return self.intern_name


class Record(models.Model):
    """Free-text history rows shown on the detail pages.

    entity   : 'customer' | 'intern'
    category : customer -> payments, maintenance, followUps, documents
               intern   -> attendanceRecords, projectRecords, feedbackRecords, documents
    """
    id = models.AutoField(primary_key=True)
    entity = models.CharField(max_length=20)
    entity_id = models.IntegerField()
    category = models.CharField(max_length=40)
    text = models.TextField()
    created_at = models.DateTimeField(null=True, blank=True, default=timezone.now)

    class Meta:
        managed = False
        db_table = 'records'
        ordering = ['id']
        indexes = [models.Index(fields=['entity', 'entity_id'], name='records_entity_idx')]


class AIFeatureFlag(models.Model):
    feature = models.CharField(max_length=80, unique=True)
    enabled = models.BooleanField(default=True)
    updated_at = models.DateTimeField(auto_now=True)
    updated_by = models.ForeignKey(
        settings.AUTH_USER_MODEL, null=True, blank=True,
        on_delete=models.SET_NULL, related_name='+')

    class Meta:
        ordering = ['feature']


class AIUsageLog(models.Model):
    user = models.ForeignKey(
        settings.AUTH_USER_MODEL, null=True, blank=True,
        on_delete=models.SET_NULL, related_name='+')
    feature = models.CharField(max_length=80)
    model = models.CharField(max_length=100, blank=True)
    succeeded = models.BooleanField(default=False)
    duration_ms = models.PositiveIntegerField(default=0)
    input_tokens = models.PositiveIntegerField(null=True, blank=True)
    output_tokens = models.PositiveIntegerField(null=True, blank=True)
    error_code = models.CharField(max_length=80, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['-created_at']
        indexes = [models.Index(
            fields=['feature', 'created_at'], name='api_aiusage_feature_created')]


def default_ai_quota_warnings():
    return [80, 90, 100]


class AIQuotaSettings(models.Model):
    """Admin-configured monthly token budget and alert preferences."""

    monthly_token_limit = models.PositiveBigIntegerField(default=0)
    warning_percentages = models.JSONField(default=default_ai_quota_warnings)
    in_app_enabled = models.BooleanField(default=True)
    email_enabled = models.BooleanField(default=True)
    whatsapp_enabled = models.BooleanField(default=True)
    sms_enabled = models.BooleanField(default=True)
    whatsapp_phone = models.CharField(max_length=32, blank=True)
    sms_phone = models.CharField(max_length=32, blank=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        verbose_name = 'AI quota settings'
        verbose_name_plural = 'AI quota settings'


class AINotification(models.Model):
    CHANNELS = [
        ('in_app', 'In app'), ('email', 'Email'),
        ('whatsapp', 'WhatsApp'), ('sms', 'SMS'),
    ]
    STATUSES = [
        ('pending_approval', 'Pending approval'), ('sending', 'Sending'),
        ('queued', 'Queued'),
        ('sent', 'Sent'), ('failed', 'Failed'), ('read', 'Read'),
    ]

    user = models.ForeignKey(
        settings.AUTH_USER_MODEL, null=True, blank=True,
        on_delete=models.CASCADE, related_name='ai_notifications')
    entity_type = models.CharField(max_length=20, blank=True)
    entity_id = models.PositiveIntegerField(null=True, blank=True)
    title = models.CharField(max_length=180)
    body = models.TextField()
    channel = models.CharField(max_length=12, choices=CHANNELS, default='in_app')
    status = models.CharField(max_length=20, choices=STATUSES, default='queued')
    dedupe_key = models.CharField(max_length=180, null=True, blank=True, unique=True)
    created_at = models.DateTimeField(auto_now_add=True)
    sent_at = models.DateTimeField(null=True, blank=True)
    read_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ['-created_at']


class AINotificationRead(models.Model):
    notification = models.ForeignKey(
        AINotification, on_delete=models.CASCADE, related_name='read_receipts')
    user = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name='+')
    read_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(
                fields=['notification', 'user'], name='ai_note_user_read_uniq')
        ]


class AIDeliveryLog(models.Model):
    notification = models.ForeignKey(
        AINotification, on_delete=models.CASCADE, related_name='deliveries')
    channel = models.CharField(max_length=12, choices=AINotification.CHANNELS)
    status = models.CharField(max_length=20)
    detail = models.CharField(max_length=300, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['-created_at']


class AIScheduledJob(models.Model):
    STATUSES = [('pending', 'Pending'), ('running', 'Running'),
                ('completed', 'Completed'), ('failed', 'Failed')]

    job_type = models.CharField(max_length=80)
    scheduled_for = models.DateTimeField()
    payload = models.JSONField(default=dict, blank=True)
    status = models.CharField(max_length=12, choices=STATUSES, default='pending')
    dedupe_key = models.CharField(max_length=180, unique=True)
    attempts = models.PositiveSmallIntegerField(default=0)
    last_error = models.CharField(max_length=300, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ['scheduled_for']


class AIOutputDraft(models.Model):
    ACTIONS = [
        ('daily_report', 'Daily report'),
        ('weekly_report', 'Weekly report'),
        ('monthly_report', 'Monthly report'),
        ('customer_follow_up', 'Customer follow-up'),
        ('intern_summary', 'Intern summary'),
        ('business_email', 'Business email'),
        ('meeting_notes', 'Meeting notes'),
        ('enquiry_classification', 'Enquiry classification'),
        ('task_assignment', 'Task assignment'),
        ('skill_gap', 'Skill gap'),
        ('business_recommendations', 'Business recommendations'),
    ]

    created_by = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name='ai_output_drafts')
    action = models.CharField(max_length=32, choices=ACTIONS)
    content = models.TextField()
    source_context = models.JSONField(default=dict, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['-created_at']


class AIContactConsent(models.Model):
    customer_id = models.PositiveIntegerField(unique=True)
    opted_in = models.BooleanField(default=False)
    consent_source = models.CharField(max_length=100)
    recorded_by = models.ForeignKey(
        settings.AUTH_USER_MODEL, null=True, blank=True,
        on_delete=models.SET_NULL, related_name='+')
    recorded_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ['-recorded_at']


class AuditLog(models.Model):
    actor = models.ForeignKey(
        settings.AUTH_USER_MODEL, null=True, blank=True,
        on_delete=models.SET_NULL, related_name='ilogic_audit_actions')
    role = models.CharField(max_length=12)
    action = models.CharField(max_length=10)
    path = models.CharField(max_length=255)
    status_code = models.PositiveSmallIntegerField()
    entity_type = models.CharField(max_length=40, blank=True)
    entity_id = models.CharField(max_length=64, blank=True)
    source_ip = models.GenericIPAddressField(null=True, blank=True)
    user_agent = models.CharField(max_length=300, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['-created_at']
        indexes = [
            models.Index(fields=['actor', 'created_at'], name='api_audit_actor_time'),
            models.Index(fields=['entity_type', 'entity_id'], name='api_audit_entity_idx'),
        ]

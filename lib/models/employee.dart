part of '../main.dart';

// EMPLOYEE MODEL
// ==================================================

class EmployeeSkill {
  String name;
  String level;
  EmployeeSkill(this.name, this.level);
}

class Employee {
  String name, id, role, phone, email, college, joiningDate;
  String passedOut, qualification, address, experience, dob, gender, resume;
  String department, employmentStatus, employmentType, reportingManager;
  String workLocation, probationEndDate;
  String emergencyContactName, emergencyContactRelation, emergencyContactPhone;
  String assetsIssued, maritalStatus, bloodGroup, alternatePhone, officeEmail;
  String permanentAddress, city, state, pincode, guardianName;
  String cgpaOrPercentage, previousCompany, previousRole, certificatesIssued;
  String aadhaarLast4, panLast4, accountHolder, bankName, accountLast4;
  String ifsc, uan, esiNumber;
  bool? offerLetterGiven, ndaSigned;
  bool? laptopIssued, idCardIssued, accessCardIssued, consent;
  List<EmployeeSkill> skills;
  Uint8List? photo;
  int? dbId;

  Employee({
    required this.name,
    required this.id,
    required this.role,
    required this.phone,
    required this.email,
    required this.college,
    required this.joiningDate,
    required this.passedOut,
    required this.qualification,
    required this.address,
    required this.experience,
    required this.dob,
    required this.gender,
    required this.resume,
    this.department = '',
    this.employmentStatus = '',
    this.employmentType = '',
    this.reportingManager = '',
    this.workLocation = '',
    this.probationEndDate = '',
    this.emergencyContactName = '',
    this.emergencyContactRelation = '',
    this.emergencyContactPhone = '',
    this.offerLetterGiven = false,
    this.ndaSigned = false,
    this.assetsIssued = '',
    this.maritalStatus = '',
    this.bloodGroup = '',
    this.alternatePhone = '',
    this.officeEmail = '',
    this.permanentAddress = '',
    this.city = '',
    this.state = '',
    this.pincode = '',
    this.guardianName = '',
    this.cgpaOrPercentage = '',
    this.previousCompany = '',
    this.previousRole = '',
    this.certificatesIssued = '',
    this.aadhaarLast4 = '',
    this.panLast4 = '',
    this.accountHolder = '',
    this.bankName = '',
    this.accountLast4 = '',
    this.ifsc = '',
    this.uan = '',
    this.esiNumber = '',
    this.laptopIssued,
    this.idCardIssued,
    this.accessCardIssued,
    this.consent,
    required this.skills,
    this.photo,
  });

  factory Employee.fromJson(Map<String, dynamic> j) => Employee(
    name: _s(j['employee_name']),
    id: _s(j['employee_code']),
    role: _s(j['job_role']),
    phone: _s(j['phone']),
    email: _s(j['email']),
    college: _s(j['college']),
    joiningDate: _s(j['joining_date']),
    passedOut: _s(j['passed_out_year']),
    qualification: _s(j['highest_qualification']),
    address: _s(j['address']),
    experience: _s(j['experience']),
    dob: _s(j['date_of_birth']),
    gender: _s(j['gender']),
    resume: _s(j['resume_name']),
    department: _s(j['department']),
    employmentStatus: _s(j['employment_status']),
    employmentType: _s(j['employment_type']),
    reportingManager: _s(j['reporting_manager']),
    workLocation: _s(j['work_location']),
    probationEndDate: _s(j['probation_end_date']),
    emergencyContactName: _s(j['emergency_contact_name']),
    emergencyContactRelation: _s(j['emergency_contact_relation']),
    emergencyContactPhone: _s(j['emergency_contact_phone']),
    offerLetterGiven: _nullableBool(j['offer_letter_given']),
    ndaSigned: _nullableBool(j['nda_signed']),
    assetsIssued: _s(j['assets_issued']),
    maritalStatus: _s(j['marital_status']),
    bloodGroup: _s(j['blood_group']),
    alternatePhone: _s(j['alternate_phone']),
    officeEmail: _s(j['office_email']),
    permanentAddress: _s(j['permanent_address']),
    city: _s(j['city']),
    state: _s(j['state']),
    pincode: _s(j['pincode']),
    guardianName: _s(j['guardian_name']),
    cgpaOrPercentage: _s(j['cgpa_or_percentage']),
    previousCompany: _s(j['previous_company']),
    previousRole: _s(j['previous_role']),
    certificatesIssued: _s(j['certificates_issued']),
    laptopIssued: _nullableBool(j['laptop_issued']),
    idCardIssued: _nullableBool(j['id_card_issued']),
    accessCardIssued: _nullableBool(j['access_card_issued']),
    consent: _nullableBool(j['consent']),
    aadhaarLast4: _s(j['aadhaar_last4']),
    panLast4: _s(j['pan_last4']),
    accountHolder: _s(j['account_holder']),
    bankName: _s(j['bank_name']),
    accountLast4: _s(j['account_last4']),
    ifsc: _s(j['ifsc']),
    uan: _s(j['uan']),
    esiNumber: _s(j['esi_number']),
    skills: _skillsFrom(j['skills']),
    photo: _photoFrom(j['photo']),
  )..dbId = j['id'] as int?;

  Map<String, dynamic> toJson() => {
    'employee_name': name,
    'employee_code': id,
    'job_role': role,
    'phone': phone,
    'email': email,
    'college': college,
    'joining_date': _n(joiningDate),
    'passed_out_year': _int(passedOut),
    'highest_qualification': qualification,
    'address': address,
    'experience': experience,
    'date_of_birth': _n(dob),
    'gender': gender,
    'resume_name': resume,
    'department': _n(department),
    'employment_status': _n(employmentStatus),
    'employment_type': _n(employmentType),
    'reporting_manager': _n(reportingManager),
    'work_location': _n(workLocation),
    'probation_end_date': _n(probationEndDate),
    'emergency_contact_name': _n(emergencyContactName),
    'emergency_contact_relation': _n(emergencyContactRelation),
    'emergency_contact_phone': _n(emergencyContactPhone),
    'offer_letter_given': offerLetterGiven,
    'nda_signed': ndaSigned,
    'assets_issued': _n(assetsIssued),
    'marital_status': _n(maritalStatus),
    'blood_group': _n(bloodGroup),
    'alternate_phone': _n(alternatePhone),
    'office_email': _n(officeEmail),
    'permanent_address': _n(permanentAddress),
    'city': _n(city),
    'state': _n(state),
    'pincode': _n(pincode),
    'guardian_name': _n(guardianName),
    'cgpa_or_percentage': _n(cgpaOrPercentage),
    'previous_company': _n(previousCompany),
    'previous_role': _n(previousRole),
    'certificates_issued': _n(certificatesIssued),
    'laptop_issued': laptopIssued,
    'id_card_issued': idCardIssued,
    'access_card_issued': accessCardIssued,
    'consent': consent,
    'skills': _skillsTo(skills),
    'photo': _photoTo(photo),
  };
}

bool? _nullableBool(dynamic value) {
  if (value == null) return null;
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final normalized = value.trim().toLowerCase();
    if (normalized == '1' || normalized == 'true') return true;
    if (normalized == '0' || normalized == 'false') return false;
  }
  return null;
}

// ==================================================

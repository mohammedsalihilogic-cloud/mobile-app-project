part of '../main.dart';

// INTERN MODEL
// ==================================================

class Intern {
  String id, name, phone, whatsapp, email, college, department;
  String passedOut, qualification, address, domain, joiningDate;
  String duration, endDate, mentor, project, attendance;
  String performance, feedback, status, certificate, opportunity;
  String emergencyContactName, emergencyContactPhone, registerNumber;
  String workMode, stipend, profileLink, certificateIssueDate;
  String gender, dateOfBirth, city, state, pincode, guardianName;
  String emergencyContactRelation, cgpa, internshipType, resumeName;
  String githubLink, linkedinLink, taskStatus, aadhaarLast4;
  bool? collegeNocReceived, idProofReceived, ndaSigned;
  List<EmployeeSkill> skills;
  Uint8List? photo;

  int? dbId;
  List<RecordItem> attendanceRecords = [];
  List<RecordItem> projectRecords = [];
  List<RecordItem> feedbackRecords = [];
  List<RecordItem> documents = [];

  Intern({
    required this.id,
    required this.name,
    required this.phone,
    required this.whatsapp,
    required this.email,
    required this.college,
    required this.department,
    required this.passedOut,
    required this.qualification,
    required this.address,
    required this.domain,
    required this.joiningDate,
    required this.duration,
    required this.endDate,
    required this.mentor,
    required this.project,
    required this.attendance,
    required this.performance,
    required this.feedback,
    required this.status,
    required this.certificate,
    required this.opportunity,
    required this.skills,
    this.emergencyContactName = '',
    this.emergencyContactPhone = '',
    this.registerNumber = '',
    this.workMode = '',
    this.stipend = '',
    this.profileLink = '',
    this.certificateIssueDate = '',
    this.gender = '',
    this.dateOfBirth = '',
    this.city = '',
    this.state = '',
    this.pincode = '',
    this.guardianName = '',
    this.emergencyContactRelation = '',
    this.cgpa = '',
    this.internshipType = '',
    this.resumeName = '',
    this.githubLink = '',
    this.linkedinLink = '',
    this.taskStatus = '',
    this.aadhaarLast4 = '',
    this.collegeNocReceived,
    this.idProofReceived,
    this.ndaSigned,
    this.photo,
  });

  factory Intern.fromJson(Map<String, dynamic> j) => Intern(
    id: _s(j['intern_code']),
    name: _s(j['intern_name']),
    phone: _s(j['phone']),
    whatsapp: _s(j['whatsapp']),
    email: _s(j['email']),
    college: _s(j['college']),
    department: _s(j['department']),
    passedOut: _s(j['passed_out_year']),
    qualification: _s(j['qualification']),
    address: _s(j['address']),
    domain: _s(j['domain']),
    joiningDate: _s(j['joining_date']),
    duration: _s(j['duration']),
    endDate: _s(j['end_date']),
    mentor: _s(j['mentor']),
    project: _s(j['project_name']),
    attendance: _s(j['attendance_percentage']),
    performance: _s(j['performance_rating']),
    feedback: _s(j['feedback']),
    status: _s(j['status']).isEmpty ? 'Active' : _s(j['status']),
    certificate: _s(j['certificate_status']).isEmpty
        ? 'Not Issued'
        : _s(j['certificate_status']),
    opportunity: _s(j['opportunity']).isEmpty
        ? 'Not Evaluated'
        : _s(j['opportunity']),
    skills: _skillsFrom(j['skills']),
    photo: _photoFrom(j['photo']),
    emergencyContactName: _s(j['emergency_contact_name']),
    emergencyContactPhone: _s(j['emergency_contact_phone']),
    registerNumber: _s(j['register_number']),
    workMode: _s(j['work_mode']),
    stipend: _s(j['stipend']),
    profileLink: _s(j['profile_link']),
    certificateIssueDate: _s(j['certificate_issue_date']),
    gender: _s(j['gender']),
    dateOfBirth: _s(j['date_of_birth']),
    city: _s(j['city']),
    state: _s(j['state']),
    pincode: _s(j['pincode']),
    guardianName: _s(j['guardian_name']),
    emergencyContactRelation: _s(j['emergency_contact_relation']),
    cgpa: _s(j['cgpa']),
    internshipType: _s(j['internship_type']),
    resumeName: _s(j['resume_name']),
    githubLink: _s(j['github_link']),
    linkedinLink: _s(j['linkedin_link']),
    taskStatus: _s(j['task_status']),
    aadhaarLast4: _s(j['aadhaar_last4']),
    collegeNocReceived: _nullableBool(j['college_noc_received']),
    idProofReceived: _nullableBool(j['id_proof_received']),
    ndaSigned: _nullableBool(j['nda_signed']),
  )..dbId = j['id'] as int?;

  Map<String, dynamic> toJson() => {
    'intern_code': id,
    'intern_name': name,
    'phone': phone,
    'whatsapp': whatsapp,
    'email': email,
    'college': college,
    'department': department,
    'passed_out_year': _int(passedOut),
    'qualification': qualification,
    'address': address,
    'domain': domain,
    'joining_date': _n(joiningDate),
    'duration': duration,
    'end_date': _n(endDate),
    'mentor': mentor,
    'project_name': project,
    'attendance_percentage': _n(attendance),
    'performance_rating': performance,
    'feedback': feedback,
    'status': status,
    'certificate_status': certificate,
    'opportunity': opportunity,
    'skills': _skillsTo(skills),
    'photo': _photoTo(photo),
    'emergency_contact_name': _n(emergencyContactName),
    'emergency_contact_phone': _n(emergencyContactPhone),
    'register_number': _n(registerNumber),
    'work_mode': _n(workMode),
    'stipend': _n(stipend),
    'profile_link': _n(profileLink),
    'certificate_issue_date': _n(certificateIssueDate),
    'gender': _n(gender),
    'date_of_birth': _n(dateOfBirth),
    'city': _n(city),
    'state': _n(state),
    'pincode': _n(pincode),
    'guardian_name': _n(guardianName),
    'emergency_contact_relation': _n(emergencyContactRelation),
    'cgpa': _n(cgpa),
    'internship_type': _n(internshipType),
    'resume_name': _n(resumeName),
    'github_link': _n(githubLink),
    'linkedin_link': _n(linkedinLink),
    'task_status': _n(taskStatus),
    'college_noc_received': collegeNocReceived,
    'id_proof_received': idProofReceived,
    'nda_signed': ndaSigned,
  };
}

// ==================================================

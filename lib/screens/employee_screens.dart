part of '../main.dart';

// EMPLOYEE PAGE
// ==================================================

class EmployeePage extends StatefulWidget {
  final List<Employee> employees;
  final VoidCallback onChanged;

  const EmployeePage({
    super.key,
    required this.employees,
    required this.onChanged,
  });

  @override
  State<EmployeePage> createState() => _EmployeePageState();
}

class _EmployeePageState extends State<EmployeePage> {
  final _searchController = TextEditingController();
  String _query = '';
  Set<String> _roles = {};
  bool _sortAscending = true;
  String? _refreshError;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void setSearchQuery(String query) {
    setState(() {
      _query = query;
      _searchController.value = TextEditingValue(
        text: query,
        selection: TextSelection.collapsed(offset: query.length),
      );
    });
  }

  Future<void> openForm([Employee? old]) => _openForm(old);

  Future<void> openVoiceForm({
    Map<String, String> voiceFields = const {},
    String voiceLanguage = 'en',
  }) => _openForm(
    null,
    voiceFields: voiceFields,
    voiceInitiated: true,
    voiceLanguage: voiceLanguage,
  );

  Future<void> _openForm(
    Employee? old, {
    Map<String, String> voiceFields = const {},
    bool voiceInitiated = false,
    String voiceLanguage = 'en',
  }) async {
    final result = await Navigator.push<Employee>(
      context,
      sharedAxisRoute(
        EmployeeFormPage(
          employee: old,
          initialValues: voiceFields,
          voiceInitiated: voiceInitiated,
          voiceLanguage: voiceLanguage,
        ),
      ),
    );

    if (!mounted || result == null) return;

    setState(() {
      if (old == null) {
        widget.employees.add(result);
      } else {
        final i = widget.employees.indexOf(old);
        if (i >= 0) widget.employees[i] = result;
      }
    });
    widget.onChanged();
    showSuccessMsg(
      context,
      old == null ? 'Employee added.' : 'Employee updated.',
    );
  }

  void showDetails(Employee e) {
    Navigator.push(
      context,
      sharedAxisRoute(
        EmployeeDetailsPage(employee: e, onEdit: () => openForm(e)),
      ),
    );
  }

  Future<void> deleteItem(Employee item) async {
    if (!mounted) return;
    final index = widget.employees.indexOf(item);
    if (index < 0) return;
    setState(() => widget.employees.removeAt(index));
    widget.onChanged();
    var undone = false;
    final reason = await ScaffoldMessenger.of(context)
        .showSnackBar(
          SnackBar(
            content: Text('${item.name} removed'),
            duration: const Duration(seconds: 5),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () {
                undone = true;
                if (mounted) {
                  setState(() => widget.employees.insert(index, item));
                }
                widget.onChanged();
              },
            ),
          ),
        )
        .closed;
    if (undone || reason == SnackBarClosedReason.action) return;
    try {
      if (item.dbId != null) await ApiService.deleteEmployee(item.dbId!);
      if (mounted) showSuccessMsg(context, 'Employee deleted.');
    } catch (_) {
      if (mounted) {
        setState(
          () => widget.employees.insert(
            index.clamp(0, widget.employees.length),
            item,
          ),
        );
        widget.onChanged();
        showMsg(context, 'Could not delete this employee. It was restored.');
      }
    }
  }

  Future<void> refreshList() async {
    setState(() => _refreshError = null);
    try {
      final rows = await ApiService.getEmployees();
      if (!mounted) return;
      setState(() {
        widget.employees
          ..clear()
          ..addAll(
            rows.map((row) => Employee.fromJson(row as Map<String, dynamic>)),
          );
      });
      widget.onChanged();
    } catch (err) {
      if (mounted) {
        setState(
          () => _refreshError = err is ApiException
              ? err.message
              : 'Could not refresh employees. Try again.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final filterCategories = <String>{
      ...widget.employees.map((employee) => employee.role),
      ...widget.employees.map((employee) => employee.department),
      ...widget.employees.map((employee) => employee.employmentStatus),
      ...widget.employees.map((employee) => employee.employmentType),
    }.where((value) => value.trim().isNotEmpty).toList()..sort();
    final employees = widget.employees.where((employee) {
      final text =
          '${employee.name} ${employee.id} ${employee.role} ${employee.phone} ${employee.email} ${employee.college} ${employee.department} ${employee.employmentStatus} ${employee.employmentType} ${employee.reportingManager} ${employee.qualification}'
              .toLowerCase();
      return text.contains(_query.toLowerCase()) &&
          (_roles.isEmpty ||
              [
                employee.role,
                employee.department,
                employee.employmentStatus,
                employee.employmentType,
              ].any(_roles.contains));
    }).toList();
    employees.sort(
      (a, b) => _sortAscending
          ? a.name.toLowerCase().compareTo(b.name.toLowerCase())
          : b.name.toLowerCase().compareTo(a.name.toLowerCase()),
    );
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openForm(),
        icon: const Icon(Icons.add),
        label: const Text('Add Employee'),
      ),
      body: ResponsiveRecordGrid(
        title: 'Employees',
        subtitle: '${widget.employees.length} team members',
        headerIcon: Icons.people_outline,
        search: SearchPill(
          controller: _searchController,
          hintText: 'Search employees',
          onChanged: (value) => setState(() => _query = value),
          activeFilterCount: _roles.length,
          onFilter: () => FilterSheet.show(
            context,
            categories: filterCategories,
            selectedCategories: _roles,
            sortAscending: _sortAscending,
            onApply: (roles, ascending) => setState(() {
              _roles = roles;
              _sortAscending = ascending;
            }),
          ),
        ),
        filters: filterCategories.isEmpty
            ? null
            : SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: const Text('All'),
                        selected: _roles.isEmpty,
                        onSelected: (_) => setState(() => _roles = {}),
                      ),
                    ),
                    ...filterCategories.map(
                      (role) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(role),
                          selected: _roles.contains(role),
                          onSelected: (selected) => setState(() {
                            if (selected) {
                              _roles.add(role);
                            } else {
                              _roles.remove(role);
                            }
                          }),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        summary: exportToolbar(
          context,
          title: 'Employees',
          fileStem: 'ilogic_employees',
          rows: [
            const [
              'Employee ID',
              'Name',
              'Role',
              'Department',
              'Phone',
              'Email',
              'Employment Status',
              'Employment Type',
              'Reporting Manager',
              'Joining Date',
              'Date of Birth',
            ],
            ...employees.map(
              (employee) => [
                employee.id,
                employee.name,
                employee.role,
                employee.department,
                employee.phone,
                employee.email,
                employee.employmentStatus,
                employee.employmentType,
                employee.reportingManager,
                employee.joiningDate,
                employee.dob,
              ],
            ),
          ],
        ),
        onRefresh: refreshList,
        errorMessage: _refreshError,
        onRetry: refreshList,
        hasRecords: widget.employees.isNotEmpty,
        itemCount: employees.length,
        noRecords: const AppEmpty(
          icon: Icons.people_outline,
          title: 'No Employees Yet',
          subtitle: 'Click Add Employee to create a record.',
        ),
        noResults: const BrandEmptyState(
          icon: Icons.search_off_rounded,
          title: 'No matching employees',
          message: 'Try another name or role filter.',
        ),
        itemBuilder: (context, index) {
          final employee = employees[index];
          final key = employee.dbId ?? employee.id;
          return GlassEntrance(
            key: ValueKey('employee-entrance-$key'),
            duration: index < 6
                ? Duration(milliseconds: 190 + index * 25)
                : Duration.zero,
            child: Stack(
              children: [
                Positioned.fill(
                  child: ThumbTile(
                    name: employee.name,
                    subtitle: employee.phone,
                    badge: employee.role.isEmpty ? 'Employee' : employee.role,
                    highlightQuery: _query,
                    initials: initialsFor(employee.name),
                    photo: employee.photo == null
                        ? null
                        : Hero(
                            tag: 'employee-photo-$key',
                            child: SizedBox(
                              width: 72,
                              height: 72,
                              child: ClipOval(
                                child: Image.memory(
                                  employee.photo!,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          ),
                    onTap: () => showDetails(employee),
                    onLongPress: () => showGridRecordActions(
                      context,
                      phone: employee.phone,
                      previewTitle: employee.name,
                      previewDetails:
                          'Role: ${employee.role}\nPhone: ${employee.phone}\nEmail: ${employee.email}\nJoining date: ${employee.joiningDate}',
                      onEdit: () => openForm(employee),
                      onDelete: () => deleteItem(employee),
                    ),
                  ),
                ),
                Positioned(
                  top: 2,
                  right: 2,
                  child: RecordOverflowMenu(
                    onEdit: () => openForm(employee),
                    onDelete: () => deleteItem(employee),
                  ),
                ),
                if (employee.phone.trim().isNotEmpty)
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: IconButton.filledTonal(
                      tooltip: 'Call ${employee.name}',
                      onPressed: () => openContact(
                        context,
                        Uri(scheme: 'tel', path: employee.phone),
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: context.appPalette.primary.withValues(
                          alpha: .14,
                        ),
                        foregroundColor: context.appPalette.primary,
                        minimumSize: const Size(38, 38),
                      ),
                      icon: const Icon(Icons.call_rounded, size: 18),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ==================================================
// EMPLOYEE DETAILS
// ==================================================

class EmployeeDetailsPage extends StatelessWidget {
  final Employee employee;
  final VoidCallback? onEdit;
  const EmployeeDetailsPage({super.key, required this.employee, this.onEdit});

  Widget _section(String title, List<Widget> rows) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [sectionTitle(title), ...rows],
      ),
    ),
  );

  Widget _row(String label, String value) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  String _serviceDuration(String raw) {
    final start = DateTime.tryParse(raw);
    if (start == null) return '';
    final today = DateUtils.dateOnly(DateTime.now());
    var years = today.year - start.year;
    var months = today.month - start.month;
    var days = today.day - start.day;
    if (days < 0) {
      months--;
      final previousMonth = DateTime(today.year, today.month, 0);
      days += previousMonth.day;
    }
    if (months < 0) {
      years--;
      months += 12;
    }
    if (years < 0) return '';
    final parts = <String>[];
    if (years > 0) parts.add('$years yr${years == 1 ? '' : 's'}');
    if (months > 0) parts.add('$months mo');
    if (days > 0 || parts.isEmpty) {
      parts.add('$days day${days == 1 ? '' : 's'}');
    }
    return parts.join(' ');
  }

  String _probationDaysLeft(String raw) {
    final end = DateTime.tryParse(raw);
    if (end == null) return '';
    final days = DateUtils.dateOnly(
      end,
    ).difference(DateUtils.dateOnly(DateTime.now())).inDays;
    if (days < 0) return 'Completed';
    if (days == 0) return 'Due today';
    return '$days days left';
  }

  @override
  Widget build(BuildContext context) {
    final e = employee;
    return ProfileDetailScaffold(
      title: e.name,
      subtitle: e.role,
      avatar: Hero(
        tag: 'employee-photo-${e.dbId ?? e.id}',
        child: CircleAvatar(
          radius: 28,
          backgroundColor: context.appPalette.primary.withValues(alpha: .14),
          backgroundImage: e.photo == null ? null : MemoryImage(e.photo!),
          child: e.photo == null
              ? Text(
                  initialsFor(e.name),
                  style: TextStyle(
                    color: context.appPalette.primary,
                    fontWeight: FontWeight.w700,
                  ),
                )
              : null,
        ),
      ),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _section('Personal Information', [
            _row('Employee ID', e.id),
            _row('Marital Status', e.maritalStatus),
            _row('Blood Group', e.bloodGroup),
            _row('Date of Birth', e.dob),
            _row('Gender', e.gender),
            _row('Current Address', e.address),
            _row('Permanent Address', e.permanentAddress),
            _row('City', e.city),
            _row('State', e.state),
            _row('Pincode', e.pincode),
          ]),
          _section('Contact Information', [
            _row('Phone', e.phone),
            _row('Alternate Phone', e.alternatePhone),
            _row('Email', e.email),
            _row('Office Email', e.officeEmail),
            _row('Father / Guardian', e.guardianName),
            _row('Emergency Contact', e.emergencyContactName),
            _row('Relationship', e.emergencyContactRelation),
            _row('Emergency Phone', e.emergencyContactPhone),
          ]),
          _section('Employment', [
            _row('Role / Designation', e.role),
            _row('Joining Date', e.joiningDate),
            _row('Service Duration', _serviceDuration(e.joiningDate)),
            _row('Experience', e.experience),
            _row('Resume', e.resume),
            _row('Department', e.department),
            _row('Employment Status', e.employmentStatus),
            _row('Employment Type', e.employmentType),
            _row('Reporting Manager', e.reportingManager),
            _row('Work Location', e.workLocation),
            _row('Probation End Date', e.probationEndDate),
            _row('Probation', _probationDaysLeft(e.probationEndDate)),
            _row(
              'Offer Letter',
              e.offerLetterGiven == null
                  ? ''
                  : (e.offerLetterGiven! ? 'Given' : 'Not given'),
            ),
            _row(
              'NDA',
              e.ndaSigned == null
                  ? ''
                  : (e.ndaSigned! ? 'Signed' : 'Not signed'),
            ),
            _row('Assets Issued', e.assetsIssued),
            _row('Certificates Issued', e.certificatesIssued),
            _row(
              'Laptop',
              e.laptopIssued == null
                  ? ''
                  : (e.laptopIssued! ? 'Issued' : 'Not issued'),
            ),
            _row(
              'ID Card',
              e.idCardIssued == null
                  ? ''
                  : (e.idCardIssued! ? 'Issued' : 'Not issued'),
            ),
            _row(
              'Access Card',
              e.accessCardIssued == null
                  ? ''
                  : (e.accessCardIssued! ? 'Issued' : 'Not issued'),
            ),
            _row(
              'Consent',
              e.consent == null
                  ? ''
                  : (e.consent! ? 'Confirmed' : 'Not confirmed'),
            ),
          ]),
          _section('Education', [
            _row('College', e.college),
            _row('Qualification', e.qualification),
            _row('Passed Out Year', e.passedOut),
            _row('CGPA / Percentage', e.cgpaOrPercentage),
          ]),
          _section('Experience', [
            _row('Previous Company', e.previousCompany),
            _row('Previous Role', e.previousRole),
            _row(
              'Skills',
              e.skills
                  .map((skill) => '${skill.name} (${skill.level})')
                  .join(', '),
            ),
            _row('Resume', e.resume),
          ]),
          if ([e.aadhaarLast4, e.panLast4].any((value) => value.isNotEmpty))
            _section('Identity · Admin only', [
              _row(
                'Aadhaar',
                e.aadhaarLast4.isEmpty ? '' : 'Last 4: ${e.aadhaarLast4}',
              ),
              _row('PAN', e.panLast4.isEmpty ? '' : '****${e.panLast4}'),
            ]),
          if ([
            e.accountHolder,
            e.bankName,
            e.accountLast4,
            e.ifsc,
            e.uan,
            e.esiNumber,
          ].any((value) => value.isNotEmpty))
            _section('Bank · Admin only', [
              _row('Account Holder', e.accountHolder),
              _row('Bank', e.bankName),
              _row(
                'Account Number',
                e.accountLast4.isEmpty ? '' : '****${e.accountLast4}',
              ),
              _row('IFSC', e.ifsc),
              _row('UAN', e.uan),
              _row('ESI Number', e.esiNumber),
            ]),
          if (e.skills.isNotEmpty) ...[
            sectionTitle('Skills'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final skill in e.skills)
                  Chip(label: Text('${skill.name} · ${skill.level}')),
              ],
            ),
          ],
        ],
      ),
      secondaryLabel: 'Call',
      secondaryIcon: Icons.call_outlined,
      onSecondary: e.phone.trim().isEmpty
          ? null
          : () => openContact(context, Uri(scheme: 'tel', path: e.phone)),
      primaryLabel: 'Edit',
      primaryIcon: Icons.edit_outlined,
      onPrimary:
          onEdit ??
          () => Navigator.of(
            context,
          ).push(sharedAxisRoute(EmployeeFormPage(employee: e))),
    );
  }
}

// ==================================================
// EMPLOYEE FORM
// ==================================================

class EmployeeFormPage extends StatefulWidget {
  final Employee? employee;
  final Map<String, String> initialValues;
  final bool voiceInitiated;
  final String voiceLanguage;

  const EmployeeFormPage({
    super.key,
    this.employee,
    this.initialValues = const {},
    this.voiceInitiated = false,
    this.voiceLanguage = 'en',
  });

  @override
  State<EmployeeFormPage> createState() => _EmployeeFormPageState();
}

class _EmployeeFormPageState extends State<EmployeeFormPage>
    with SmartFields<EmployeeFormPage> {
  final formKey = GlobalKey<FormState>();
  final names = [
    'Employee Name',
    'Employee ID',
    'Gender',
    'Date of Birth',
    'Marital Status',
    'Blood Group',
    'Phone Number',
    'Alternate Phone',
    'Email',
    'Office Email',
    'Address',
    'Permanent Address',
    'Same as current',
    'City',
    'State',
    'Pincode',
    'Guardian Name',
    'Emergency Contact Name',
    'Emergency Contact Relation',
    'Emergency Contact Phone',
    'Highest Qualification',
    'College',
    'Passed Out Year',
    'CGPA or Percentage',
    'Years of Experience',
    'Previous Company',
    'Previous Role',
    'Resume File Name',
    'Department',
    'Role / Designation',
    'Joining Date',
    'Employment Type',
    'Work Location',
    'Reporting Manager',
    'Probation End Date',
    'Employment Status',
    'Assets Issued',
    'Certificates Issued',
    'Offer Letter Given',
    'NDA Signed',
    'Laptop Issued',
    'ID Card Issued',
    'Access Card Issued',
    'Consent',
  ];

  final fields = <String, TextEditingController>{};
  final skillNames = <TextEditingController>[];
  final skillLevels = <String>[];
  Uint8List? photo;
  bool saving = false;
  bool _voiceSummarySpeaking = false;
  bool _dirty = false;
  bool _reviewing = false;
  int _currentStep = 0;
  bool offerLetterGiven = false;
  bool ndaSigned = false;
  bool laptopIssued = false;
  bool idCardIssued = false;
  bool accessCardIssued = false;
  bool consent = false;
  bool sameAsCurrentAddress = false;
  final aadhaarLast4Controller = TextEditingController();
  final panController = TextEditingController();
  final accountHolderController = TextEditingController();
  final bankNameController = TextEditingController();
  final accountNumberController = TextEditingController();
  final ifscController = TextEditingController();
  final uanController = TextEditingController();
  final esiController = TextEditingController();
  String existingPanLast4 = '';
  String existingAccountLast4 = '';
  int _validationAttempt = 0;

  List<int> get _visibleFormSections => ApiService.isAdmin
      ? const [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]
      : const [0, 1, 2, 3, 4, 5, 8, 9];

  int get _activeSection => _visibleFormSections[_currentStep];

  @override
  Map<String, TextEditingController> get smartFields => fields;

  @override
  void initState() {
    super.initState();
    for (final n in names) {
      fields[n] = TextEditingController();
    }

    final e = widget.employee;
    if (e == null && !widget.voiceInitiated) {
      restoreSessionDraft('employee', fields);
    }
    if (e != null) {
      final values = <String, String>{
        'Employee Name': e.name,
        'Employee ID': e.id,
        'Gender': e.gender,
        'Date of Birth': e.dob,
        'Marital Status': e.maritalStatus,
        'Blood Group': e.bloodGroup,
        'Phone Number': e.phone,
        'Alternate Phone': e.alternatePhone,
        'Email': e.email,
        'Office Email': e.officeEmail,
        'Address': e.address,
        'Permanent Address': e.permanentAddress,
        'City': e.city,
        'State': e.state,
        'Pincode': e.pincode,
        'Guardian Name': e.guardianName,
        'Emergency Contact Name': e.emergencyContactName,
        'Emergency Contact Relation': e.emergencyContactRelation,
        'Emergency Contact Phone': e.emergencyContactPhone,
        'Highest Qualification': e.qualification,
        'College': e.college,
        'Passed Out Year': e.passedOut,
        'CGPA or Percentage': e.cgpaOrPercentage,
        'Years of Experience': e.experience,
        'Previous Company': e.previousCompany,
        'Previous Role': e.previousRole,
        'Resume File Name': e.resume,
        'Department': e.department,
        'Role / Designation': e.role,
        'Joining Date': e.joiningDate,
        'Employment Type': e.employmentType,
        'Work Location': e.workLocation,
        'Reporting Manager': e.reportingManager,
        'Probation End Date': e.probationEndDate,
        'Employment Status': e.employmentStatus,
        'Assets Issued': e.assetsIssued,
        'Certificates Issued': e.certificatesIssued,
        'Offer Letter Given': (e.offerLetterGiven ?? false).toString(),
        'NDA Signed': (e.ndaSigned ?? false).toString(),
        'Laptop Issued': (e.laptopIssued ?? false).toString(),
        'ID Card Issued': (e.idCardIssued ?? false).toString(),
        'Access Card Issued': (e.accessCardIssued ?? false).toString(),
        'Consent': (e.consent ?? false).toString(),
      };
      for (final entry in values.entries) {
        fields[entry.key]!.text = entry.value;
      }
      photo = e.photo;
      if (ApiService.isAdmin) {
        aadhaarLast4Controller.text = e.aadhaarLast4;
        accountHolderController.text = e.accountHolder;
        bankNameController.text = e.bankName;
        ifscController.text = e.ifsc;
        uanController.text = e.uan;
        esiController.text = e.esiNumber;
        existingPanLast4 = e.panLast4;
        existingAccountLast4 = e.accountLast4;
      }
      for (final s in e.skills) {
        skillNames.add(TextEditingController(text: s.name));
        skillLevels.add(s.level);
      }
    }
    offerLetterGiven = fields['Offer Letter Given']!.text == 'true';
    ndaSigned = fields['NDA Signed']!.text == 'true';
    laptopIssued = fields['Laptop Issued']!.text == 'true';
    idCardIssued = fields['ID Card Issued']!.text == 'true';
    accessCardIssued = fields['Access Card Issued']!.text == 'true';
    consent = fields['Consent']!.text == 'true';
    sameAsCurrentAddress =
        fields['Same as current']!.text == 'true' ||
        (e != null &&
            e.permanentAddress.isNotEmpty &&
            e.address == e.permanentAddress);
    if (sameAsCurrentAddress) {
      fields['Permanent Address']!.text = fields['Address']!.text;
    }
    if (fields['Employment Status']!.text.isEmpty) {
      fields['Employment Status']!.text = 'Active';
    }
    if (fields['Employment Type']!.text.isEmpty) {
      fields['Employment Type']!.text = 'Full-time';
    }
    if (skillNames.isEmpty) addSkill();

    if (e == null) {
      // new employee: today's date and the next free ID are filled for you
      fields['Joining Date']!.text = todayIso();
      markAuto(['Joining Date']);
      fillNextCode('employee', 'Employee ID');
    }
    for (final entry in widget.initialValues.entries) {
      if (fields.containsKey(entry.key)) fields[entry.key]!.text = entry.value;
    }
    _dirty = widget.voiceInitiated && widget.initialValues.isNotEmpty;
    watchFields({});
  }

  Future<void> _confirmVoiceSave() async {
    final confirmed = await showVoiceSaveConfirmation(
      context,
      summary: _voiceSaveSummary(),
      language: widget.voiceLanguage,
    );
    if (!mounted) return;
    if (confirmed != true) {
      if (confirmed == false) {
        showMsg(context, 'Save cancelled. No employee was saved.');
      }
      return;
    }
    await save();
  }

  Future<void> _handleSavePress() async {
    if (_voiceSummarySpeaking) return;
    if (_reviewing && widget.voiceInitiated) {
      setState(() => _voiceSummarySpeaking = true);
      try {
        await speakVoiceSaveSummary(
          summary: _voiceSaveSummary(),
          language: widget.voiceLanguage,
        );
      } catch (error) {
        if (mounted) {
          showMsg(context, 'Could not read the details aloud: $error');
        }
      } finally {
        if (mounted) setState(() => _voiceSummarySpeaking = false);
      }
    }
    await save();
  }

  String _voiceSaveSummary() {
    final details = [
      if (fields['Employee Name']!.text.trim().isNotEmpty)
        'Name ${fields['Employee Name']!.text.trim()}',
      if (fields['Phone Number']!.text.trim().isNotEmpty)
        'phone ${fields['Phone Number']!.text.trim()}',
    ];
    return details.isEmpty
        ? 'Review employee details before saving'
        : 'Save employee. ${details.join(', ')}';
  }

  void addSkill() {
    setState(() {
      skillNames.add(TextEditingController());
      skillLevels.add('Medium');
    });
  }

  void applyResume(Map<String, dynamic> d, String fileName) {
    void put(String label, dynamic v) => setAuto(label, _s(v));

    setState(() {
      _dirty = true;
      put('Employee Name', d['name']);
      put('Phone Number', d['phone']);
      put('Email', d['email']);
      put('Address', d['address']);
      put('College', d['college']);
      put('Passed Out Year', d['passed_out_year']);
      put('Highest Qualification', d['qualification']);
      put('Role / Designation', d['job_role']);
      put('Years of Experience', d['experience']);
      put('Date of Birth', d['date_of_birth']);
      put('Gender', d['gender']);
      put('Joining Date', d['joining_date']);
      if (fileName.isNotEmpty) put('Resume File Name', fileName);

      final sk = d['skills'];
      if (sk is List && sk.isNotEmpty) {
        for (final c in skillNames) {
          c.dispose();
        }
        skillNames.clear();
        skillLevels.clear();
        for (final k in sk) {
          if (k is Map && _s(k['name']).trim().isNotEmpty) {
            skillNames.add(TextEditingController(text: _s(k['name']).trim()));
            final lv = _s(k['level']);
            skillLevels.add(
              ['Low', 'Medium', 'Excellent'].contains(lv) ? lv : 'Medium',
            );
          }
        }
        if (skillNames.isEmpty) {
          skillNames.add(TextEditingController());
          skillLevels.add('Medium');
        }
      }
    });
  }

  Future<void> pickPhoto() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 70,
      maxWidth: 600,
    );
    if (file != null) {
      photo = await file.readAsBytes();
      setState(() => _dirty = true);
    }
  }

  Widget _formSection(String title, List<String> labels) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          sectionTitle(title),
          ...labels.map((n) {
            final options = switch (n) {
              'Gender' => const [
                'Female',
                'Male',
                'Non-binary',
                'Prefer not to say',
                'Other',
              ],
              'Marital Status' => const [
                'Single',
                'Married',
                'Divorced',
                'Widowed',
                'Other',
              ],
              'Blood Group' => const [
                'A+',
                'A-',
                'B+',
                'B-',
                'AB+',
                'AB-',
                'O+',
                'O-',
              ],
              'Employment Status' => const [
                'Active',
                'Probation',
                'On Leave',
                'Resigned',
                'Terminated',
              ],
              'Employment Type' => const [
                'Full-time',
                'Part-time',
                'Contract',
                'Intern',
              ],
              'Emergency Contact Relation' => const [
                'Parent',
                'Spouse',
                'Sibling',
                'Child',
                'Other',
              ],
              'Work Location' => const ['Office', 'Remote', 'Hybrid', 'Other'],
              _ => null,
            };
            if (options != null) {
              final preferred = switch (n) {
                'Employment Status' => 'Active',
                'Employment Type' => 'Full-time',
                'Emergency Contact Relation' => 'Other',
                'Work Location' => 'Office',
                _ => options.first,
              };
              final current = options.contains(fields[n]!.text)
                  ? fields[n]!.text
                  : preferred;
              return dropdownField(
                n,
                current,
                options,
                (value) => setState(() {
                  fields[n]!.text = value!;
                  _dirty = true;
                }),
              );
            }
            final displayLabel = switch (n) {
              'Employee Name' => 'Full Name',
              'Employee ID' => 'Employee Code',
              'Address' => 'Current Address',
              'Email' => 'Personal Email',
              'CGPA or Percentage' => 'CGPA or Percentage',
              _ => n,
            };
            return textField(
              fields[n]!,
              displayLabel,
              required: ['Employee Name', 'Phone Number'].contains(n),
              maxLines: n == 'Address' ? 2 : 1,
              date: isDateLabel(n),
              keyboardType: n == 'Passed Out Year' || n == 'Pincode'
                  ? TextInputType.number
                  : n == 'Phone Number' ||
                        n == 'Alternate Phone' ||
                        n == 'Emergency Contact Phone'
                  ? TextInputType.phone
                  : n == 'Email' || n == 'Office Email'
                  ? TextInputType.emailAddress
                  : null,
              autoFilled: isAutoHighlighted(n),
            );
          }),
        ],
      ),
    ),
  );

  bool _validateVisibleStep() {
    final phone = fields['Phone Number']!.text.trim();
    final email = fields['Email']!.text.trim();
    final alternatePhone = fields['Alternate Phone']!.text.trim();
    final officeEmail = fields['Office Email']!.text.trim();
    final emergencyPhone = fields['Emergency Contact Phone']!.text.trim();
    if ((_activeSection == 1 &&
            (!isValidPhone(phone) ||
                !isValidPhone(alternatePhone) ||
                !isValidEmail(email) ||
                !isValidEmail(officeEmail))) ||
        (_activeSection == 2 && !isValidPhone(emergencyPhone))) {
      showMsg(context, 'Enter a valid phone number and email address.');
      return false;
    }
    if (_activeSection == 1 && !isValidPincode(fields['Pincode']!.text)) {
      showMsg(context, 'Enter a valid 6-digit pincode.');
      return false;
    }
    if (_activeSection == 6) {
      final aadhaarLast4 = aadhaarLast4Controller.text.trim();
      final pan = panController.text.trim();
      if (aadhaarLast4.isNotEmpty &&
          !RegExp(r'^\d{4}$').hasMatch(aadhaarLast4)) {
        showMsg(context, 'Enter only the last 4 Aadhaar digits.');
        return false;
      }
      if (pan.isNotEmpty &&
          !RegExp(r'^[A-Z]{5}\d{4}[A-Z]$').hasMatch(pan.toUpperCase())) {
        showMsg(context, 'Enter a valid PAN.');
        return false;
      }
    }
    if (_activeSection == 7) {
      final account = accountNumberController.text.trim();
      final ifsc = ifscController.text.trim();
      if (account.isNotEmpty && !RegExp(r'^\d{9,18}$').hasMatch(account)) {
        showMsg(context, 'Bank account number must have 9 to 18 digits.');
        return false;
      }
      if (ifsc.isNotEmpty &&
          !RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(ifsc.toUpperCase())) {
        showMsg(context, 'Enter a valid IFSC code.');
        return false;
      }
    }
    if (_activeSection == 9 && !consent) {
      showMsg(context, 'Please confirm consent before saving.');
      return false;
    }
    final invalidFields = formKey.currentState!.validateGranularly();
    if (invalidFields.isNotEmpty) {
      setState(() => _validationAttempt++);
      final firstInvalid = invalidFields.first;
      final invalidContext = firstInvalid.context;
      final scrollDuration = MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 250);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && invalidContext.mounted) {
          Scrollable.ensureVisible(
            invalidContext,
            duration: scrollDuration,
            curve: Curves.easeOut,
          );
        }
      });
      return false;
    }
    return true;
  }

  Future<bool> _confirmDuplicatePhone() async {
    final candidatePhones =
        [fields['Phone Number']!.text, fields['Alternate Phone']!.text]
            .map((value) => value.replaceAll(RegExp(r'\D'), ''))
            .where((value) => value.isNotEmpty)
            .toSet();
    final candidateEmails =
        [fields['Email']!.text, fields['Office Email']!.text]
            .map((value) => value.trim().toLowerCase())
            .where((value) => value.isNotEmpty)
            .toSet();
    try {
      final records = await ApiService.getEmployees();
      final duplicateLabels = <String>{};
      for (final raw in records) {
        final data = Map<String, dynamic>.from(raw as Map);
        if (widget.employee?.dbId != null &&
            data['id'] == widget.employee!.dbId) {
          continue;
        }
        final otherPhones = [data['phone'], data['alternate_phone']]
            .map((value) => '${value ?? ''}'.replaceAll(RegExp(r'\D'), ''))
            .where((value) => value.isNotEmpty);
        final otherEmails = [data['email'], data['office_email']]
            .map((value) => '${value ?? ''}'.trim().toLowerCase())
            .where((value) => value.isNotEmpty);
        if (otherPhones.any(candidatePhones.contains)) {
          duplicateLabels.add('phone');
        }
        if (otherEmails.any(candidateEmails.contains)) {
          duplicateLabels.add('email');
        }
      }
      if (duplicateLabels.isEmpty || !mounted) return true;
      return await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: const Text('Possible duplicate employee'),
              content: Text(
                'Another employee has the same ${duplicateLabels.join(' or ')}. Continue saving anyway?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Review'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('Continue'),
                ),
              ],
            ),
          ) ??
          false;
    } catch (_) {
      if (mounted) {
        showMsg(
          context,
          'Could not check duplicate phone. Check the connection and retry.',
        );
      }
      return false;
    }
  }

  Future<void> save() async {
    if (saving) return;
    if (!_reviewing) {
      if (!_validateVisibleStep()) return;
      setState(() {
        if (_currentStep < _visibleFormSections.length - 1) {
          _currentStep++;
        } else {
          _reviewing = true;
        }
      });
      return;
    }
    if (!await _confirmDuplicatePhone()) return;

    final e = Employee(
      name: fields['Employee Name']!.text,
      id: fields['Employee ID']!.text,
      joiningDate: fields['Joining Date']!.text,
      college: fields['College']!.text,
      phone: fields['Phone Number']!.text,
      email: fields['Email']!.text,
      passedOut: fields['Passed Out Year']!.text,
      qualification: fields['Highest Qualification']!.text,
      role: fields['Role / Designation']!.text,
      address: fields['Address']!.text,
      experience: fields['Years of Experience']!.text,
      dob: fields['Date of Birth']!.text,
      gender: fields['Gender']!.text,
      resume: fields['Resume File Name']!.text,
      department: fields['Department']!.text,
      employmentStatus: fields['Employment Status']!.text,
      employmentType: fields['Employment Type']!.text,
      reportingManager: fields['Reporting Manager']!.text,
      workLocation: fields['Work Location']!.text,
      probationEndDate: fields['Probation End Date']!.text,
      emergencyContactName: fields['Emergency Contact Name']!.text,
      emergencyContactRelation: fields['Emergency Contact Relation']!.text,
      emergencyContactPhone: fields['Emergency Contact Phone']!.text,
      maritalStatus: fields['Marital Status']!.text,
      bloodGroup: fields['Blood Group']!.text,
      alternatePhone: fields['Alternate Phone']!.text,
      officeEmail: fields['Office Email']!.text,
      permanentAddress: fields['Permanent Address']!.text,
      city: fields['City']!.text,
      state: fields['State']!.text,
      pincode: fields['Pincode']!.text,
      guardianName: fields['Guardian Name']!.text,
      cgpaOrPercentage: fields['CGPA or Percentage']!.text,
      previousCompany: fields['Previous Company']!.text,
      previousRole: fields['Previous Role']!.text,
      certificatesIssued: fields['Certificates Issued']!.text,
      offerLetterGiven: offerLetterGiven,
      ndaSigned: ndaSigned,
      laptopIssued: laptopIssued,
      idCardIssued: idCardIssued,
      accessCardIssued: accessCardIssued,
      consent: consent,
      assetsIssued: fields['Assets Issued']!.text,
      photo: photo,
      skills: [
        for (int i = 0; i < skillNames.length; i++)
          if (skillNames[i].text.trim().isNotEmpty)
            EmployeeSkill(skillNames[i].text.trim(), skillLevels[i]),
      ],
    );

    setState(() => saving = true);
    try {
      final data = e.toJson();
      if (ApiService.isAdmin) {
        data.addAll({
          'aadhaar_last4': aadhaarLast4Controller.text.trim(),
          'account_holder': accountHolderController.text.trim(),
          'bank_name': bankNameController.text.trim(),
          'ifsc': ifscController.text.trim().toUpperCase(),
          'uan': uanController.text.trim(),
          'esi_number': esiController.text.trim(),
          if (panController.text.trim().isNotEmpty)
            'pan': panController.text.trim().toUpperCase(),
          if (accountNumberController.text.trim().isNotEmpty)
            'account_number': accountNumberController.text.trim(),
        });
      }
      final json = widget.employee == null
          ? await ApiService.addEmployee(data)
          : await ApiService.updateEmployee(widget.employee!.dbId!, data);
      if (!mounted) return;
      clearSessionDraft('employee');
      _dirty = false;
      Navigator.pop(context, Employee.fromJson(json));
    } catch (err) {
      if (!mounted) return;
      setState(() => saving = false);
      showMsg(context, err.toString());
    }
  }

  Widget _reviewLine(String label, String value) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 136,
            child: Text(
              label,
              style: TextStyle(
                color: context.appPalette.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  void _editReviewSection(int section) {
    final step = _visibleFormSections.indexOf(section);
    if (step < 0) return;
    setState(() {
      _currentStep = step;
      _reviewing = false;
    });
  }

  Widget _reviewCard(String title, int section, List<Widget> rows) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: sectionTitle(title)),
              TextButton.icon(
                onPressed: () => _editReviewSection(section),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Edit'),
              ),
            ],
          ),
          ...rows,
        ],
      ),
    ),
  );

  Widget _reviewContent() => ListView(
    padding: const EdgeInsets.all(18),
    children: [
      if (widget.voiceInitiated)
        Card(
          child: ListTile(
            leading: const Icon(Icons.mic_none),
            title: const Text('Save by voice'),
            subtitle: const Text(
              'Hear the entered details, then say yes or no.',
            ),
            trailing: IconButton(
              tooltip: 'Confirm save by voice',
              onPressed: saving || _voiceSummarySpeaking
                  ? null
                  : _confirmVoiceSave,
              icon: const Icon(Icons.record_voice_over),
            ),
          ),
        ),
      Card(
        child: ListTile(
          leading: Icon(
            Icons.fact_check_outlined,
            color: context.appPalette.primary,
          ),
          title: Text('Review employee details'),
          subtitle: Text('Each section can be edited before saving.'),
        ),
      ),
      _reviewCard('Basic', 0, [
        _reviewLine('Photo', photo == null ? '' : 'Selected'),
        _reviewLine('Employee Code', fields['Employee ID']!.text),
        _reviewLine('Name', fields['Employee Name']!.text),
        _reviewLine('Gender', fields['Gender']!.text),
        _reviewLine('Date of Birth', fields['Date of Birth']!.text),
        _reviewLine('Marital Status', fields['Marital Status']!.text),
        _reviewLine('Blood Group', fields['Blood Group']!.text),
      ]),
      _reviewCard('Contact', 1, [
        _reviewLine('Phone', fields['Phone Number']!.text),
        _reviewLine('Alternate Phone', fields['Alternate Phone']!.text),
        _reviewLine('Personal Email', fields['Email']!.text),
        _reviewLine('Office Email', fields['Office Email']!.text),
        _reviewLine('Current Address', fields['Address']!.text),
        _reviewLine('Permanent Address', fields['Permanent Address']!.text),
        _reviewLine('City', fields['City']!.text),
        _reviewLine('State', fields['State']!.text),
        _reviewLine('Pincode', fields['Pincode']!.text),
      ]),
      _reviewCard('Emergency', 2, [
        _reviewLine('Father / Guardian', fields['Guardian Name']!.text),
        _reviewLine('Contact Name', fields['Emergency Contact Name']!.text),
        _reviewLine('Relationship', fields['Emergency Contact Relation']!.text),
        _reviewLine('Phone', fields['Emergency Contact Phone']!.text),
      ]),
      _reviewCard('Education', 3, [
        _reviewLine('Qualification', fields['Highest Qualification']!.text),
        _reviewLine('College', fields['College']!.text),
        _reviewLine('Passed-out Year', fields['Passed Out Year']!.text),
        _reviewLine('CGPA / Percentage', fields['CGPA or Percentage']!.text),
      ]),
      _reviewCard('Experience', 4, [
        _reviewLine('Total Experience', fields['Years of Experience']!.text),
        _reviewLine('Previous Company', fields['Previous Company']!.text),
        _reviewLine('Previous Role', fields['Previous Role']!.text),
        _reviewLine('Skills', _skillsSummary()),
        _reviewLine('Resume', fields['Resume File Name']!.text),
      ]),
      _reviewCard('Job', 5, [
        _reviewLine('Department', fields['Department']!.text),
        _reviewLine('Job Role', fields['Role / Designation']!.text),
        _reviewLine('Joining Date', fields['Joining Date']!.text),
        _reviewLine('Employment Type', fields['Employment Type']!.text),
        _reviewLine('Work Location', fields['Work Location']!.text),
        _reviewLine('Reporting Manager', fields['Reporting Manager']!.text),
        _reviewLine('Probation End Date', fields['Probation End Date']!.text),
        _reviewLine('Status', fields['Employment Status']!.text),
      ]),
      if (ApiService.isAdmin)
        _reviewCard('Identity', 6, [
          _reviewLine('Aadhaar Last 4', aadhaarLast4Controller.text),
          _reviewLine(
            'PAN',
            panController.text.trim().isEmpty
                ? (existingPanLast4.isEmpty ? '' : '•••• $existingPanLast4')
                : '•••• ${panController.text.trim().toUpperCase().substring(6)}',
          ),
        ]),
      if (ApiService.isAdmin)
        _reviewCard('Bank', 7, [
          _reviewLine('Account Holder', accountHolderController.text),
          _reviewLine('Bank', bankNameController.text),
          _reviewLine(
            'Account Number',
            accountNumberController.text.isEmpty
                ? (existingAccountLast4.isEmpty
                      ? ''
                      : '•••• $existingAccountLast4')
                : '•••• ${accountNumberController.text.substring(accountNumberController.text.length - 4)}',
          ),
          _reviewLine('IFSC', ifscController.text),
          _reviewLine('UAN', uanController.text),
          _reviewLine('ESI Number', esiController.text),
        ]),
      _reviewCard('Documents and Items', 8, [
        _reviewLine('Offer Letter', offerLetterGiven ? 'Given' : 'Not given'),
        _reviewLine('NDA', ndaSigned ? 'Signed' : 'Not signed'),
        _reviewLine('Certificates', fields['Certificates Issued']!.text),
        _reviewLine('Laptop', laptopIssued ? 'Issued' : 'Not issued'),
        _reviewLine('ID Card', idCardIssued ? 'Issued' : 'Not issued'),
        _reviewLine('Access Card', accessCardIssued ? 'Issued' : 'Not issued'),
        _reviewLine('Other Items', fields['Assets Issued']!.text),
      ]),
      _reviewCard('Consent', 9, [
        _reviewLine('Confirmed', consent ? 'Yes' : 'No'),
      ]),
    ],
  );

  String _skillsSummary() => [
    for (int i = 0; i < skillNames.length; i++)
      if (skillNames[i].text.trim().isNotEmpty)
        '${skillNames[i].text.trim()} (${skillLevels[i]})',
  ].join(', ');

  Widget _draftSwitch(
    String title,
    String fieldName,
    bool value,
    void Function(bool) update,
  ) => SwitchListTile(
    title: Text(title),
    value: value,
    onChanged: (next) => setState(() {
      update(next);
      fields[fieldName]!.text = next.toString();
      saveSessionDraft('employee', fields);
      _dirty = true;
    }),
  );

  Widget _secretInput(
    TextEditingController controller,
    String label, {
    TextInputType? keyboardType,
    int? maxLength,
    bool obscureText = false,
    String? helperText,
  }) => TextFormField(
    controller: controller,
    keyboardType: keyboardType,
    maxLength: maxLength,
    obscureText: obscureText,
    decoration: InputDecoration(labelText: label, helperText: helperText),
    onChanged: (_) => setState(() => _dirty = true),
  );

  Widget _stepContent() {
    switch (_activeSection) {
      case 0:
        return Column(
          children: [
            SmartAutofillCard(kind: 'employee', onResult: applyResume),
            const SizedBox(height: 12),
            LeafCard(
              tint: context.appPalette.primary.withValues(alpha: .14),
              child: Column(
                children: [
                  Center(
                    child: GestureDetector(
                      onTap: pickPhoto,
                      child: CircleAvatar(
                        radius: 45,
                        backgroundImage: photo == null
                            ? null
                            : MemoryImage(photo!),
                        child: photo == null
                            ? const Icon(Icons.camera_alt)
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Profile photo only. Do not upload Aadhaar or identity documents.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            _formSection('Basic Information', [
              'Employee ID',
              'Employee Name',
              'Gender',
              'Date of Birth',
              'Marital Status',
              'Blood Group',
            ]),
          ],
        );
      case 1:
        return Column(
          children: [
            _formSection('Contact', [
              'Phone Number',
              'Alternate Phone',
              'Email',
              'Office Email',
              'Address',
              'Permanent Address',
              'City',
              'State',
              'Pincode',
            ]),
            Card(
              child: SwitchListTile(
                title: const Text('Permanent address same as current'),
                value: sameAsCurrentAddress,
                onChanged: (value) => setState(() {
                  sameAsCurrentAddress = value;
                  fields['Same as current']!.text = value.toString();
                  if (value) {
                    fields['Permanent Address']!.text = fields['Address']!.text;
                  }
                  saveSessionDraft('employee', fields);
                  _dirty = true;
                }),
              ),
            ),
          ],
        );
      case 2:
        return _formSection('Emergency Contact', [
          'Guardian Name',
          'Emergency Contact Name',
          'Emergency Contact Relation',
          'Emergency Contact Phone',
        ]);
      case 3:
        return _formSection('Education', [
          'Highest Qualification',
          'College',
          'Passed Out Year',
          'CGPA or Percentage',
        ]);
      case 4:
        return Column(
          children: [
            _formSection('Experience', [
              'Years of Experience',
              'Previous Company',
              'Previous Role',
              'Resume File Name',
            ]),
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    sectionTitle('Skills & Proficiency'),
                    ...List.generate(
                      skillNames.length,
                      (i) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _SkillEditorRow(
                          controller: skillNames[i],
                          level: skillLevels[i],
                          skillLabel: 'Skill',
                          onLevelChanged: (value) => setState(() {
                            skillLevels[i] = value;
                            _dirty = true;
                          }),
                          onRemove: () => setState(() {
                            _dirty = true;
                            skillNames[i].dispose();
                            skillNames.removeAt(i);
                            skillLevels.removeAt(i);
                            if (skillNames.isEmpty) addSkill();
                          }),
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        _dirty = true;
                        addSkill();
                      },
                      icon: const Icon(Icons.add),
                      label: const Text('Add Another Skill'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      case 5:
        return _formSection('Job', [
          'Department',
          'Role / Designation',
          'Joining Date',
          'Employment Type',
          'Work Location',
          'Reporting Manager',
          'Probation End Date',
          'Employment Status',
        ]);
      case 6:
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                sectionTitle('Identity · Admin only'),
                _secretInput(
                  aadhaarLast4Controller,
                  'Aadhaar last 4 digits',
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  helperText: 'Do not enter or upload a full Aadhaar number.',
                ),
                _secretInput(
                  panController,
                  'PAN',
                  obscureText: true,
                  maxLength: 10,
                  helperText: existingPanLast4.isEmpty
                      ? 'Stored encrypted; only the last 4 are shown.'
                      : 'Existing PAN ends in $existingPanLast4. Leave blank to keep it.',
                ),
              ],
            ),
          ),
        );
      case 7:
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                sectionTitle('Bank · Admin only'),
                _secretInput(accountHolderController, 'Account Holder'),
                _secretInput(bankNameController, 'Bank Name'),
                _secretInput(
                  accountNumberController,
                  'Bank Account Number',
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  helperText: existingAccountLast4.isEmpty
                      ? 'Stored encrypted; only the last 4 are shown.'
                      : 'Existing account ends in $existingAccountLast4. Leave blank to keep it.',
                ),
                _secretInput(ifscController, 'IFSC', maxLength: 11),
                _secretInput(uanController, 'UAN'),
                _secretInput(esiController, 'ESI Number'),
              ],
            ),
          ),
        );
      case 8:
        return Column(
          children: [
            _formSection('Documents and Items', [
              'Certificates Issued',
              'Assets Issued',
            ]),
            Card(
              child: Column(
                children: [
                  _draftSwitch(
                    'Offer letter given',
                    'Offer Letter Given',
                    offerLetterGiven,
                    (value) => offerLetterGiven = value,
                  ),
                  _draftSwitch(
                    'NDA signed',
                    'NDA Signed',
                    ndaSigned,
                    (value) => ndaSigned = value,
                  ),
                  _draftSwitch(
                    'Laptop issued',
                    'Laptop Issued',
                    laptopIssued,
                    (value) => laptopIssued = value,
                  ),
                  _draftSwitch(
                    'ID card issued',
                    'ID Card Issued',
                    idCardIssued,
                    (value) => idCardIssued = value,
                  ),
                  _draftSwitch(
                    'Access card issued',
                    'Access Card Issued',
                    accessCardIssued,
                    (value) => accessCardIssued = value,
                  ),
                ],
              ),
            ),
          ],
        );
      case 9:
        return Card(
          child: CheckboxListTile(
            value: consent,
            title: const Text('I confirm these details are accurate *'),
            onChanged: (value) => setState(() {
              consent = value ?? false;
              fields['Consent']!.text = consent.toString();
              saveSessionDraft('employee', fields);
              _dirty = true;
            }),
          ),
        );
      default:
        return const SizedBox.shrink();
    }
  }

  @override
  void dispose() {
    disposeAutoHighlight();
    for (final c in fields.values) {
      c.dispose();
    }
    for (final c in skillNames) {
      c.dispose();
    }
    aadhaarLast4Controller.dispose();
    panController.dispose();
    accountHolderController.dispose();
    bankNameController.dispose();
    accountNumberController.dispose();
    ifscController.dispose();
    uanController.dispose();
    esiController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty && !saving,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || !_dirty) return;
        if (await confirmDiscardChanges(context) && context.mounted) {
          _dirty = false;
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          title: BrandLogoTitle(
            title: _reviewing
                ? 'Review Employee'
                : widget.employee == null
                ? 'Add Employee'
                : 'Edit Employee',
          ),
        ),
        bottomNavigationBar: stickySaveBar(
          context,
          saving: saving || _voiceSummarySpeaking,
          label: _reviewing
              ? (widget.employee == null ? 'Save employee' : 'Update employee')
              : _currentStep < _visibleFormSections.length - 1
              ? 'Next'
              : 'Review details',
          onPressed: _handleSavePress,
        ),
        body: AppBackground(
          child: ValidationShake(
            trigger: _validationAttempt,
            child: Form(
              key: formKey,
              onChanged: () {
                if (sameAsCurrentAddress &&
                    fields['Permanent Address']!.text !=
                        fields['Address']!.text) {
                  fields['Permanent Address']!.text = fields['Address']!.text;
                }
                saveSessionDraft('employee', fields);
                setState(() => _dirty = true);
              },
              child: _reviewing
                  ? _reviewContent()
                  : ListView(
                      padding: const EdgeInsets.all(18),
                      children: [
                        StepIndicator(
                          currentStep: _currentStep,
                          count: _visibleFormSections.length,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Section ${_currentStep + 1} of ${_visibleFormSections.length}',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 12),
                        _stepContent(),
                        if (_currentStep > 0)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: OutlinedButton.icon(
                              onPressed: () => setState(() => _currentStep--),
                              icon: const Icon(Icons.arrow_back),
                              label: const Text('Back'),
                            ),
                          ),
                        const SizedBox(height: 24),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

// ==================================================

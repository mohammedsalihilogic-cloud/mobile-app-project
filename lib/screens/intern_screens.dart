part of '../main.dart';

// INTERN PAGE
// ==================================================

class InternPage extends StatefulWidget {
  final List<Intern> interns;
  final VoidCallback onChanged;

  const InternPage({super.key, required this.interns, required this.onChanged});

  @override
  State<InternPage> createState() => _InternPageState();
}

class _InternPageState extends State<InternPage> {
  final _searchController = TextEditingController();
  String _query = '';
  Set<String> _statuses = {};
  bool _sortAscending = true;
  String? _refreshError;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> openInternForm([Intern? old]) async {
    final result = await Navigator.of(
      context,
    ).push<Intern>(sharedAxisRoute(InternFormPage(intern: old)));

    if (!mounted || result == null) return;

    setState(() {
      if (old == null) {
        widget.interns.add(result);
      } else {
        final index = widget.interns.indexOf(old);
        if (index >= 0) widget.interns[index] = result;
      }
    });
    widget.onChanged();
    showSuccessMsg(context, old == null ? 'Intern added.' : 'Intern updated.');
  }

  void showInternDetails(Intern intern) async {
    await Navigator.push(
      context,
      sharedAxisRoute(
        InternDetailsPage(intern: intern, onEdit: () => openInternForm(intern)),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> deleteItem(Intern item) async {
    if (!mounted) return;
    final index = widget.interns.indexOf(item);
    if (index < 0) return;
    setState(() => widget.interns.removeAt(index));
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
                if (mounted) setState(() => widget.interns.insert(index, item));
                widget.onChanged();
              },
            ),
          ),
        )
        .closed;
    if (undone || reason == SnackBarClosedReason.action) return;
    try {
      if (item.dbId != null) await ApiService.deleteIntern(item.dbId!);
      if (mounted) showSuccessMsg(context, 'Intern deleted.');
    } catch (_) {
      if (mounted) {
        setState(
          () => widget.interns.insert(
            index.clamp(0, widget.interns.length),
            item,
          ),
        );
        widget.onChanged();
        showMsg(context, 'Could not delete this intern. It was restored.');
      }
    }
  }

  Future<void> refreshList() async {
    setState(() => _refreshError = null);
    try {
      final rows = await ApiService.getInterns();
      if (!mounted) return;
      setState(() {
        widget.interns
          ..clear()
          ..addAll(
            rows.map((row) => Intern.fromJson(row as Map<String, dynamic>)),
          );
      });
      widget.onChanged();
    } catch (err) {
      if (mounted) {
        setState(
          () => _refreshError = err is ApiException
              ? err.message
              : 'Could not refresh interns. Try again.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final filterCategories = <String>{
      ...widget.interns.map((intern) => intern.status),
      ...widget.interns.map((intern) => intern.workMode),
      ...widget.interns.map((intern) => intern.department),
      ...widget.interns.map((intern) => intern.domain),
    }.where((value) => value.trim().isNotEmpty).toList()..sort();
    final interns = widget.interns.where((intern) {
      final text =
          '${intern.name} ${intern.id} ${intern.phone} ${intern.whatsapp} ${intern.email} ${intern.domain} ${intern.college} ${intern.status} ${intern.workMode} ${intern.registerNumber} ${intern.department} ${intern.mentor} ${intern.project}'
              .toLowerCase();
      return text.contains(_query.toLowerCase()) &&
          (_statuses.isEmpty ||
              [
                intern.status,
                intern.workMode,
                intern.department,
                intern.domain,
              ].any(_statuses.contains));
    }).toList();
    interns.sort(
      (a, b) => _sortAscending
          ? a.name.toLowerCase().compareTo(b.name.toLowerCase())
          : b.name.toLowerCase().compareTo(a.name.toLowerCase()),
    );
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openInternForm(),
        icon: const Icon(Icons.add),
        label: const Text('Add Intern'),
      ),
      body: ResponsiveRecordGrid(
        title: 'Interns',
        subtitle: '${widget.interns.length} internship records',
        headerIcon: Icons.school_outlined,
        search: SearchPill(
          controller: _searchController,
          hintText: 'Search interns',
          onChanged: (value) => setState(() => _query = value),
          activeFilterCount: _statuses.length,
          onFilter: () => FilterSheet.show(
            context,
            categories: filterCategories,
            selectedCategories: _statuses,
            sortAscending: _sortAscending,
            onApply: (statuses, ascending) => setState(() {
              _statuses = statuses;
              _sortAscending = ascending;
            }),
          ),
        ),
        summary: exportToolbar(
          context,
          title: 'Interns',
          fileStem: 'ilogic_interns',
          rows: [
            const [
              'Intern ID',
              'Name',
              'Phone',
              'Email',
              'College',
              'Department',
              'Domain',
              'Status',
              'Joining Date',
              'Duration',
              'Mentor',
              'Project',
              'Register Number',
              'Work Mode',
              'Stipend',
              'Certificate Issue Date',
            ],
            ...interns.map(
              (intern) => [
                intern.id,
                intern.name,
                intern.phone,
                intern.email,
                intern.college,
                intern.department,
                intern.domain,
                intern.status,
                intern.joiningDate,
                intern.duration,
                intern.mentor,
                intern.project,
                intern.registerNumber,
                intern.workMode,
                intern.stipend,
                intern.certificateIssueDate,
              ],
            ),
          ],
        ),
        onRefresh: refreshList,
        errorMessage: _refreshError,
        onRetry: refreshList,
        hasRecords: widget.interns.isNotEmpty,
        itemCount: interns.length,
        noRecords: const AppEmpty(
          icon: Icons.school_outlined,
          title: 'No Interns Yet',
          subtitle: 'Click Add Intern to register a new intern.',
        ),
        noResults: const BrandEmptyState(
          icon: Icons.search_off_rounded,
          title: 'No matching interns',
          message: 'Try another name or status filter.',
        ),
        itemBuilder: (context, index) {
          final intern = interns[index];
          final key = intern.dbId ?? intern.id;
          return GlassEntrance(
            key: ValueKey('intern-entrance-$key'),
            duration: index < 6
                ? Duration(milliseconds: 190 + index * 25)
                : Duration.zero,
            child: Stack(
              children: [
                Positioned.fill(
                  child: _InternPhotoCard(
                    intern: intern,
                    highlightQuery: _query,
                    onTap: () => showInternDetails(intern),
                    onLongPress: () => showGridRecordActions(
                      context,
                      phone: intern.phone,
                      whatsapp: intern.whatsapp,
                      previewTitle: intern.name,
                      previewDetails:
                          'Domain: ${intern.domain}\nCollege: ${intern.college}\nStatus: ${intern.status}\nPhone: ${intern.phone}\nEnd date: ${intern.endDate}',
                      onEdit: () => openInternForm(intern),
                      onDelete: () => deleteItem(intern),
                    ),
                  ),
                ),
                Positioned(
                  top: 2,
                  right: 2,
                  child: RecordOverflowMenu(
                    onEdit: () => openInternForm(intern),
                    onDelete: () => deleteItem(intern),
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

class _InternPhotoCard extends StatelessWidget {
  final Intern intern;
  final String highlightQuery;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _InternPhotoCard({
    required this.intern,
    required this.highlightQuery,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final attendance = double.tryParse(intern.attendance) ?? 0;
    final progress = attendance.clamp(0, 100) / 100;
    final active = intern.status.toLowerCase() == 'active';
    return RichCard(
      padding: const EdgeInsets.all(12),
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ClipOval(
            child: SizedBox(
              width: 72,
              height: 72,
              child: intern.photo == null
                  ? ColoredBox(
                      color: context.appPalette.primary.withValues(alpha: .14),
                      child: Center(
                        child: Text(
                          initialsFor(intern.name),
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                color: context.appPalette.primary,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ),
                    )
                  : Image.memory(intern.photo!, fit: BoxFit.cover),
            ),
          ),
          const SizedBox(height: AppSpacing.x2),
          HighlightedText(
            intern.name,
            query: highlightQuery,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: context.appPalette.textPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppSpacing.x1),
          Text(
            intern.domain.isEmpty ? intern.college : intern.domain,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: context.appPalette.textSecondary,
            ),
          ),
          if (intern.duration.trim().isNotEmpty ||
              intern.attendance.trim().isNotEmpty) ...[
            const SizedBox(height: AppSpacing.x2),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: intern.attendance.trim().isEmpty ? null : progress,
                      minHeight: 5,
                      backgroundColor: context.appPalette.primary.withValues(
                        alpha: .12,
                      ),
                      color: active
                          ? context.appPalette.primary
                          : context.appPalette.textSecondary,
                    ),
                  ),
                ),
                if (intern.duration.trim().isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Text(
                    intern.duration,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: context.appPalette.textSecondary,
                      fontSize: 9,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ==================================================
// INTERN FORM
// ==================================================

class InternFormPage extends StatefulWidget {
  final Intern? intern;
  const InternFormPage({super.key, this.intern});

  @override
  State<InternFormPage> createState() => _InternFormPageState();
}

class _InternFormPageState extends State<InternFormPage>
    with SmartFields<InternFormPage> {
  final formKey = GlobalKey<FormState>();
  final fields = <String, TextEditingController>{};
  final skillNames = <TextEditingController>[];
  final skillLevels = <String>[];

  Uint8List? photo;
  bool saving = false;
  bool _dirty = false;
  bool _reviewing = false;
  int _currentStep = 0;
  int _validationAttempt = 0;
  final aadhaarLast4Controller = TextEditingController();

  @override
  Map<String, TextEditingController> get smartFields => fields;

  final groups = <String, List<String>>{
    'Basic': ['Intern ID', 'Intern Name', 'Gender', 'Date of Birth'],
    'Contact': [
      'Phone Number',
      'WhatsApp Number',
      'Email',
      'Address',
      'City',
      'State',
      'Pincode',
    ],
    'Emergency': [
      'Guardian Name',
      'Emergency Contact Name',
      'Emergency Contact Relation',
      'Emergency Contact Phone',
    ],
    'Education': [
      'College Name',
      'Department / Course',
      'Highest Qualification',
      'Register Number',
      'Passed Out Year',
      'CGPA',
    ],
    'Internship': [
      'Internship Domain',
      'Internship Type',
      'Work Mode',
      'Joining Date',
      'Internship Duration',
      'Internship End Date',
      'Assigned Mentor',
      'Project Name',
      'Stipend',
    ],
    'Skills': [
      'Resume File Name',
      'GitHub Link',
      'LinkedIn Link',
      'Profile Link',
    ],
    'Identity (Admin only)': [],
    'Progress': [
      'Attendance Percentage',
      'Task Status',
      'Performance Rating',
      'Mentor Feedback',
      'Intern Status',
    ],
    'Completion': [
      'Certificate Status',
      'Certificate Issue Date',
      'Full-time Opportunity',
    ],
    'Documents': ['College NOC Received', 'ID Proof Received', 'NDA Signed'],
  };

  String status = 'Active';
  String certificate = 'Not Issued';
  String opportunity = 'Not Evaluated';

  List<int> get _visibleSections => ApiService.isAdmin
      ? const [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]
      : const [0, 1, 2, 3, 4, 5, 7, 8, 9];
  int get _activeSection => _visibleSections[_currentStep];

  @override
  void initState() {
    super.initState();

    for (final list in groups.values) {
      for (final name in list) {
        fields[name] = TextEditingController();
      }
    }

    final intern = widget.intern;
    if (intern == null) restoreSessionDraft('intern', fields);
    if (intern != null) {
      final values = <String, String>{
        'Intern ID': intern.id,
        'Intern Name': intern.name,
        'Gender': intern.gender,
        'Date of Birth': intern.dateOfBirth,
        'Phone Number': intern.phone,
        'WhatsApp Number': intern.whatsapp,
        'Email': intern.email,
        'Address': intern.address,
        'City': intern.city,
        'State': intern.state,
        'Pincode': intern.pincode,
        'Guardian Name': intern.guardianName,
        'Emergency Contact Name': intern.emergencyContactName,
        'Emergency Contact Relation': intern.emergencyContactRelation,
        'Emergency Contact Phone': intern.emergencyContactPhone,
        'College Name': intern.college,
        'Department / Course': intern.department,
        'Highest Qualification': intern.qualification,
        'Register Number': intern.registerNumber,
        'Passed Out Year': intern.passedOut,
        'CGPA': intern.cgpa,
        'Internship Domain': intern.domain,
        'Internship Type': intern.internshipType,
        'Work Mode': intern.workMode,
        'Joining Date': intern.joiningDate,
        'Internship Duration': intern.duration,
        'Internship End Date': intern.endDate,
        'Assigned Mentor': intern.mentor,
        'Project Name': intern.project,
        'Stipend': intern.stipend,
        'Resume File Name': intern.resumeName,
        'GitHub Link': intern.githubLink,
        'LinkedIn Link': intern.linkedinLink,
        'Profile Link': intern.profileLink,
        'Attendance Percentage': intern.attendance,
        'Task Status': intern.taskStatus,
        'Performance Rating': intern.performance,
        'Mentor Feedback': intern.feedback,
        'Intern Status': intern.status,
        'Certificate Status': intern.certificate,
        'Certificate Issue Date': intern.certificateIssueDate,
        'Full-time Opportunity': intern.opportunity,
        'College NOC Received': (intern.collegeNocReceived ?? false).toString(),
        'ID Proof Received': (intern.idProofReceived ?? false).toString(),
        'NDA Signed': (intern.ndaSigned ?? false).toString(),
      };
      for (final entry in values.entries) {
        fields[entry.key]!.text = entry.value;
      }

      status = intern.status;
      certificate = intern.certificate;
      opportunity = intern.opportunity;
      photo = intern.photo;
      if (ApiService.isAdmin) aadhaarLast4Controller.text = intern.aadhaarLast4;

      for (final skill in intern.skills) {
        skillNames.add(TextEditingController(text: skill.name));
        skillLevels.add(skill.level);
      }
    } else {
      fields['Intern ID']!.text =
          'INT${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
      fields['Joining Date']!.text = todayIso();
      fields['Intern Status']!.text = status;
      fields['Certificate Status']!.text = certificate;
      fields['Full-time Opportunity']!.text = opportunity;
      // defaults the app may replace (autofill / calculation); anything you type stays
      markAuto(['Intern ID', 'Joining Date']);
      fillNextCode('intern', 'Intern ID');
    }

    if (fields['Intern Status']!.text.isEmpty) {
      fields['Intern Status']!.text = status;
    }
    if (fields['Certificate Status']!.text.isEmpty) {
      fields['Certificate Status']!.text = certificate;
    }
    if (fields['Full-time Opportunity']!.text.isEmpty) {
      fields['Full-time Opportunity']!.text = opportunity;
    }
    if (fields['Internship Type']!.text.isEmpty) {
      fields['Internship Type']!.text = 'Academic';
    }
    if (fields['Work Mode']!.text.isEmpty) {
      fields['Work Mode']!.text = 'On-site';
    }
    if (fields['Task Status']!.text.isEmpty) {
      fields['Task Status']!.text = 'Not Started';
    }

    if (skillNames.isEmpty) addSkill();

    watchFields({
      'Phone Number': () => setAuto('WhatsApp Number', val('Phone Number')),
      'Joining Date': _calcEndDate,
      'Internship Duration': _calcEndDate,
    });
  }

  String val(String name) => fields[name]!.text.trim();

  /// End date = joining date + duration ("3 months", "6 weeks", "45 days").
  void _calcEndDate() {
    final end = endDateFor(
      DateTime.tryParse(val('Joining Date')),
      val('Internship Duration'),
    );
    setAuto('Internship End Date', end == null ? '' : isoDate(end));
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
      put('Intern Name', d['name']);
      put('Gender', d['gender']);
      put('Date of Birth', d['date_of_birth']);
      put('Phone Number', d['phone']);
      put('WhatsApp Number', d['whatsapp']);
      put('Email', d['email']);
      put('Address', d['address']);
      put('College Name', d['college']);
      put('Department / Course', d['department']);
      put('Passed Out Year', d['passed_out_year']);
      put('Highest Qualification', d['qualification']);
      put('Internship Domain', d['domain']);
      put('Assigned Mentor', d['mentor']);
      put('Project Name', d['project_name']);
      // joining + duration first; an explicit end date found in the text wins
      put('Joining Date', d['joining_date']);
      put('Internship Duration', d['duration']);
      put('Internship End Date', d['end_date']);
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
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 75,
      maxWidth: 600,
    );
    if (picked != null) {
      photo = await picked.readAsBytes();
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
          for (final name in labels) _field(name),
        ],
      ),
    ),
  );

  Widget _field(String name) {
    final options = switch (name) {
      'Gender' => const [
        'Female',
        'Male',
        'Non-binary',
        'Prefer not to say',
        'Other',
      ],
      'Emergency Contact Relation' => const [
        'Parent',
        'Spouse',
        'Sibling',
        'Child',
        'Other',
      ],
      'Internship Type' => const [
        'Full-time',
        'Part-time',
        'Summer',
        'Winter',
        'Academic',
        'Project-based',
        'Other',
      ],
      'Work Mode' => const ['On-site', 'Remote', 'Hybrid'],
      'Task Status' => const [
        'Not Started',
        'In Progress',
        'Blocked',
        'Completed',
      ],
      'Intern Status' => const [
        'Active',
        'Completed',
        'Discontinued',
        'On Hold',
      ],
      'Certificate Status' => const ['Not Issued', 'Pending', 'Issued'],
      'Full-time Opportunity' => const [
        'Not Evaluated',
        'Under Consideration',
        'Offered',
        'Not Selected',
        'Accepted',
        'Declined',
      ],
      'Performance Rating' => const [
        'Needs Improvement',
        'Satisfactory',
        'Good',
        'Excellent',
      ],
      _ => null,
    };
    if (options != null) {
      final current = options.contains(val(name)) ? val(name) : options.first;
      return dropdownField(
        name,
        current,
        options,
        (value) => setState(() {
          fields[name]!.text = value!;
          if (name == 'Intern Status') status = value;
          if (name == 'Certificate Status') certificate = value;
          if (name == 'Full-time Opportunity') opportunity = value;
          _dirty = true;
        }),
      );
    }
    return textField(
      fields[name]!,
      name,
      autoFilled: isAutoHighlighted(name),
      required: [
        'Intern ID',
        'Intern Name',
        'Phone Number',
        'College Name',
      ].contains(name),
      maxLines: ['Address', 'Mentor Feedback'].contains(name) ? 3 : 1,
      date: isDateLabel(name),
      keyboardType: name == 'Passed Out Year' || name == 'Pincode'
          ? TextInputType.number
          : ['Attendance Percentage', 'Stipend'].contains(name)
          ? const TextInputType.numberWithOptions(decimal: true)
          : [
              'Phone Number',
              'WhatsApp Number',
              'Emergency Contact Phone',
            ].contains(name)
          ? TextInputType.phone
          : name == 'Email'
          ? TextInputType.emailAddress
          : name.endsWith('Link')
          ? TextInputType.url
          : null,
    );
  }

  Widget _draftSwitch(String label) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    value: val(label) == 'true',
    onChanged: (value) => setState(() {
      fields[label]!.text = value.toString();
      saveSessionDraft('intern', fields);
      _dirty = true;
    }),
  );

  Widget _secretAadhaarInput() => TextFormField(
    controller: aadhaarLast4Controller,
    keyboardType: TextInputType.number,
    maxLength: 4,
    decoration: const InputDecoration(
      labelText: 'Aadhaar last 4 digits',
      helperText: 'Do not enter or upload a full Aadhaar number.',
    ),
    onChanged: (_) => setState(() => _dirty = true),
  );

  Widget _reviewLine(String label, String value) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 138,
            child: Text(
              label,
              style: TextStyle(color: context.appPalette.textSecondary),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  Widget _reviewCard(String title, int section, List<Widget> rows) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: sectionTitle(title)),
              TextButton.icon(
                onPressed: () {
                  final index = _visibleSections.indexOf(section);
                  if (index >= 0) {
                    setState(() {
                      _currentStep = index;
                      _reviewing = false;
                    });
                  }
                },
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

  Widget _reviewContent() {
    final titles = groups.keys.toList();
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Card(
          child: ListTile(
            leading: Icon(
              Icons.fact_check_outlined,
              color: context.appPalette.primary,
            ),
            title: Text('Review intern details'),
            subtitle: Text('Edit any section before saving.'),
          ),
        ),
        for (var i = 0; i < titles.length; i++)
          if (i != 6 || ApiService.isAdmin)
            _reviewCard(titles[i], i, [
              for (final name in groups[titles[i]]!)
                _reviewLine(name, val(name)),
              if (i == 6)
                _reviewLine('Aadhaar last 4', aadhaarLast4Controller.text),
              if (i == 5) ...[
                _reviewLine(
                  'Skills',
                  skillNames
                      .asMap()
                      .entries
                      .map(
                        (entry) => entry.value.text.trim().isEmpty
                            ? ''
                            : '${entry.value.text.trim()} (${skillLevels[entry.key]})',
                      )
                      .where((value) => value.isNotEmpty)
                      .join(', '),
                ),
              ],
              if (i == 0) _reviewLine('Photo', photo == null ? '' : 'Selected'),
            ]),
      ],
    );
  }

  Widget _stepContent() {
    switch (_activeSection) {
      case 0:
        return Column(
          children: [
            SmartAutofillCard(kind: 'intern', onResult: applyResume),
            const SizedBox(height: 12),
            LeafCard(
              tint: context.appPalette.primary.withValues(alpha: .14),
              child: Column(
                children: [
                  GestureDetector(
                    onTap: pickPhoto,
                    child: CircleAvatar(
                      radius: 48,
                      backgroundImage: photo == null
                          ? null
                          : MemoryImage(photo!),
                      child: photo == null
                          ? const Icon(Icons.add_a_photo, size: 30)
                          : null,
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
            _formSection('Basic', groups['Basic']!),
          ],
        );
      case 1:
        return _formSection('Contact', groups['Contact']!);
      case 2:
        return _formSection('Emergency', groups['Emergency']!);
      case 3:
        return _formSection('Education', groups['Education']!);
      case 4:
        return _formSection('Internship', groups['Internship']!);
      case 5:
        return Column(
          children: [
            _formSection('Skills and Links', groups['Skills']!),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    sectionTitle('Skills & Proficiency'),
                    for (var i = 0; i < skillNames.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _SkillEditorRow(
                          controller: skillNames[i],
                          level: skillLevels[i],
                          skillLabel: 'Skill Name',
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
                    OutlinedButton.icon(
                      onPressed: addSkill,
                      icon: const Icon(Icons.add),
                      label: const Text('Add Another Skill'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      case 6:
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                sectionTitle('Identity · Admin only'),
                _secretAadhaarInput(),
              ],
            ),
          ),
        );
      case 7:
        return _formSection('Progress', groups['Progress']!);
      case 8:
        return _formSection('Completion', groups['Completion']!);
      case 9:
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                sectionTitle('Documents'),
                _draftSwitch('College NOC Received'),
                _draftSwitch('ID Proof Received'),
                _draftSwitch('NDA Signed'),
              ],
            ),
          ),
        );
      default:
        return const SizedBox.shrink();
    }
  }

  Future<void> saveIntern() async {
    if (saving) return;
    if (!_reviewing) {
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
        return;
      }

      if (_activeSection == 1 &&
          (!isValidPhone(val('Phone Number')) ||
              !isValidPhone(val('WhatsApp Number')) ||
              !isValidEmail(val('Email')) ||
              !isValidPincode(val('Pincode')))) {
        showMsg(context, 'Enter valid phone, email and 6-digit pincode.');
        return;
      }
      if (_activeSection == 2 &&
          !isValidPhone(val('Emergency Contact Phone'))) {
        showMsg(context, 'Enter a valid emergency contact phone.');
        return;
      }
      if (_activeSection == 6 &&
          aadhaarLast4Controller.text.trim().isNotEmpty &&
          !RegExp(r'^\d{4}$').hasMatch(aadhaarLast4Controller.text.trim())) {
        showMsg(context, 'Enter only the last 4 Aadhaar digits.');
        return;
      }
      setState(() {
        if (_currentStep < _visibleSections.length - 1) {
          _currentStep++;
        } else {
          _reviewing = true;
        }
      });
      return;
    }

    final continueAfterDuplicateCheck = await _confirmDuplicates();
    if (!mounted || !continueAfterDuplicateCheck) return;

    final intern = Intern(
      id: val('Intern ID'),
      name: val('Intern Name'),
      phone: val('Phone Number'),
      whatsapp: val('WhatsApp Number'),
      email: val('Email'),
      address: val('Address'),
      college: val('College Name'),
      department: val('Department / Course'),
      passedOut: val('Passed Out Year'),
      qualification: val('Highest Qualification'),
      domain: val('Internship Domain'),
      joiningDate: val('Joining Date'),
      duration: val('Internship Duration'),
      endDate: val('Internship End Date'),
      mentor: val('Assigned Mentor'),
      project: val('Project Name'),
      attendance: val('Attendance Percentage'),
      performance: val('Performance Rating'),
      feedback: val('Mentor Feedback'),
      status: val('Intern Status'),
      certificate: val('Certificate Status'),
      opportunity: val('Full-time Opportunity'),
      photo: photo,
      emergencyContactName: val('Emergency Contact Name'),
      emergencyContactPhone: val('Emergency Contact Phone'),
      registerNumber: val('Register Number'),
      workMode: val('Work Mode'),
      stipend: val('Stipend'),
      profileLink: val('Profile Link'),
      certificateIssueDate: val('Certificate Issue Date'),
      gender: val('Gender'),
      dateOfBirth: val('Date of Birth'),
      city: val('City'),
      state: val('State'),
      pincode: val('Pincode'),
      guardianName: val('Guardian Name'),
      emergencyContactRelation: val('Emergency Contact Relation'),
      cgpa: val('CGPA'),
      internshipType: val('Internship Type'),
      resumeName: val('Resume File Name'),
      githubLink: val('GitHub Link'),
      linkedinLink: val('LinkedIn Link'),
      taskStatus: val('Task Status'),
      collegeNocReceived: val('College NOC Received') == 'true',
      idProofReceived: val('ID Proof Received') == 'true',
      ndaSigned: val('NDA Signed') == 'true',
      skills: [
        for (int i = 0; i < skillNames.length; i++)
          if (skillNames[i].text.trim().isNotEmpty)
            EmployeeSkill(skillNames[i].text.trim(), skillLevels[i]),
      ],
    );

    setState(() => saving = true);
    try {
      final payload = intern.toJson();
      if (ApiService.isAdmin) {
        payload['aadhaar_last4'] = aadhaarLast4Controller.text.trim();
      }
      final json = widget.intern == null
          ? await ApiService.addIntern(payload)
          : await ApiService.updateIntern(widget.intern!.dbId!, payload);
      if (!mounted) return;
      clearSessionDraft('intern');
      _dirty = false;
      final saved = Intern.fromJson(json);
      if (widget.intern != null) {
        saved.attendanceRecords.addAll(widget.intern!.attendanceRecords);
        saved.projectRecords.addAll(widget.intern!.projectRecords);
        saved.feedbackRecords.addAll(widget.intern!.feedbackRecords);
        saved.documents.addAll(widget.intern!.documents);
      }
      Navigator.pop(context, saved);
    } catch (err) {
      if (!mounted) return;
      setState(() => saving = false);
      showMsg(context, err.toString());
    }
  }

  Future<bool> _confirmDuplicates() async {
    final candidatePhones =
        [
              val('Phone Number'),
              val('WhatsApp Number'),
              val('Emergency Contact Phone'),
            ]
            .map((value) => value.replaceAll(RegExp(r'\D'), ''))
            .where((value) => value.isNotEmpty)
            .toSet();
    final email = val('Email').trim().toLowerCase();
    try {
      final records = await ApiService.getInterns();
      var phoneDuplicate = false;
      var emailDuplicate = false;
      for (final raw in records) {
        final data = Map<String, dynamic>.from(raw as Map);
        if (widget.intern?.dbId != null && data['id'] == widget.intern!.dbId) {
          continue;
        }
        final phones =
            [data['phone'], data['whatsapp'], data['emergency_contact_phone']]
                .map((value) => '${value ?? ''}'.replaceAll(RegExp(r'\D'), ''))
                .where((value) => value.isNotEmpty);
        if (phones.any(candidatePhones.contains)) phoneDuplicate = true;
        if (email.isNotEmpty &&
            '${data['email'] ?? ''}'.trim().toLowerCase() == email) {
          emailDuplicate = true;
        }
      }
      if (!mounted) return false;
      if (!phoneDuplicate && !emailDuplicate) return true;
      final labels = [if (phoneDuplicate) 'phone', if (emailDuplicate) 'email'];
      return await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: const Text('Possible duplicate intern'),
              content: Text(
                'Another intern has the same ${labels.join(' or ')}. Continue saving anyway?',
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
          'Could not check duplicates. Check the connection and retry.',
        );
      }
      return false;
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
            title: widget.intern == null ? 'Add Intern' : 'Edit Intern',
          ),
        ),
        bottomNavigationBar: stickySaveBar(
          context,
          saving: saving,
          label: _reviewing
              ? (widget.intern == null ? 'Save intern' : 'Update intern')
              : _currentStep < _visibleSections.length - 1
              ? 'Next'
              : 'Review details',
          onPressed: saveIntern,
        ),
        body: AppBackground(
          child: ValidationShake(
            trigger: _validationAttempt,
            child: Form(
              key: formKey,
              onChanged: () {
                saveSessionDraft('intern', fields);
                setState(() => _dirty = true);
              },
              child: _reviewing
                  ? _reviewContent()
                  : ListView(
                      padding: const EdgeInsets.all(18),
                      children: [
                        StepIndicator(
                          currentStep: _currentStep,
                          count: _visibleSections.length,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Section ${_currentStep + 1} of ${_visibleSections.length}',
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
// INTERN DETAILS
// ==================================================

class InternDetailsPage extends StatefulWidget {
  final Intern intern;
  final VoidCallback? onEdit;
  const InternDetailsPage({super.key, required this.intern, this.onEdit});

  @override
  State<InternDetailsPage> createState() => _InternDetailsPageState();
}

class _InternDetailsPageState extends State<InternDetailsPage> {
  int selectedTab = 0;
  bool _issuingCertificate = false;

  @override
  void initState() {
    super.initState();
    loadRecords();
  }

  Future<void> loadRecords() async {
    if (i.dbId == null) return;
    try {
      final rows = await ApiService.getRecords('intern', i.dbId!);
      if (!mounted) return;
      setState(() {
        i.attendanceRecords.clear();
        i.projectRecords.clear();
        i.feedbackRecords.clear();
        i.documents.clear();
        for (final r in rows) {
          final item = RecordItem.fromJson(r as Map<String, dynamic>);
          switch (r['category']) {
            case 'attendanceRecords':
              i.attendanceRecords.add(item);
            case 'projectRecords':
              i.projectRecords.add(item);
            case 'feedbackRecords':
              i.feedbackRecords.add(item);
            case 'documents':
              i.documents.add(item);
          }
        }
      });
    } catch (err) {
      if (mounted) {
        showMsg(context, 'Could not load intern details. Try again.');
      }
    }
  }

  final tabs = [
    'Overview',
    'Attendance',
    'Skills',
    'Projects',
    'Performance',
    'Certificate',
    'Documents',
  ];

  Intern get i => widget.intern;

  Future<void> issueAndShareCertificate() async {
    final id = i.dbId;
    if (id == null || _issuingCertificate) return;
    final issueDate = i.certificateIssueDate.trim().isEmpty
        ? todayIso()
        : i.certificateIssueDate;
    setState(() => _issuingCertificate = true);
    try {
      await ApiService.patchObjectData('interns', id, {
        'certificate_status': 'Issued',
        'certificate_issue_date': issueDate,
      });
      i.certificate = 'Issued';
      i.certificateIssueDate = issueDate;
      if (!mounted) return;
      setState(() => _issuingCertificate = false);
      await shareInternCertificate(
        context,
        internName: i.name,
        internCode: i.id,
        domain: i.domain,
        college: i.college,
        registerNumber: i.registerNumber,
        project: i.project,
        joiningDate: i.joiningDate,
        endDate: i.endDate,
        issueDate: issueDate,
      );
    } catch (error) {
      if (mounted) {
        setState(() => _issuingCertificate = false);
        showMsg(context, error.toString());
      }
    }
  }

  void addRecord(String category, String title, List<RecordItem> records) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          maxLines: 3,
          decoration: const InputDecoration(hintText: 'Enter details'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final text = controller.text.trim();
              Navigator.pop(d);
              if (text.isEmpty || i.dbId == null) return;
              try {
                final row = await ApiService.addRecord(
                  'intern',
                  i.dbId!,
                  category,
                  text,
                );
                if (mounted) {
                  setState(() => records.add(RecordItem.fromJson(row)));
                  showSuccessMsg(context, 'Record saved.');
                }
              } catch (err) {
                if (mounted) {
                  showMsg(context, 'Could not save this record. Try again.');
                }
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _saveAttendanceEntry(
    Map<String, dynamic> entry, {
    int? recordId,
  }) async {
    if (i.dbId == null) return;
    try {
      final row = recordId == null
          ? await ApiService.addRecord(
              'intern',
              i.dbId!,
              'attendanceRecords',
              jsonEncode(entry),
            )
          : await ApiService.updateRecordText(recordId, jsonEncode(entry));
      if (!mounted) return;
      setState(() {
        final updated = RecordItem.fromJson(row);
        if (recordId == null) {
          i.attendanceRecords.add(updated);
        } else {
          final index = i.attendanceRecords.indexWhere(
            (record) => record.id == recordId,
          );
          if (index >= 0) i.attendanceRecords[index] = updated;
        }
      });
      showSuccessMsg(
        context,
        recordId == null
            ? 'Attendance and leave record saved.'
            : 'Record updated.',
      );
    } catch (error) {
      if (mounted) showMsg(context, error.toString());
    }
  }

  Future<void> addAttendanceEntry() async {
    final date = TextEditingController(text: todayIso());
    final note = TextEditingController();
    var attendanceStatus = 'Present';
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Mark attendance'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                textField(date, 'Date', date: true, required: true),
                dropdownField(
                  'Attendance status',
                  attendanceStatus,
                  const ['Present', 'Absent', 'Late', 'Half Day'],
                  (value) => setDialogState(() => attendanceStatus = value!),
                ),
                TextField(
                  controller: note,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    final dateValue = date.text.trim();
    final noteValue = note.text.trim();
    date.dispose();
    note.dispose();
    if (submitted != true || !mounted) return;
    if (DateTime.tryParse(dateValue) == null) {
      showMsg(context, 'Choose a valid attendance date.');
      return;
    }
    await _saveAttendanceEntry({
      'record_type': 'attendance',
      'date': dateValue,
      'status': attendanceStatus,
      'note': noteValue,
    });
  }

  Future<void> addLeaveRequest() async {
    final start = TextEditingController(text: todayIso());
    final end = TextEditingController(text: todayIso());
    final reason = TextEditingController();
    var leaveType = 'Casual';
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Request leave'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                dropdownField(
                  'Leave type',
                  leaveType,
                  const ['Casual', 'Sick', 'Personal', 'Unpaid', 'Other'],
                  (value) => setDialogState(() => leaveType = value!),
                ),
                textField(start, 'Start date', date: true, required: true),
                textField(end, 'End date', date: true, required: true),
                TextField(
                  controller: reason,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Reason'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Submit request'),
            ),
          ],
        ),
      ),
    );
    final startValue = start.text.trim();
    final endValue = end.text.trim();
    final reasonValue = reason.text.trim();
    start.dispose();
    end.dispose();
    reason.dispose();
    if (submitted != true || !mounted) return;
    final startDate = DateTime.tryParse(startValue);
    final endDate = DateTime.tryParse(endValue);
    if (startDate == null || endDate == null || endDate.isBefore(startDate)) {
      showMsg(context, 'Choose a valid leave date range.');
      return;
    }
    if (reasonValue.isEmpty) {
      showMsg(context, 'Enter a reason for the leave request.');
      return;
    }
    await _saveAttendanceEntry({
      'record_type': 'leave',
      'leave_type': leaveType,
      'start_date': startValue,
      'end_date': endValue,
      'note': reasonValue,
    });
  }

  Future<void> editAttendanceEntry(RecordItem record) async {
    final data = _structuredAttendance(record);
    if (data == null) return;
    final isLeave = data['record_type'] == 'leave';
    final date = TextEditingController(text: data['date']?.toString() ?? '');
    final start = TextEditingController(
      text: data['start_date']?.toString() ?? '',
    );
    final end = TextEditingController(text: data['end_date']?.toString() ?? '');
    final note = TextEditingController(text: data['note']?.toString() ?? '');
    var attendanceStatus = data['status']?.toString() ?? 'Present';
    var leaveType = data['leave_type']?.toString() ?? 'Casual';
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(isLeave ? 'Edit leave request' : 'Edit attendance'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children:
                  isLeave
                        ? [
                            dropdownField(
                              'Leave type',
                              leaveType,
                              const [
                                'Casual',
                                'Sick',
                                'Personal',
                                'Unpaid',
                                'Other',
                              ],
                              (value) =>
                                  setDialogState(() => leaveType = value!),
                            ),
                            textField(
                              start,
                              'Start date',
                              date: true,
                              required: true,
                            ),
                            textField(
                              end,
                              'End date',
                              date: true,
                              required: true,
                            ),
                          ]
                        : [
                            textField(date, 'Date', date: true, required: true),
                            dropdownField(
                              'Attendance status',
                              attendanceStatus,
                              const ['Present', 'Absent', 'Late', 'Half Day'],
                              (value) => setDialogState(
                                () => attendanceStatus = value!,
                              ),
                            ),
                          ]
                    ..add(
                      TextField(
                        controller: note,
                        maxLines: 3,
                        decoration: InputDecoration(
                          labelText: isLeave ? 'Reason' : 'Note (optional)',
                        ),
                      ),
                    ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    final dateValue = date.text.trim();
    final startValue = start.text.trim();
    final endValue = end.text.trim();
    final noteValue = note.text.trim();
    date.dispose();
    start.dispose();
    end.dispose();
    note.dispose();
    if (submitted != true || !mounted) return;
    if (isLeave) {
      final startDate = DateTime.tryParse(startValue);
      final endDate = DateTime.tryParse(endValue);
      if (startDate == null || endDate == null || endDate.isBefore(startDate)) {
        showMsg(context, 'Choose a valid leave date range.');
        return;
      }
      if (noteValue.isEmpty) {
        showMsg(context, 'Enter a reason for the leave request.');
        return;
      }
      await _saveAttendanceEntry({
        'record_type': 'leave',
        'leave_type': leaveType,
        'start_date': startValue,
        'end_date': endValue,
        'note': noteValue,
      }, recordId: record.id);
    } else {
      if (DateTime.tryParse(dateValue) == null) {
        showMsg(context, 'Choose a valid attendance date.');
        return;
      }
      await _saveAttendanceEntry({
        'record_type': 'attendance',
        'date': dateValue,
        'status': attendanceStatus,
        'note': noteValue,
      }, recordId: record.id);
    }
  }

  Map<String, dynamic>? _structuredAttendance(RecordItem record) {
    try {
      final value = jsonDecode(record.text);
      if (value is Map &&
          (value['record_type'] == 'attendance' ||
              value['record_type'] == 'leave')) {
        return Map<String, dynamic>.from(value);
      }
    } catch (_) {}
    return null;
  }

  Widget _attendanceStat(String label, String value, Color color) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        value,
        style: TextStyle(
          color: color,
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 3),
      Text(label, style: const TextStyle(fontSize: 11)),
    ],
  );

  Widget attendanceContent() {
    final entries = i.attendanceRecords
        .map((record) => _structuredAttendance(record))
        .whereType<Map<String, dynamic>>()
        .toList();
    final present = entries
        .where((entry) => entry['status'] == 'Present')
        .length;
    final absent = entries.where((entry) => entry['status'] == 'Absent').length;
    final leaveCount = entries
        .where((entry) => entry['record_type'] == 'leave')
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RichCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: _attendanceStat(
                  'Present',
                  '$present',
                  context.appPalette.success,
                ),
              ),
              Expanded(
                child: _attendanceStat(
                  'Absent',
                  '$absent',
                  context.appPalette.danger,
                ),
              ),
              Expanded(
                child: _attendanceStat(
                  'Leave requests',
                  '$leaveCount',
                  context.appPalette.warning,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: addAttendanceEntry,
                icon: const Icon(Icons.fact_check_outlined),
                label: const Text('Mark attendance'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: addLeaveRequest,
                icon: const Icon(Icons.event_busy_outlined),
                label: const Text('Request leave'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        sectionTitle('Attendance & Leave History'),
        if (i.attendanceRecords.isEmpty)
          const AppEmpty(
            icon: Icons.event_note_outlined,
            title: 'No attendance records',
            subtitle: 'Mark attendance or submit a leave request to begin.',
          )
        else
          ...i.attendanceRecords.reversed.map((record) {
            final data = _structuredAttendance(record);
            final isLeave = data?['record_type'] == 'leave';
            final title = data == null
                ? record.text
                : isLeave
                ? '${data['leave_type']} leave · ${data['status']}'
                : '${data['status']} · ${data['date']}';
            final subtitle = data == null
                ? ''
                : isLeave
                ? '${data['start_date']} to ${data['end_date']}\n${data['note']}'
                : (data['note']?.toString() ?? '');
            return Card(
              child: ListTile(
                leading: Icon(
                  isLeave
                      ? Icons.event_busy_outlined
                      : Icons.fact_check_outlined,
                  color: isLeave
                      ? context.appPalette.warning
                      : context.appPalette.primary,
                ),
                title: Text(title),
                subtitle: subtitle.isEmpty ? null : Text(subtitle),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Edit record',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: data == null
                          ? null
                          : () => editAttendanceEntry(record),
                    ),
                    IconButton(
                      tooltip: 'Delete record',
                      icon: Icon(
                        Icons.delete_outline,
                        color: context.appPalette.danger,
                      ),
                      onPressed: () => removeRecord(
                        i.attendanceRecords,
                        i.attendanceRecords.indexOf(record),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Future<void> removeRecord(List<RecordItem> records, int index) async {
    try {
      await ApiService.deleteRecord(records[index].id);
      if (mounted) {
        setState(() => records.removeAt(index));
        showSuccessMsg(context, 'Record deleted.');
      }
    } catch (err) {
      if (mounted) showMsg(context, 'Could not delete this record. Try again.');
    }
  }

  Widget infoCard(String title, List<MapEntry<String, String>> entries) {
    final visibleEntries = entries
        .where((entry) => entry.value.trim().isNotEmpty)
        .toList();
    if (visibleEntries.isEmpty) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            sectionTitle(title),
            ...visibleEntries.map(
              (e) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    Expanded(
                      flex: 4,
                      child: Text(
                        e.key,
                        style: TextStyle(
                          color: context.appPalette.textSecondary,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 5,
                      child: Text(
                        e.value,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget recordList(String title, String category, List<RecordItem> records) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: sectionTitle(title)),
            FilledButton.icon(
              onPressed: () => addRecord(category, 'Add $title', records),
              icon: const Icon(Icons.add),
              label: const Text('Add'),
            ),
          ],
        ),
        if (records.isEmpty)
          const AppEmpty(
            icon: Icons.folder_open,
            title: 'No Records Yet',
            subtitle: 'Click Add to create a record.',
          )
        else
          ...List.generate(records.length, (index) {
            return Card(
              child: ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(records[index].text),
                trailing: IconButton(
                  icon: Icon(
                    Icons.delete_outline,
                    color: context.appPalette.danger,
                  ),
                  onPressed: () => removeRecord(records, index),
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget content() {
    switch (selectedTab) {
      case 0:
        return Column(
          children: [
            infoCard('Basic', [
              MapEntry('Intern ID', i.id),
              MapEntry('Name', i.name),
              MapEntry('Gender', i.gender),
              MapEntry('Date of Birth', i.dateOfBirth),
            ]),
            infoCard('Contact', [
              MapEntry('Phone', i.phone),
              MapEntry('WhatsApp', i.whatsapp),
              MapEntry('Email', i.email),
              MapEntry('Address', i.address),
              MapEntry('City', i.city),
              MapEntry('State', i.state),
              MapEntry('Pincode', i.pincode),
            ]),
            infoCard('Emergency', [
              MapEntry('Father / Guardian', i.guardianName),
              MapEntry('Emergency Contact', i.emergencyContactName),
              MapEntry('Relationship', i.emergencyContactRelation),
              MapEntry('Emergency Phone', i.emergencyContactPhone),
            ]),
            infoCard('Education', [
              MapEntry('College', i.college),
              MapEntry('Department', i.department),
              MapEntry('Passed Out', i.passedOut),
              MapEntry('Qualification', i.qualification),
              MapEntry('Register Number', i.registerNumber),
              MapEntry('CGPA', i.cgpa),
            ]),
            infoCard('Internship Information', [
              MapEntry('Domain', i.domain),
              MapEntry('Type', i.internshipType),
              MapEntry('Work Mode', i.workMode),
              MapEntry('Joining Date', i.joiningDate),
              MapEntry('Duration', i.duration),
              MapEntry('End Date', i.endDate),
              MapEntry('Mentor', i.mentor),
              MapEntry('Project', i.project),
              MapEntry('Stipend', i.stipend),
            ]),
            infoCard('Skills and Links', [
              MapEntry('Resume', i.resumeName),
              MapEntry('GitHub', i.githubLink),
              MapEntry('LinkedIn', i.linkedinLink),
              MapEntry('Profile', i.profileLink),
            ]),
            if (i.aadhaarLast4.isNotEmpty)
              infoCard('Identity · Admin only', [
                MapEntry('Aadhaar last 4', i.aadhaarLast4),
              ]),
          ],
        );

      case 1:
        return attendanceContent();

      case 2:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            sectionTitle('Skills & Proficiency'),
            if (i.skills.isEmpty)
              const Text('No skills added.')
            else
              ...i.skills.map(
                (s) => Card(
                  child: ListTile(
                    leading: const Icon(Icons.code, color: primary),
                    title: Text(s.name),
                    trailing: Chip(label: Text(s.level)),
                  ),
                ),
              ),
          ],
        );

      case 3:
        return recordList(
          'Project Records',
          'projectRecords',
          i.projectRecords,
        );

      case 4:
        return Column(
          children: [
            infoCard('Performance Summary', [
              MapEntry('Attendance', i.attendance),
              MapEntry('Task Status', i.taskStatus),
              MapEntry('Performance Rating', i.performance),
              MapEntry('Mentor Feedback', i.feedback),
              MapEntry('Intern Status', i.status),
            ]),
            recordList(
              'Feedback History',
              'feedbackRecords',
              i.feedbackRecords,
            ),
          ],
        );

      case 5:
        return Column(
          children: [
            infoCard('Certificate & Career Status', [
              MapEntry('Certificate Status', i.certificate),
              MapEntry('Full-time Opportunity', i.opportunity),
              MapEntry('Certificate Issue Date', i.certificateIssueDate),
            ]),
            Card(
              margin: const EdgeInsets.only(top: 12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _issuingCertificate
                        ? null
                        : issueAndShareCertificate,
                    icon: _issuingCertificate
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.workspace_premium_outlined),
                    label: Text(
                      _issuingCertificate
                          ? 'Preparing certificate'
                          : i.certificate.toLowerCase() == 'issued'
                          ? 'Share Certificate PDF'
                          : 'Issue & Share Certificate',
                    ),
                  ),
                ),
              ),
            ),
          ],
        );

      default:
        return Column(
          children: [
            infoCard('Documents', [
              MapEntry(
                'College NOC',
                i.collegeNocReceived == null
                    ? ''
                    : (i.collegeNocReceived! ? 'Received' : 'Not received'),
              ),
              MapEntry(
                'ID Proof',
                i.idProofReceived == null
                    ? ''
                    : (i.idProofReceived! ? 'Received' : 'Not received'),
              ),
              MapEntry(
                'NDA',
                i.ndaSigned == null
                    ? ''
                    : (i.ndaSigned! ? 'Signed' : 'Not signed'),
              ),
            ]),
            recordList('Intern Documents', 'documents', i.documents),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) => ProfileDetailScaffold(
    title: i.name,
    subtitle: '${i.id} · ${i.domain}',
    avatar: Hero(
      tag: 'intern-photo-${i.dbId ?? i.id}',
      child: CircleAvatar(
        radius: 28,
        backgroundColor: context.appPalette.primary.withValues(alpha: .14),
        backgroundImage: i.photo == null ? null : MemoryImage(i.photo!),
        child: i.photo == null
            ? Text(
                initialsFor(i.name),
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
        Align(
          alignment: Alignment.centerLeft,
          child: ContactActions(
            phone: i.phone,
            email: i.email,
            whatsapp: i.whatsapp,
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: List.generate(
              tabs.length,
              (index) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(
                  label: Text(tabs[index]),
                  selected: selectedTab == index,
                  onSelected: (_) => setState(() => selectedTab = index),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.x3),
        content(),
      ],
    ),
    secondaryLabel: i.whatsapp.trim().isNotEmpty ? 'WhatsApp' : 'Call',
    secondaryIcon: i.whatsapp.trim().isNotEmpty
        ? Icons.chat_outlined
        : Icons.call_outlined,
    onSecondary: i.whatsapp.trim().isEmpty && i.phone.trim().isEmpty
        ? null
        : () => openContact(
            context,
            i.whatsapp.trim().isNotEmpty
                ? Uri.parse(
                    'https://wa.me/${i.whatsapp.replaceAll(RegExp(r"[^0-9+]"), "")}',
                  )
                : Uri(scheme: 'tel', path: i.phone),
          ),
    primaryLabel: 'Edit',
    primaryIcon: Icons.edit_outlined,
    onPrimary:
        widget.onEdit ??
        () => Navigator.of(
          context,
        ).push(sharedAxisRoute(InternFormPage(intern: i))),
  );
}

// ==================================================

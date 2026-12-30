part of '../main.dart';

// JSON / FORM HELPERS
// ==================================================

String _s(dynamic v) => v == null ? '' : v.toString();

/// Empty text -> null so the server stores NULL for dates / numbers.
String? _n(String v) => v.trim().isEmpty ? null : v.trim();

int? _int(String v) {
  final digits = v.replaceAll(RegExp(r'[^0-9]'), '');
  return digits.isEmpty ? null : int.tryParse(digits);
}

Uint8List? _photoFrom(dynamic v) {
  final text = _s(v);
  if (text.isEmpty) return null;
  try {
    return base64Decode(text);
  } catch (_) {
    return null;
  }
}

String? _photoTo(Uint8List? bytes) =>
    bytes == null ? null : base64Encode(bytes);

List<EmployeeSkill> _skillsFrom(dynamic v) {
  if (v is! List) return [];
  return [
    for (final e in v)
      if (e is Map)
        EmployeeSkill(
          _s(e['name']),
          _s(e['level']).isEmpty ? 'Medium' : _s(e['level']),
        ),
  ];
}

List<Map<String, String>> _skillsTo(List<EmployeeSkill> list) => [
  for (final k in list) {'name': k.name, 'level': k.level},
];

bool isDateLabel(String label) => label.contains('Date');

bool isValidPhone(String value) {
  final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
  return digits.isEmpty || digits.length >= 10 && digits.length <= 15;
}

bool isValidEmail(String value) =>
    value.trim().isEmpty ||
    RegExp(r'^[\w.+-]+@[\w-]+(?:\.[\w-]+)+$').hasMatch(value.trim());

bool isValidPincode(String value) =>
    value.trim().isEmpty || RegExp(r'^\d{6}$').hasMatch(value.trim());

bool isValidGst(String value) =>
    value.trim().isEmpty ||
    RegExp(
      r'^\d{2}[A-Z]{5}\d{4}[A-Z][1-9A-Z]Z[0-9A-Z]$',
    ).hasMatch(value.trim().toUpperCase());

String _csvCell(String value) => '"${value.replaceAll('"', '""')}"';

List<int> _pdfBytes(String title, List<List<String>> rows) {
  final lines = <String>[
    title,
    'Generated ${DateTime.now().toIso8601String()}',
  ];
  for (final row in rows) {
    final plain = row
        .join(' | ')
        .runes
        .map(
          (rune) => rune >= 32 && rune <= 126 ? String.fromCharCode(rune) : '?',
        )
        .join();
    if (plain.isEmpty) {
      lines.add('');
      continue;
    }
    for (var start = 0; start < plain.length; start += 92) {
      lines.add(plain.substring(start, (start + 92).clamp(0, plain.length)));
    }
  }
  const linesPerPage = 52;
  final pages = <List<String>>[];
  for (var start = 0; start < lines.length; start += linesPerPage) {
    pages.add(
      lines.sublist(start, (start + linesPerPage).clamp(0, lines.length)),
    );
  }
  final objects = <String>[
    '<< /Type /Catalog /Pages 2 0 R >>',
    '',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
  ];
  final pageRefs = <String>[];
  for (var i = 0; i < pages.length; i++) {
    final pageId = 4 + i * 2;
    final contentId = pageId + 1;
    pageRefs.add('$pageId 0 R');
    final content = StringBuffer('BT /F1 10 Tf 45 800 Td 14 TL\n');
    for (final line in pages[i]) {
      final escaped = line
          .replaceAll('\\', '\\\\')
          .replaceAll('(', '\\(')
          .replaceAll(')', '\\)');
      content.writeln('($escaped) Tj T*');
    }
    content.write('ET');
    final stream = content.toString();
    objects.add(
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] '
      '/Resources << /Font << /F1 3 0 R >> >> /Contents $contentId 0 R >>',
    );
    objects.add('<< /Length ${stream.length} >>\nstream\n$stream\nendstream');
  }
  objects[1] =
      '<< /Type /Pages /Kids [${pageRefs.join(' ')}] /Count ${pages.length} >>';
  final output = StringBuffer('%PDF-1.4\n');
  final offsets = <int>[0];
  for (var i = 0; i < objects.length; i++) {
    offsets.add(output.length);
    output.write('${i + 1} 0 obj\n${objects[i]}\nendobj\n');
  }
  final xrefOffset = output.length;
  output.write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n');
  for (final offset in offsets.skip(1)) {
    output.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
  }
  output.write(
    'trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\n'
    'startxref\n$xrefOffset\n%%EOF',
  );
  return latin1.encode(output.toString());
}

Widget exportToolbar(
  BuildContext context, {
  required String title,
  required String fileStem,
  required List<List<String>> rows,
}) => Card(
  margin: const EdgeInsets.only(bottom: 12),
  child: Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            'Export ${rows.length - 1} matching records',
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ),
        IconButton(
          tooltip: 'Share CSV',
          onPressed: rows.length <= 1
              ? null
              : () async {
                  final csv =
                      '\uFEFF${rows.map((row) => row.map(_csvCell).join(',')).join('\r\n')}';
                  try {
                    await SharePlus.instance.share(
                      ShareParams(
                        subject: '$title CSV export',
                        files: [
                          XFile.fromData(
                            Uint8List.fromList(utf8.encode(csv)),
                            mimeType: 'text/csv',
                            name: '$fileStem.csv',
                          ),
                        ],
                      ),
                    );
                  } catch (error) {
                    if (context.mounted) {
                      showMsg(context, 'Could not export CSV: $error');
                    }
                  }
                },
          icon: const Icon(Icons.table_view_outlined),
        ),
        IconButton(
          tooltip: 'Share PDF',
          onPressed: rows.length <= 1
              ? null
              : () async {
                  try {
                    await SharePlus.instance.share(
                      ShareParams(
                        subject: '$title PDF export',
                        files: [
                          XFile.fromData(
                            Uint8List.fromList(_pdfBytes(title, rows)),
                            mimeType: 'application/pdf',
                            name: '$fileStem.pdf',
                          ),
                        ],
                      ),
                    );
                  } catch (error) {
                    if (context.mounted) {
                      showMsg(context, 'Could not export PDF: $error');
                    }
                  }
                },
          icon: const Icon(Icons.picture_as_pdf_outlined),
        ),
      ],
    ),
  ),
);

List<int> internCertificatePdfBytes({
  required String internName,
  required String domain,
  required String college,
  required String registerNumber,
  required String project,
  required String joiningDate,
  required String endDate,
  required String issueDate,
}) {
  String safe(String value) => String.fromCharCodes(
    value.runes.map((rune) => rune >= 32 && rune <= 126 ? rune : 63),
  );
  String text(String font, int size, int x, int y, String value) {
    final escaped = safe(
      value,
    ).replaceAll('\\', '\\\\').replaceAll('(', '\\(').replaceAll(')', '\\)');
    return 'BT /$font $size Tf $x $y Td ($escaped) Tj ET\n';
  }

  final name = safe(internName);
  final nameX = ((842 - name.length * 14).clamp(50, 792) / 2).round();
  final content = StringBuffer()
    ..write('q 3 w 28 28 786 539 re S Q\n')
    ..write('q 1 w 40 40 762 515 re S Q\n')
    ..write(text('F2', 18, 334, 500, 'iLOGIC TECH'))
    ..write(text('F2', 28, 190, 440, 'CERTIFICATE OF INTERNSHIP'))
    ..write(text('F1', 13, 315, 395, 'This is to certify that'))
    ..write(text('F2', 25, nameX, 350, name))
    ..write('q 1 w 160 340 m 682 340 l S Q\n')
    ..write(
      text('F1', 13, 210, 305, 'has successfully completed an internship in'),
    )
    ..write(
      text(
        'F2',
        19,
        250,
        270,
        safe(domain.isEmpty ? 'Internship Program' : domain),
      ),
    )
    ..write(
      text(
        'F1',
        12,
        100,
        215,
        'College: ${safe(college.isEmpty ? 'Not provided' : college)}',
      ),
    )
    ..write(
      text(
        'F1',
        12,
        450,
        215,
        'Register number: ${safe(registerNumber.isEmpty ? 'Not provided' : registerNumber)}',
      ),
    )
    ..write(
      text(
        'F1',
        12,
        100,
        185,
        'Project: ${safe(project.isEmpty ? 'Not provided' : project)}',
      ),
    )
    ..write(
      text(
        'F1',
        12,
        450,
        185,
        'Period: ${safe(joiningDate)} to ${safe(endDate)}',
      ),
    )
    ..write(text('F1', 12, 100, 120, 'Issue date: ${safe(issueDate)}'))
    ..write(text('F1', 12, 570, 95, 'iLOGIC TECH'))
    ..write('q 1 w 550 125 m 720 125 l S Q\n');

  final stream = content.toString();
  final objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [5 0 R] /Count 1 >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 842 595] '
        '/Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> /Contents 6 0 R >>',
    '<< /Length ${stream.length} >>\nstream\n$stream\nendstream',
  ];
  final output = StringBuffer('%PDF-1.4\n');
  final offsets = <int>[0];
  for (var index = 0; index < objects.length; index++) {
    offsets.add(output.length);
    output.write('${index + 1} 0 obj\n${objects[index]}\nendobj\n');
  }
  final xrefOffset = output.length;
  output.write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n');
  for (final offset in offsets.skip(1)) {
    output.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
  }
  output.write(
    'trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\n'
    'startxref\n$xrefOffset\n%%EOF',
  );
  return latin1.encode(output.toString());
}

Future<void> shareInternCertificate(
  BuildContext context, {
  required String internName,
  required String internCode,
  required String domain,
  required String college,
  required String registerNumber,
  required String project,
  required String joiningDate,
  required String endDate,
  required String issueDate,
}) async {
  final code = internCode.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
  try {
    await SharePlus.instance.share(
      ShareParams(
        subject: 'Internship certificate - $internName',
        files: [
          XFile.fromData(
            Uint8List.fromList(
              internCertificatePdfBytes(
                internName: internName,
                domain: domain,
                college: college,
                registerNumber: registerNumber,
                project: project,
                joiningDate: joiningDate,
                endDate: endDate,
                issueDate: issueDate,
              ),
            ),
            mimeType: 'application/pdf',
            name: 'intern_certificate_$code.pdf',
          ),
        ],
      ),
    );
  } catch (error) {
    if (context.mounted) {
      showMsg(context, 'Could not share certificate: $error');
    }
  }
}

final Map<String, Map<String, String>> sessionFormDrafts = {};

void restoreSessionDraft(
  String formType,
  Map<String, TextEditingController> fields,
) {
  final draft = sessionFormDrafts[formType];
  if (draft == null) return;
  for (final entry in draft.entries) {
    if (fields.containsKey(entry.key)) {
      fields[entry.key]!.text = entry.value;
    }
  }
}

void saveSessionDraft(
  String formType,
  Map<String, TextEditingController> fields,
) {
  sessionFormDrafts[formType] = {
    for (final entry in fields.entries) entry.key: entry.value.text,
  };
}

void clearSessionDraft(String formType) {
  sessionFormDrafts.remove(formType);
}

void showMsg(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: context.appPalette.danger,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: context.appPalette.danger.withValues(alpha: .18),
          ),
        ),
        content: Row(
          children: [
            const Icon(Icons.error_outline, color: AppColors.surface),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(color: AppColors.surface),
              ),
            ),
          ],
        ),
      ),
    );
}

void showSuccessMsg(
  BuildContext context,
  String message, {
  bool haptic = true,
}) {
  if (haptic) HapticFeedback.lightImpact();
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: context.appPalette.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: context.appPalette.success.withValues(alpha: .18),
          ),
        ),
        content: Row(
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: .65, end: 1),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 250),
              curve: Curves.easeOut,
              builder: (context, scale, child) =>
                  Transform.scale(scale: scale, child: child),
              child: const Icon(
                Icons.check_circle_outline,
                color: AppColors.surface,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(color: AppColors.surface),
              ),
            ),
          ],
        ),
      ),
    );
}

Future<bool> confirmDelete(BuildContext context, String name) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: d.appPalette.glassBorder),
      ),
      title: const Text('Delete record?'),
      content: Text('"$name" will be permanently deleted.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: d.appPalette.danger),
          onPressed: () => Navigator.pop(d, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return ok ?? false;
}

Future<bool> confirmDiscardChanges(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: dialogContext.appPalette.glassBorder),
        ),
        title: const Text('Discard changes?'),
        content: const Text('Your unsaved changes will be lost.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    ) ??
    false;

Future<void> openContact(BuildContext context, Uri uri) async {
  try {
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      showMsg(context, 'Could not open this contact action.');
    }
  } catch (_) {
    if (context.mounted) {
      showMsg(context, 'Could not open this contact action.');
    }
  }
}

class ContactActions extends StatelessWidget {
  final String phone;
  final String email;
  final String whatsapp;
  const ContactActions({
    super.key,
    this.phone = '',
    this.email = '',
    this.whatsapp = '',
  });

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      if (phone.trim().isNotEmpty)
        IconButton.filledTonal(
          tooltip: 'Call',
          onPressed: () =>
              openContact(context, Uri(scheme: 'tel', path: phone)),
          icon: const Icon(Icons.call_outlined),
        ),
      if (whatsapp.trim().isNotEmpty)
        IconButton.filledTonal(
          tooltip: 'WhatsApp',
          onPressed: () => openContact(
            context,
            Uri.parse(
              'https://wa.me/${whatsapp.replaceAll(RegExp(r'[^0-9+]'), '')}',
            ),
          ),
          icon: const Icon(Icons.chat_outlined),
        ),
      if (email.trim().isNotEmpty)
        IconButton.filledTonal(
          tooltip: 'Email',
          onPressed: () =>
              openContact(context, Uri(scheme: 'mailto', path: email)),
          icon: const Icon(Icons.email_outlined),
        ),
    ],
  );
}

Widget stickySaveBar(
  BuildContext context, {
  required bool saving,
  required String label,
  required VoidCallback onPressed,
}) => SafeArea(
  top: false,
  child: Container(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
    decoration: BoxDecoration(
      color: context.appPalette.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      border: Border(top: BorderSide(color: context.appPalette.glassBorder)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x1A0049E6),
          blurRadius: 18,
          offset: Offset(0, -5),
        ),
      ],
    ),
    child: SizedBox(
      height: 48,
      width: double.infinity,
      child: TapScale(
        child: RichGradientButton(
          label: label,
          icon: Icons.check_rounded,
          busy: saving,
          onPressed: saving ? null : onPressed,
        ),
      ),
    ),
  ),
);

Future<void> pickDateInto(BuildContext context, TextEditingController c) async {
  final initial = DateTime.tryParse(c.text) ?? DateTime.now();
  final d = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(1950),
    lastDate: DateTime(2100),
  );
  if (d != null) {
    c.text =
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }
}

Future<void> openWhatsApp(
  BuildContext context,
  Map<String, dynamic> alert,
) async {
  final number = _s(alert['whatsapp_number']);
  final company = _s(alert['company_name']);
  final message = _s(alert['message']);
  if (number.isEmpty) {
    showMsg(context, 'No WhatsApp / phone number saved for $company');
    return;
  }
  final shouldOpen = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.x4,
          AppSpacing.x2,
          AppSpacing.x4,
          AppSpacing.x4 + MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'WhatsApp reminder preview',
              style: Theme.of(sheetContext).textTheme.titleLarge,
            ),
            const SizedBox(height: AppSpacing.x2),
            Text('$company · $number'),
            const SizedBox(height: AppSpacing.x3),
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxHeight: 240),
              padding: const EdgeInsets.all(AppSpacing.x4),
              decoration: BoxDecoration(
                color: sheetContext.appPalette.background,
                borderRadius: BorderRadius.circular(AppRadius.small),
                border: Border.all(color: sheetContext.appPalette.glassBorder),
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  message.isEmpty
                      ? 'No message preview is available.'
                      : message,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.x4),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(sheetContext, false),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: AppSpacing.x2),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => Navigator.pop(sheetContext, true),
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Open WhatsApp'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  if (shouldOpen != true || !context.mounted) return;
  final uri = Uri.parse(
    'https://wa.me/$number?text=${Uri.encodeComponent(message)}',
  );
  try {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) showMsg(context, 'Could not open WhatsApp');
  } catch (_) {
    if (context.mounted) showMsg(context, 'Could not open WhatsApp');
  }
}

// ==================================================
// COMMON HELPERS
// ==================================================

// ==================================================
// EDIT / DELETE MENU (list cards open details when tapped)
// ==================================================

enum _RecordMenuAction { edit, delete }

class RecordOverflowMenu extends StatelessWidget {
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const RecordOverflowMenu({
    super.key,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<_RecordMenuAction>(
      tooltip: 'More actions',
      onSelected: (action) {
        switch (action) {
          case _RecordMenuAction.edit:
            onEdit();
          case _RecordMenuAction.delete:
            onDelete();
        }
      },
      itemBuilder: (context) => [
        const PopupMenuItem(
          value: _RecordMenuAction.edit,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.edit_outlined),
            title: Text('Edit'),
          ),
        ),
        PopupMenuItem(
          value: _RecordMenuAction.delete,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.delete_outline,
              color: context.appPalette.danger,
            ),
            title: Text('Delete'),
          ),
        ),
      ],
      child: const SizedBox(
        width: 48,
        height: 48,
        child: Icon(Icons.more_vert),
      ),
    );
  }
}

enum _GridRecordAction { preview, call, whatsapp, edit, delete }

Future<void> showGridRecordActions(
  BuildContext context, {
  required String phone,
  String whatsapp = '',
  required String previewTitle,
  required String previewDetails,
  required VoidCallback onEdit,
  required VoidCallback onDelete,
}) async {
  final action = await showModalBottomSheet<_GridRecordAction>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.visibility_outlined),
            title: const Text('Preview details'),
            onTap: () => Navigator.pop(sheetContext, _GridRecordAction.preview),
          ),
          if (phone.trim().isNotEmpty)
            ListTile(
              leading: const Icon(Icons.call_outlined),
              title: const Text('Call'),
              onTap: () => Navigator.pop(sheetContext, _GridRecordAction.call),
            ),
          if (whatsapp.trim().isNotEmpty)
            ListTile(
              leading: const Icon(Icons.chat_outlined),
              title: const Text('WhatsApp'),
              onTap: () =>
                  Navigator.pop(sheetContext, _GridRecordAction.whatsapp),
            ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Edit'),
            onTap: () => Navigator.pop(sheetContext, _GridRecordAction.edit),
          ),
          ListTile(
            leading: Icon(
              Icons.delete_outline,
              color: sheetContext.appPalette.danger,
            ),
            title: const Text('Delete'),
            onTap: () => Navigator.pop(sheetContext, _GridRecordAction.delete),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted || action == null) return;
  switch (action) {
    case _GridRecordAction.preview:
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(previewTitle),
          content: Text(previewDetails),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    case _GridRecordAction.call:
      await openContact(context, Uri(scheme: 'tel', path: phone));
    case _GridRecordAction.whatsapp:
      final number = whatsapp.replaceAll(RegExp(r'[^0-9+]'), '');
      await openContact(context, Uri.parse('https://wa.me/$number'));
    case _GridRecordAction.edit:
      onEdit();
    case _GridRecordAction.delete:
      onDelete();
  }
}

// ==================================================
// AI AUTO-FILL (shared by Employee, Intern and Customer forms)
// ==================================================

class SmartAutofillCard extends StatefulWidget {
  final String kind; // 'employee', 'intern' or 'customer'
  final void Function(Map<String, dynamic> data, String fileName) onResult;

  const SmartAutofillCard({
    super.key,
    required this.kind,
    required this.onResult,
  });

  @override
  State<SmartAutofillCard> createState() => _SmartAutofillCardState();
}

class _SmartAutofillCardState extends State<SmartAutofillCard> {
  bool busy = false;

  bool get isCustomer => widget.kind == 'customer';

  String get title => isCustomer ? 'Smart Auto-fill' : 'AI Auto-fill';

  String get subtitle => isCustomer
      ? 'Visiting card photo, quotation / invoice PDF, or paste a WhatsApp / '
            'email message. The form fills itself - you only check and save.'
      : 'Upload a resume (PDF, DOCX, TXT or photo) or paste the details. '
            'The form fills itself - you only check and save.';

  String get pasteHint => isCustomer
      ? 'Company: ABC Traders\nContact: Ravi, 98765 43210\nProduct: iLogic ERP\n'
            'Total: 50000  Received: 20000\nPurchase date: 15-11-2026\n'
            'Licence expiry: 14-11-2027'
      : 'Name: ...\nPhone: ...\nCollege: ...\nDepartment: ...\n'
            'Joining date: 01-12-2026\nDuration: 3 months';

  Future<void> _run({
    Uint8List? bytes,
    String fileName = '',
    String text = '',
  }) async {
    setState(() => busy = true);
    try {
      final data = await ApiService.autofill(
        widget.kind,
        bytes: bytes,
        fileName: fileName,
        text: text,
      );
      if (!mounted) return;
      final n = countFilled(data);
      if (n == 0) {
        showMsg(
          context,
          'Could not find any details. Try a clearer file or paste the text.',
        );
      } else {
        widget.onResult(data, fileName);
        final mode = data['mode'] == 'free' ? ' (free mode)' : '';
        showSuccessMsg(
          context,
          'Filled $n fields$mode. Please check before saving.',
          haptic: false,
        );
      }
    } catch (err) {
      if (mounted) showMsg(context, 'Could not fill the form. Try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> pickFile() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'docx', 'txt', 'jpg', 'jpeg', 'png', 'webp'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final f = result.files.first;
    final bytes = f.bytes;
    if (bytes == null) {
      if (mounted) {
        showMsg(context, 'Could not read the file. Try another one.');
      }
      return;
    }
    await _run(bytes: bytes, fileName: f.name);
  }

  Future<void> takePhoto() async {
    final shot = await ImagePicker().pickImage(
      source: ImageSource.camera,
      imageQuality: 85,
      maxWidth: 1800,
    );
    if (shot == null) return;
    final bytes = await shot.readAsBytes();
    var name = shot.name;
    if (!RegExp(r'\.(jpe?g|png|webp)$', caseSensitive: false).hasMatch(name)) {
      name = 'scan.jpg';
    }
    await _run(bytes: bytes, fileName: name);
  }

  Future<void> pasteText() async {
    final c = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Paste details'),
        content: SizedBox(
          width: 440,
          child: TextField(
            controller: c,
            autofocus: true,
            minLines: 6,
            maxLines: 10,
            decoration: InputDecoration(
              hintText:
                  'Paste WhatsApp message, email or notes, e.g.\n$pasteHint',
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, c.text),
            child: const Text('Auto-fill'),
          ),
        ],
      ),
    );
    if (text == null || text.trim().isEmpty) return;
    await _run(text: text);
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      color: context.appPalette.glassFill,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(color: context.appPalette.textSecondary),
            ),
            const SizedBox(height: 10),
            if (busy) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 6),
              const Text('Reading... please wait'),
            ] else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: pickFile,
                    icon: const Icon(Icons.upload_file),
                    label: Text(isCustomer ? 'Upload File' : 'Upload Resume'),
                  ),
                  if (!kIsWeb)
                    OutlinedButton.icon(
                      onPressed: takePhoto,
                      icon: const Icon(Icons.photo_camera),
                      label: Text(isCustomer ? 'Scan Card' : 'Take Photo'),
                    ),
                  OutlinedButton.icon(
                    onPressed: pasteText,
                    icon: const Icon(Icons.content_paste),
                    label: const Text('Paste Text'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// How many fields the server found (ignores "mode" and empty values).
int countFilled(Map<String, dynamic> d) => d.entries.where((e) {
  if (e.key == 'mode') return false;
  final v = e.value;
  return v is List ? v.isNotEmpty : _s(v).trim().isNotEmpty;
}).length;

// ==================================================
// SMART FIELDS  (auto-calculated values that never fight the user)
// ==================================================

String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String todayIso() => isoDate(DateTime.now());

DateTime addMonths(DateTime d, int months) {
  final total = d.month - 1 + months;
  final y = d.year + total ~/ 12;
  final m = total % 12 + 1;
  final lastDay = DateTime(y, m + 1, 0).day;
  return DateTime(y, m, d.day > lastDay ? lastDay : d.day);
}

/// "3 months", "6 weeks", "45 days", "1 year" or just "3" (= months) -> end date.
DateTime? endDateFor(DateTime? start, String duration) {
  if (start == null) return null;
  final m = RegExp(r'(\d+(?:\.\d+)?)\s*([a-zA-Z]*)').firstMatch(duration);
  if (m == null) return null;
  final n = double.tryParse(m.group(1)!);
  if (n == null || n <= 0) return null;
  final unit = (m.group(2) ?? '').toLowerCase();
  if (unit.startsWith('d')) {
    return DateTime(start.year, start.month, start.day + n.round());
  }
  if (unit.startsWith('w')) {
    return DateTime(start.year, start.month, start.day + (n * 7).round());
  }
  if (unit.startsWith('y')) return addMonths(start, (n * 12).round());
  return addMonths(start, n.round());
}

String? pickOption(String value, List<String> options) {
  final v = value.trim().toLowerCase();
  for (final o in options) {
    if (o.toLowerCase() == v) return o;
  }
  return null;
}

/// Gives a form "smart" fields:
///  * [setAuto] fills a field only when it is empty or was filled automatically
///    before, so anything the user typed is never overwritten.
///  * typing in a field removes its "auto" mark (the user took control).
///  * [watchFields] re-runs a rule when its source field changes
///    (e.g. Purchase Date -> Licence Start -> Licence Expiry).
mixin SmartFields<T extends StatefulWidget> on State<T> {
  Map<String, TextEditingController> get smartFields;

  final Set<String> _autoKeys = <String>{};
  final Set<String> _highlightedAutoKeys = <String>{};
  final Map<String, String> _lastText = <String, String>{};
  Timer? _highlightTimer;
  int _programmatic = 0;

  void markAuto(Iterable<String> labels) => _autoKeys.addAll(labels);
  bool isAutoHighlighted(String label) => _highlightedAutoKeys.contains(label);
  void disposeAutoHighlight() => _highlightTimer?.cancel();

  void _highlight(String label) {
    _highlightedAutoKeys.add(label);
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _highlightedAutoKeys.clear());
    });
  }

  void _write(TextEditingController c, String v) {
    _programmatic++;
    try {
      c.text = v;
    } finally {
      _programmatic--;
    }
  }

  /// Returns true when the field was changed.
  bool setAuto(String label, String value) {
    final c = smartFields[label];
    if (c == null) return false;
    final v = value.trim();
    if (v.isEmpty) {
      // the source was cleared -> clear what we had calculated from it
      if (_autoKeys.contains(label) && c.text.isNotEmpty) {
        _write(c, '');
        _autoKeys.remove(label);
        return true;
      }
      return false;
    }
    if (c.text.trim().isNotEmpty && !_autoKeys.contains(label)) return false;
    if (c.text != v) {
      _write(c, v);
      _highlight(label);
    }
    _autoKeys.add(label);
    return true;
  }

  /// [rules]: field label -> what to recalculate when that field changes.
  void watchFields(Map<String, VoidCallback> rules) {
    smartFields.forEach((label, c) {
      _lastText[label] = c.text;
      c.addListener(() {
        if (c.text == _lastText[label]) return; // selection change only
        _lastText[label] = c.text;
        if (_programmatic == 0) {
          _autoKeys.remove(label);
          _highlightedAutoKeys.remove(label);
        }
        final rule = rules[label];
        if (rule != null) {
          rule();
          if (_programmatic == 0 && mounted) setState(() {});
        }
      });
    });
  }

  /// Puts the next free server ID (CLI-007...) in [label] while it is still
  /// empty / auto. If the server is not reachable the field is left as it is.
  Future<void> fillNextCode(String kind, String label) async {
    String code;
    try {
      code = await ApiService.nextCode(kind);
    } catch (_) {
      return;
    }
    if (!mounted || code.isEmpty) return;
    if (setAuto(label, code)) setState(() {});
  }
}

class AppEmpty extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const AppEmpty({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return BrandEmptyState(icon: icon, title: title, message: subtitle);
  }
}

Widget sectionTitle(String title) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 13, top: 5),
    child: Text(
      title,
      style: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.bold,
        color: primary,
      ),
    ),
  );
}

Widget textField(
  TextEditingController controller,
  String label, {
  bool required = false,
  bool autoFilled = false,
  int maxLines = 1,
  TextInputType? keyboardType,
  bool date = false,
}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 13),
    child: Builder(
      builder: (context) => TextFormField(
        controller: controller,
        maxLines: maxLines,
        keyboardType: keyboardType,
        readOnly: date,
        onTap: date ? () => pickDateInto(context, controller) : null,
        validator: required
            ? (v) =>
                  v == null || v.trim().isEmpty ? 'Please enter $label' : null
            : null,
        decoration: InputDecoration(
          labelText: label,
          fillColor: autoFilled
              ? context.appPalette.primary.withValues(alpha: .12)
              : context.appPalette.surface,
          hintText: date ? 'YYYY-MM-DD' : null,
          suffixIcon: ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) {
              final entered = value.text.trim().isNotEmpty;
              final valid =
                  required &&
                  entered &&
                  (!date || DateTime.tryParse(value.text.trim()) != null);
              if (!date && !valid) return const SizedBox.shrink();
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (date && !required)
                    IconButton(
                      tooltip: 'Clear date',
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: controller.clear,
                    ),
                  if (valid)
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Icon(
                        Icons.check_circle,
                        color: context.appPalette.success,
                      ),
                    ),
                  if (date) ...[
                    const Icon(Icons.calendar_today, size: 18),
                    const SizedBox(width: 12),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}

Widget dropdownField(
  String label,
  String value,
  List<String> options,
  ValueChanged<String?> onChanged,
) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 13),
    child: DropdownButtonFormField<String>(
      value: options.contains(value) ? value : options.first,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: options
          .map(
            (e) => DropdownMenuItem(
              value: e,
              child: Text(e, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: onChanged,
    ),
  );
}

class _SkillEditorRow extends StatelessWidget {
  final TextEditingController controller;
  final String level;
  final ValueChanged<String> onLevelChanged;
  final VoidCallback onRemove;
  final String skillLabel;

  const _SkillEditorRow({
    required this.controller,
    required this.level,
    required this.onLevelChanged,
    required this.onRemove,
    required this.skillLabel,
  });

  @override
  Widget build(BuildContext context) {
    final skillField = TextField(
      controller: controller,
      decoration: InputDecoration(labelText: skillLabel),
    );
    final levelField = DropdownButtonFormField<String>(
      value: level,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Level',
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
      items: const ['Low', 'Medium', 'Excellent']
          .map(
            (value) => DropdownMenuItem(
              value: value,
              child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: (value) {
        if (value != null) onLevelChanged(value);
      },
    );
    final removeButton = IconButton(
      tooltip: 'Remove skill',
      onPressed: onRemove,
      icon: Icon(Icons.delete_outline, color: context.appPalette.danger),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 400) {
          return Column(
            children: [
              skillField,
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: levelField),
                  removeButton,
                ],
              ),
            ],
          );
        }

        return Row(
          children: [
            Expanded(flex: 3, child: skillField),
            const SizedBox(width: 8),
            Expanded(flex: 2, child: levelField),
            removeButton,
          ],
        );
      },
    );
  }
}

// ==================================================

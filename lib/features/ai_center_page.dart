import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:url_launcher/url_launcher.dart';

import '../services/ai_service.dart';
import '../theme/app_theme.dart';
import '../services/api_service.dart';
import '../widgets/app_background.dart';
import '../widgets/redesign_shared_widgets.dart';
import '../core/ui/widgets/brand_widgets.dart';

class AiCenterPage extends StatefulWidget {
  const AiCenterPage({super.key});

  @override
  State<AiCenterPage> createState() => _AiCenterPageState();
}

class _AiCenterPageState extends State<AiCenterPage> {
  final _question = TextEditingController();
  final _search = TextEditingController();
  final _requestText = TextEditingController();
  final _draftText = TextEditingController();
  final _voiceNotes = TextEditingController();
  final _voiceDraft = TextEditingController();
  final _quotaLimit = TextEditingController();
  final _quotaWarnings = TextEditingController();
  final _quotaWhatsAppPhone = TextEditingController();
  final _quotaSmsPhone = TextEditingController();
  final stt.SpeechToText _speech = stt.SpeechToText();
  List<Map<String, dynamic>> _features = [];
  List<Map<String, dynamic>> _notifications = [];
  List<Map<String, dynamic>> _customers = [];
  List<Map<String, dynamic>> _interns = [];
  Map<String, dynamic> _insights = {};
  Map<String, dynamic> _assistantResult = {};
  Map<String, dynamic> _searchResult = {};
  Map<String, dynamic> _duplicateResult = {};
  Map<String, dynamic> _quota = {};
  bool _quotaInAppEnabled = true;
  bool _quotaEmailEnabled = true;
  bool _quotaWhatsAppEnabled = true;
  bool _quotaSmsEnabled = true;
  String _action = 'daily_report';
  String _tone = 'professional';
  String _duplicateEntity = 'customers';
  String _draftAction = '';
  String _speechLocale = 'en_IN';
  List<String> _speechLocales = const ['en_IN', 'ta_IN'];
  bool _isListening = false;
  bool _voiceDraftReady = false;
  int? _customerId;
  int? _reminderCustomerId;
  int? _internId;
  String _reminderKind = 'payment';
  DateTime _reminderAt = DateTime.now().add(const Duration(days: 1));
  bool _loading = true;
  bool _working = false;
  String? _loadError;

  static const _actions = {
    'daily_report': 'Daily office report',
    'customer_follow_up': 'Customer follow-up message',
    'intern_summary': 'Intern progress summary',
    'business_email': 'Business email',
    'meeting_notes': 'Meeting summary and action items',
    'enquiry_classification': 'Classify customer enquiry',
    'task_assignment': 'Task assignment suggestion',
    'skill_gap': 'Skill gap / training suggestion',
    'business_recommendations': 'Business recommendations',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _speech.cancel();
    _question.dispose();
    _search.dispose();
    _requestText.dispose();
    _draftText.dispose();
    _voiceNotes.dispose();
    _voiceDraft.dispose();
    _quotaLimit.dispose();
    _quotaWarnings.dispose();
    _quotaWhatsAppPhone.dispose();
    _quotaSmsPhone.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final values = await Future.wait([
        AiService.features(),
        AiService.notifications(),
        ApiService.getCustomers(),
        ApiService.getInterns(),
        AiService.insights().catchError(
          (Object error) => <String, dynamic>{'detail': error.toString()},
        ),
        AiService.quotaSettings().catchError(
          (Object error) => <String, dynamic>{
            'unavailable': true,
            'detail': error.toString(),
          },
        ),
      ]);
      if (!mounted) return;
      setState(() {
        _features = values[0] as List<Map<String, dynamic>>;
        _notifications = values[1] as List<Map<String, dynamic>>;
        _customers = (values[2] as List)
            .map((row) => Map<String, dynamic>.from(row as Map))
            .toList();
        _interns = (values[3] as List)
            .map((row) => Map<String, dynamic>.from(row as Map))
            .toList();
        _insights = values[4] as Map<String, dynamic>;
        _quota = values[5] as Map<String, dynamic>;
        if (_quota['unavailable'] != true) {
          _quotaLimit.text = (_quota['monthly_token_limit'] ?? 0).toString();
          _quotaWarnings.text =
              ((_quota['warning_percentages'] as List?) ?? const []).join(',');
          _quotaWhatsAppPhone.text = (_quota['whatsapp_phone'] ?? '')
              .toString();
          _quotaSmsPhone.text = (_quota['sms_phone'] ?? '').toString();
          _quotaInAppEnabled = _quota['in_app_enabled'] == true;
          _quotaEmailEnabled = _quota['email_enabled'] == true;
          _quotaWhatsAppEnabled = _quota['whatsapp_enabled'] == true;
          _quotaSmsEnabled = _quota['sms_enabled'] == true;
        }
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = error is ApiException
            ? error.message
            : 'Could not load AI center data.';
      });
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _working = true);
    try {
      await action();
    } catch (error) {
      _showMessage(error.toString());
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _askAssistant() async {
    await _run(() async {
      final result = await AiService.ask(_question.text.trim());
      if (mounted) setState(() => _assistantResult = result);
    });
  }

  Future<void> _searchRecords() async {
    await _run(() async {
      final result = await AiService.search(_search.text.trim());
      if (mounted) setState(() => _searchResult = result);
    });
  }

  Future<void> _generate() async {
    await _run(() async {
      final result = await AiService.generate(
        action: _action,
        text: _requestText.text.trim(),
        tone: _tone,
        customerId: _action == 'customer_follow_up' ? _customerId : null,
        internId: _action == 'intern_summary' ? _internId : null,
      );
      if (!mounted) return;
      setState(() {
        _draftText.text = (result['draft'] ?? '').toString();
        _draftAction = _action;
      });
      _showMessage(
        'Editable suggestion ready. Review it before saving or sharing.',
      );
    });
  }

  Future<void> _saveDraft() async {
    await _run(() async {
      await AiService.saveDraft(
        action: _draftAction,
        content: _draftText.text.trim(),
        sourceContext: {
          if (_customerId != null) 'customer_id': _customerId,
          if (_internId != null) 'intern_id': _internId,
        },
      );
      _showMessage('Draft saved to your AI drafts.');
    });
  }

  Future<void> _pickReminderTime() async {
    final today = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _reminderAt.isBefore(today) ? today : _reminderAt,
      firstDate: today,
      lastDate: DateTime(today.year + 5),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_reminderAt),
    );
    if (time == null) return;
    setState(() {
      _reminderAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _scheduleReminder() async {
    if (_reminderCustomerId == null) {
      _showMessage('Choose a customer for this reminder.');
      return;
    }
    if (!_reminderAt.isAfter(DateTime.now())) {
      _showMessage('Choose a future reminder time.');
      return;
    }
    await _run(() async {
      final result = await AiService.scheduleReminder(
        customerId: _reminderCustomerId!,
        kind: _reminderKind,
        runAt: _reminderAt,
      );
      _showMessage('Reminder scheduled for ${result['scheduled_for']}.');
    });
  }

  Future<void> _queueWhatsApp() async {
    if (_customerId == null) {
      _showMessage('Choose a customer before creating a WhatsApp draft.');
      return;
    }
    await _run(() async {
      final result = await AiService.queueWhatsAppDraft(
        customerId: _customerId!,
        message: _draftText.text.trim(),
      );
      _showMessage(
        (result['detail'] ?? 'Draft queued for approval.').toString(),
      );
      await _loadNotifications();
    });
  }

  Future<void> _recordConsent() async {
    if (_customerId == null) {
      _showMessage('Choose a customer first.');
      return;
    }
    final sourceController = TextEditingController();
    final source = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Record WhatsApp opt-in'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Confirm that the customer explicitly opted in before recording this.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: sourceController,
              decoration: const InputDecoration(labelText: 'Consent source'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, sourceController.text.trim()),
            child: const Text('Confirm opt-in'),
          ),
        ],
      ),
    );
    sourceController.dispose();
    if (source == null || source.isEmpty) return;
    await _run(() async {
      await AiService.setWhatsAppConsent(
        customerId: _customerId!,
        optedIn: true,
        source: source,
      );
      _showMessage('Verified WhatsApp opt-in recorded.');
    });
  }

  Future<void> _loadNotifications() async {
    final rows = await AiService.notifications();
    if (mounted) setState(() => _notifications = rows);
  }

  Future<void> _loadInsights() async {
    await _run(() async {
      final result = await AiService.insights();
      if (mounted) setState(() => _insights = result);
    });
  }

  Future<void> _loadDuplicates() async {
    await _run(() async {
      final result = await AiService.duplicates(_duplicateEntity);
      if (mounted) setState(() => _duplicateResult = result);
    });
  }

  Future<void> _toggleFeature(String feature, bool enabled) async {
    final index = _features.indexWhere((row) => row['key'] == feature);
    if (index < 0) return;
    final oldValue = _features[index]['enabled'] == true;
    setState(() => _features[index]['enabled'] = enabled);
    try {
      await AiService.setFeature(feature, enabled);
    } catch (error) {
      if (mounted) {
        setState(() => _features[index]['enabled'] = oldValue);
        _showMessage(error.toString());
      }
    }
  }

  Future<void> _testConnection() async {
    await _run(() async {
      final result = await ApiService.addData('ai/llm/test', {});
      _showMessage(
        (result['message'] ?? 'AI connection is working.').toString(),
      );
    });
  }

  Future<void> _toggleSpeech() async {
    if (_isListening) {
      await _speech.stop();
      if (mounted) setState(() => _isListening = false);
      return;
    }
    if (!_features.any(
      (feature) =>
          feature['key'] == 'voice_assistant' && feature['enabled'] == true,
    )) {
      _showMessage('Voice assistant is disabled in AI settings.');
      return;
    }
    try {
      final available = await _speech.initialize(
        onError: (error) {
          if (mounted) _showMessage(error.errorMsg);
        },
        onStatus: (value) {
          if (mounted && (value == 'done' || value == 'notListening')) {
            setState(() => _isListening = false);
          }
        },
      );
      if (!available) {
        _showMessage(
          'Speech recognition is unavailable or microphone permission was denied.',
        );
        return;
      }
      final locales = await _speech.locales();
      final supported = locales
          .where((locale) {
            final id = locale.localeId.toLowerCase().replaceAll('-', '_');
            return id.startsWith('en_') || id.startsWith('ta_');
          })
          .map((locale) => locale.localeId)
          .toList();
      if (supported.isNotEmpty) {
        _speechLocales = supported;
        if (!_speechLocales.contains(_speechLocale)) {
          _speechLocale = _speechLocales.firstWhere(
            (locale) => locale.toLowerCase().startsWith('en'),
            orElse: () => _speechLocales.first,
          );
        }
      }
      await _speech.listen(
        listenOptions: stt.SpeechListenOptions(
          localeId: _speechLocale,
          listenMode: stt.ListenMode.dictation,
          partialResults: true,
        ),
        onResult: (result) {
          if (!mounted) return;
          setState(() {
            _voiceNotes.text = result.recognizedWords;
            _voiceNotes.selection = TextSelection.collapsed(
              offset: _voiceNotes.text.length,
            );
          });
        },
      );
      if (mounted) setState(() => _isListening = true);
    } catch (error) {
      _showMessage('Could not start speech recognition: $error');
    }
  }

  Future<void> _createVoiceDraft() async {
    if (_voiceNotes.text.trim().isEmpty) {
      _showMessage('Record or enter voice notes first.');
      return;
    }
    await _run(() async {
      final result = await AiService.generate(
        action: 'meeting_notes',
        text: _voiceNotes.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _voiceDraft.text = (result['draft'] ?? '').toString();
        _voiceDraftReady = true;
      });
    });
  }

  Future<void> _saveVoiceDraft() async {
    await _run(() async {
      await AiService.saveDraft(
        action: 'meeting_notes',
        content: _voiceDraft.text.trim(),
        sourceContext: {'language': _speechLocale},
      );
      _showMessage('Voice notes draft saved after your review.');
    });
  }

  @override
  Widget build(BuildContext context) {
    final content = _loading
        ? const Center(child: CircularProgressIndicator())
        : _loadError != null
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ErrorRetryCard(message: _loadError!, onRetry: _load),
            ),
          )
        : DefaultTabController(
            length: 5,
            child: Column(
              children: [
                const TabBar(
                  isScrollable: true,
                  tabs: [
                    Tab(icon: Icon(Icons.auto_awesome), text: 'Assistant'),
                    Tab(icon: Icon(Icons.edit_note), text: 'Create'),
                    Tab(icon: Icon(Icons.insights), text: 'Insights'),
                    Tab(
                      icon: Icon(Icons.notifications_outlined),
                      text: 'Alerts',
                    ),
                    Tab(icon: Icon(Icons.tune), text: 'AI settings'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _assistantTab(),
                      _createTab(),
                      _insightsTab(),
                      _notificationsTab(),
                      _settingsTab(),
                    ],
                  ),
                ),
              ],
            ),
          );

    return AppBackground(
      child: Column(
        children: [
          HeroHeader(
            title: 'AI Center',
            subtitle: 'Assistant tools and office insights',
            avatar: CircleAvatar(
              radius: 24,
              backgroundColor: context.appPalette.primary.withValues(
                alpha: .14,
              ),
              child: Icon(
                Icons.auto_awesome,
                color: context.appPalette.primary,
              ),
            ),
          ),
          Expanded(
            child: SheetEntrance(
              child: RoundedSheet(
                margin: const EdgeInsets.symmetric(horizontal: 12),
                padding: EdgeInsets.zero,
                child: content,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _assistantTab() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Text(
        'Voice assistant · English or Tamil',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          DropdownButton<String>(
            value: _speechLocales.contains(_speechLocale)
                ? _speechLocale
                : _speechLocales.first,
            items: _speechLocales
                .map(
                  (locale) => DropdownMenuItem(
                    value: locale,
                    child: Text(
                      locale.toLowerCase().startsWith('ta')
                          ? 'Tamil'
                          : 'English',
                    ),
                  ),
                )
                .toList(),
            onChanged: (value) =>
                setState(() => _speechLocale = value ?? _speechLocales.first),
          ),
          const SizedBox(width: 8),
          FilledButton.tonalIcon(
            onPressed: _working ? null : _toggleSpeech,
            icon: Icon(_isListening ? Icons.stop : Icons.mic),
            label: Text(_isListening ? 'Stop recording' : 'Record voice notes'),
          ),
        ],
      ),
      TextField(
        controller: _voiceNotes,
        minLines: 2,
        maxLines: 5,
        decoration: const InputDecoration(
          labelText: 'Transcript (editable)',
          alignLabelWithHint: true,
        ),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: _working ? null : _createVoiceDraft,
        icon: const Icon(Icons.summarize_outlined),
        label: const Text('Convert transcript to meeting draft'),
      ),
      if (_voiceDraftReady) ...[
        TextField(
          controller: _voiceDraft,
          minLines: 4,
          maxLines: 12,
          decoration: const InputDecoration(
            labelText: 'Edit before saving',
            alignLabelWithHint: true,
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: _working ? null : _saveVoiceDraft,
            icon: const Icon(Icons.save_outlined),
            label: const Text('Save voice draft'),
          ),
        ),
      ],
      const Divider(height: 32),
      const Text(
        'Ask about your office records. Answers include source records and never change data.',
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _question,
        decoration: InputDecoration(
          labelText: 'Ask the iLogic office assistant',
          suffixIcon: IconButton(
            onPressed: _working ? null : _askAssistant,
            icon: const Icon(Icons.send),
          ),
        ),
        onSubmitted: (_) => _askAssistant(),
      ),
      if (_working) const LinearProgressIndicator(),
      if (_assistantResult.isNotEmpty) ...[
        const SizedBox(height: 12),
        _resultCard(
          'Answer · ${_assistantResult['mode']}',
          _assistantResult['answer'],
        ),
        _sourceList(_assistantResult['sources']),
      ],
      const Divider(height: 32),
      TextField(
        controller: _search,
        decoration: InputDecoration(
          labelText: 'Search customers, employees, interns and notes',
          suffixIcon: IconButton(
            onPressed: _working ? null : _searchRecords,
            icon: const Icon(Icons.search),
          ),
        ),
        onSubmitted: (_) => _searchRecords(),
      ),
      _sourceList(_searchResult['results']),
    ],
  );

  Widget _createTab() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      DropdownButtonFormField<String>(
        value: _action,
        decoration: const InputDecoration(labelText: 'AI feature'),
        items: _actions.entries
            .map(
              (entry) =>
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            )
            .toList(),
        onChanged: (value) => setState(() {
          _action = value ?? 'daily_report';
          _draftAction = '';
        }),
      ),
      if (_action == 'customer_follow_up') ...[
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          value: _customerId,
          decoration: const InputDecoration(labelText: 'Customer'),
          items: _customers
              .map(
                (row) => DropdownMenuItem<int>(
                  value: row['id'] as int,
                  child: Text((row['company_name'] ?? 'Customer').toString()),
                ),
              )
              .toList(),
          onChanged: (value) => setState(() => _customerId = value),
        ),
      ],
      if (_action == 'intern_summary') ...[
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          value: _internId,
          decoration: const InputDecoration(labelText: 'Intern'),
          items: _interns
              .map(
                (row) => DropdownMenuItem<int>(
                  value: row['id'] as int,
                  child: Text((row['intern_name'] ?? 'Intern').toString()),
                ),
              )
              .toList(),
          onChanged: (value) => setState(() => _internId = value),
        ),
      ],
      if (_action == 'business_email') ...[
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: _tone,
          decoration: const InputDecoration(labelText: 'Email tone'),
          items: const [
            DropdownMenuItem(
              value: 'professional',
              child: Text('Professional'),
            ),
            DropdownMenuItem(value: 'friendly', child: Text('Friendly')),
            DropdownMenuItem(value: 'concise', child: Text('Concise')),
            DropdownMenuItem(value: 'formal', child: Text('Formal')),
          ],
          onChanged: (value) => setState(() => _tone = value ?? 'professional'),
        ),
      ],
      if (_action != 'daily_report' &&
          _action != 'customer_follow_up' &&
          _action != 'intern_summary') ...[
        const SizedBox(height: 12),
        TextField(
          controller: _requestText,
          minLines: 3,
          maxLines: 7,
          decoration: const InputDecoration(
            labelText: 'Facts, enquiry, or meeting notes',
            alignLabelWithHint: true,
          ),
        ),
      ],
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: _working ? null : _generate,
        icon: const Icon(Icons.auto_awesome),
        label: const Text('Generate editable suggestion'),
      ),
      if (_working) const LinearProgressIndicator(),
      if (_draftAction.isNotEmpty) ...[
        const SizedBox(height: 16),
        TextField(
          controller: _draftText,
          minLines: 5,
          maxLines: 14,
          decoration: const InputDecoration(
            labelText: 'Review and edit before saving',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _working ? null : _saveDraft,
              icon: const Icon(Icons.save_outlined),
              label: const Text('Save draft'),
            ),
            if (_draftAction == 'customer_follow_up')
              OutlinedButton.icon(
                onPressed: _working ? null : _recordConsent,
                icon: const Icon(Icons.verified_user_outlined),
                label: const Text('Record verified opt-in'),
              ),
            if (_draftAction == 'customer_follow_up')
              OutlinedButton.icon(
                onPressed: _working ? null : _queueWhatsApp,
                icon: const Icon(Icons.chat_outlined),
                label: const Text('Queue WhatsApp approval'),
              ),
          ],
        ),
        Text(
          'Nothing is sent or saved until you choose an action. WhatsApp drafts require recorded opt-in and approval before any delivery.',
          style: TextStyle(color: context.appPalette.textSecondary),
        ),
      ],
      const Divider(height: 32),
      const Text(
        'Schedule a customer reminder',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 8),
      DropdownButtonFormField<int>(
        value: _reminderCustomerId,
        decoration: const InputDecoration(labelText: 'Customer'),
        items: _customers
            .map(
              (row) => DropdownMenuItem<int>(
                value: row['id'] as int,
                child: Text((row['company_name'] ?? 'Customer').toString()),
              ),
            )
            .toList(),
        onChanged: (value) => setState(() => _reminderCustomerId = value),
      ),
      const SizedBox(height: 8),
      DropdownButtonFormField<String>(
        value: _reminderKind,
        decoration: const InputDecoration(labelText: 'Reminder type'),
        items: const [
          DropdownMenuItem(value: 'payment', child: Text('Payment follow-up')),
          DropdownMenuItem(
            value: 'follow_up',
            child: Text('General customer follow-up'),
          ),
        ],
        onChanged: (value) =>
            setState(() => _reminderKind = value ?? 'payment'),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text('Schedule: ${_reminderAt.toLocal()}'),
        trailing: IconButton(
          onPressed: _pickReminderTime,
          icon: const Icon(Icons.calendar_month),
        ),
      ),
      OutlinedButton.icon(
        onPressed: _working ? null : _scheduleReminder,
        icon: const Icon(Icons.alarm_add_outlined),
        label: const Text('Schedule reminder'),
      ),
    ],
  );

  Widget _insightsTab() {
    final metrics = Map<String, dynamic>.from(
      (_insights['metrics'] as Map?)?.cast<String, dynamic>() ?? {},
    );
    final monthly = (metrics['monthly_purchase_totals'] as List?) ?? const [];
    final renewalRisks =
        (metrics['renewal_risk_candidates'] as List?) ?? const [];
    final anomalies =
        (metrics['unusual_transactions_for_review'] as List?) ?? const [];
    final duplicates = (_duplicateResult['candidates'] as List?) ?? const [];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('Calculated from saved business records.'),
            ),
            IconButton(
              onPressed: _working ? null : _loadInsights,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _metric('Customers', metrics['customer_count']),
            _metric('Active customers', metrics['active_customer_count']),
            _metric('Outstanding', metrics['outstanding_total']),
            _metric('Renewals in 30 days', metrics['renewals_due_30_days']),
            _metric('Dated purchases', metrics['historical_purchase_records']),
            _metric('Next-month estimate', metrics['forecast_next_month']),
          ],
        ),
        const SizedBox(height: 12),
        Text((metrics['confidence_note'] ?? '').toString()),
        if (_insights['explanation'] != null)
          _resultCard(
            'Explanation · ${_insights['explanation_mode']}',
            _insights['explanation'],
          ),
        if (_insights['detail'] != null)
          _resultCard('Insights unavailable', _insights['detail']),
        const Divider(height: 28),
        const Text(
          'Monthly recorded purchase totals',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        ...monthly.map((item) {
          final row = Map<String, dynamic>.from(item as Map);
          return ListTile(
            dense: true,
            title: Text((row['month'] ?? '').toString()),
            trailing: Text((row['amount'] ?? '').toString()),
          );
        }),
        const Divider(height: 28),
        const Text(
          'Renewal risk suggestions · low confidence',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        ...renewalRisks.map((item) {
          final row = Map<String, dynamic>.from(item as Map);
          return ListTile(
            dense: true,
            leading: const Icon(Icons.event_busy_outlined),
            title: Text('${row['customer']} · ${row['type']}'),
            subtitle: Text(
              'Expiry ${row['expiry']} · ${row['days_left']} days · score ${row['risk_score']}/100',
            ),
          );
        }),
        const Divider(height: 28),
        const Text(
          'Unusual purchases for review',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        ...anomalies.map((item) {
          final row = Map<String, dynamic>.from(item as Map);
          return ListTile(
            dense: true,
            leading: const Icon(Icons.warning_amber_outlined),
            title: Text('${row['customer']} · ${row['amount']}'),
            subtitle: Text((row['reason'] ?? '').toString()),
          );
        }),
        const Divider(height: 28),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Possible duplicate records',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            DropdownButton<String>(
              value: _duplicateEntity,
              items: const [
                DropdownMenuItem(value: 'customers', child: Text('Customers')),
                DropdownMenuItem(value: 'employees', child: Text('Employees')),
              ],
              onChanged: (value) =>
                  setState(() => _duplicateEntity = value ?? 'customers'),
            ),
            IconButton(
              onPressed: _working ? null : _loadDuplicates,
              icon: const Icon(Icons.search),
            ),
          ],
        ),
        if (_duplicateResult.isNotEmpty)
          Text(((_duplicateResult['message'] ?? '')).toString()),
        ...duplicates.map((item) {
          final pair = Map<String, dynamic>.from(item as Map);
          final first = Map<String, dynamic>.from(pair['first'] as Map);
          final second = Map<String, dynamic>.from(pair['second'] as Map);
          return ListTile(
            leading: const Icon(Icons.compare_arrows),
            title: Text('${first['name']}  ↔  ${second['name']}'),
            subtitle: Text(
              'Similarity ${(100 * (pair['similarity'] as num)).toStringAsFixed(0)}% · review only',
            ),
          );
        }),
      ],
    );
  }

  Widget _notificationsTab() => RefreshIndicator(
    onRefresh: _loadNotifications,
    child: ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (_notifications.isEmpty)
          const ListTile(
            title: Text(
              'No notifications yet. The reminder worker creates expiry alerts.',
            ),
          ),
        ..._notifications.map((item) {
          final id = item['id'] as int;
          return Card(
            child: ListTile(
              title: Text((item['title'] ?? '').toString()),
              subtitle: Text('${item['body'] ?? ''}\n${item['status'] ?? ''}'),
              isThreeLine: true,
              trailing:
                  item['status'] == 'pending_approval' &&
                      item['channel'] == 'whatsapp'
                  ? IconButton(
                      tooltip: 'Approve and send WhatsApp template',
                      icon: const Icon(Icons.send_outlined),
                      onPressed: _working
                          ? null
                          : () async {
                              await _run(() async {
                                final result = await AiService.approveWhatsApp(
                                  id,
                                );
                                _showMessage(
                                  (result['status'] ?? 'WhatsApp sent.')
                                      .toString(),
                                );
                                await _loadNotifications();
                              });
                            },
                    )
                  : item['status'] == 'read'
                  ? Icon(Icons.done, color: context.appPalette.success)
                  : IconButton(
                      tooltip: 'Mark as read',
                      icon: const Icon(Icons.mark_email_read_outlined),
                      onPressed: () async {
                        await _run(() async {
                          await AiService.markRead(id);
                          await _loadNotifications();
                        });
                      },
                    ),
            ),
          );
        }),
      ],
    ),
  );

  Future<void> _saveQuotaSettings() async {
    final limit = int.tryParse(_quotaLimit.text.trim());
    if (limit == null || limit < 0) {
      _showMessage('Enter a valid monthly token cap (0 disables warnings).');
      return;
    }
    final warningText = _quotaWarnings.text.trim();
    final warnings = warningText.isEmpty
        ? <int>[]
        : warningText
              .split(',')
              .map((value) => int.tryParse(value.trim()))
              .toList();
    if (warnings.any((value) => value == null || value < 1 || value > 100)) {
      _showMessage(
        'Use warning percentages from 1 to 100, separated by commas.',
      );
      return;
    }
    await _run(() async {
      final result = await AiService.saveQuotaSettings(
        monthlyTokenLimit: limit,
        warningPercentages: warnings.cast<int>().toSet().toList()..sort(),
        inAppEnabled: _quotaInAppEnabled,
        emailEnabled: _quotaEmailEnabled,
        whatsappEnabled: _quotaWhatsAppEnabled,
        smsEnabled: _quotaSmsEnabled,
        whatsappPhone: _quotaWhatsAppPhone.text.trim(),
        smsPhone: _quotaSmsPhone.text.trim(),
      );
      if (!mounted) return;
      setState(() => _quota = result);
      _showMessage('API usage alert settings saved.');
    });
  }

  Future<void> _draftQuotaSms() async {
    final phone = _quotaSmsPhone.text.trim();
    if (phone.isEmpty) {
      _showMessage('Add the admin SMS number and save settings first.');
      return;
    }
    final used = _quota['tokens_used'] ?? 0;
    final limit = _quota['monthly_token_limit'] ?? 0;
    final body =
        'iLOGIC TECH AI API usage: $used of $limit monthly tokens used.';
    final uri = Uri(
      scheme: 'sms',
      path: phone,
      queryParameters: {'body': body},
    );
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        mounted) {
      _showMessage('Could not open the SMS composer on this device.');
    }
  }

  Widget _quotaSettingsCard() {
    if (_quota['unavailable'] == true) {
      return const Card(
        child: ListTile(
          leading: Icon(Icons.admin_panel_settings_outlined),
          title: Text('API usage settings are for admins'),
          subtitle: Text(
            'Sign in with a staff admin account to configure the monthly cap and alerts.',
          ),
        ),
      );
    }
    final used = (_quota['tokens_used'] as num?)?.toInt() ?? 0;
    final limit = (_quota['monthly_token_limit'] as num?)?.toInt() ?? 0;
    final progress = limit > 0 ? (used / limit).clamp(0.0, 1.0) : 0.0;
    final percent = (_quota['percent_used'] as num?)?.toDouble();
    final emailReady = _quota['email_configured'] == true;
    final whatsAppReady = _quota['whatsapp_configured'] == true;
    final smsReady = _quota['sms_configured'] == true;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Monthly API usage',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              limit > 0
                  ? '$used of $limit tokens used${percent == null ? '' : ' · ${percent.toStringAsFixed(1)}%'}'
                  : '$used tokens tracked · Set a cap to enable warnings',
              style: TextStyle(color: context.appPalette.textSecondary),
            ),
            const SizedBox(height: 10),
            LinearProgressIndicator(value: limit > 0 ? progress : null),
            const SizedBox(height: 14),
            TextField(
              controller: _quotaLimit,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Monthly free-tier token cap',
                helperText:
                    'Use 0 to track usage without sending threshold warnings.',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _quotaWarnings,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Warning levels (%)',
                hintText: '80,90,100',
                helperText:
                    'Comma-separated percentages. Leave blank to disable warnings.',
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('In-app alerts for admins'),
              value: _quotaInAppEnabled,
              onChanged: (value) => setState(() => _quotaInAppEnabled = value),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Email alerts'),
              subtitle: Text(
                emailReady
                    ? 'Sent to active staff admin email addresses.'
                    : 'Configure SMTP in backend settings.',
              ),
              value: _quotaEmailEnabled,
              onChanged: (value) => setState(() => _quotaEmailEnabled = value),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('WhatsApp alerts'),
              subtitle: Text(
                whatsAppReady
                    ? 'Official WhatsApp API is configured.'
                    : 'Configure WhatsApp Business API and an approved template.',
              ),
              value: _quotaWhatsAppEnabled,
              onChanged: (value) =>
                  setState(() => _quotaWhatsAppEnabled = value),
            ),
            if (_quotaWhatsAppEnabled)
              TextField(
                controller: _quotaWhatsAppPhone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Admin WhatsApp number',
                ),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('SMS alerts'),
              subtitle: Text(
                smsReady
                    ? 'Sent to the admin number using the configured Twilio account.'
                    : 'Configure Twilio credentials in backend settings.',
              ),
              value: _quotaSmsEnabled,
              onChanged: (value) => setState(() => _quotaSmsEnabled = value),
            ),
            TextField(
              controller: _quotaSmsPhone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Admin SMS number (include country code)',
                helperText:
                    'Quota alerts are sent automatically when the configured threshold is reached.',
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _working ? null : _saveQuotaSettings,
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('Save quota settings'),
                ),
                OutlinedButton.icon(
                  onPressed: _working ? null : _draftQuotaSms,
                  icon: const Icon(Icons.sms_outlined),
                  label: const Text('Draft SMS'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'The cap is a manual estimate. The provider does not expose its free-tier remaining quota to this app.',
              style: TextStyle(
                color: context.appPalette.textSecondary,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _settingsTab() => ListView(
    padding: const EdgeInsets.all(12),
    children: [
      const Text(
        'Feature switches are stored on the server. Only a staff manager can change them.',
      ),
      const SizedBox(height: 10),
      _quotaSettingsCard(),
      const SizedBox(height: 12),
      ..._features.map(
        (feature) => SwitchListTile(
          title: Text((feature['name'] ?? feature['key']).toString()),
          subtitle: Text((feature['key'] ?? '').toString()),
          value: feature['enabled'] == true,
          onChanged: _working
              ? null
              : (enabled) => _toggleFeature(feature['key'].toString(), enabled),
        ),
      ),
      OutlinedButton.icon(
        onPressed: _working ? null : _testConnection,
        icon: const Icon(Icons.wifi_tethering),
        label: const Text('Test AI connection (staff manager)'),
      ),
      const SizedBox(height: 8),
      Text(
        'AI calls use the server-side Grok API key. No provider key is stored in this app.',
        style: TextStyle(color: context.appPalette.textSecondary),
      ),
    ],
  );

  Widget _metric(String label, dynamic value) => SizedBox(
    width: 145,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(color: context.appPalette.textSecondary),
            ),
            const SizedBox(height: 6),
            Text(
              (value ?? 0).toString(),
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _resultCard(String title, dynamic body) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          SelectableText((body ?? '').toString()),
        ],
      ),
    ),
  );

  Widget _sourceList(dynamic rawSources) {
    final sources = (rawSources as List?) ?? const [];
    if (sources.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 12, bottom: 4),
          child: Text(
            'Source records',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        ...sources.map((source) {
          final row = Map<String, dynamic>.from(source as Map);
          return ListTile(
            dense: true,
            leading: const Icon(Icons.source_outlined),
            title: Text('${row['type'] ?? row['entity']} #${row['id']}'),
            subtitle: Text(
              (row['name'] ?? row['text'] ?? row['category'] ?? '').toString(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          );
        }),
      ],
    );
  }
}

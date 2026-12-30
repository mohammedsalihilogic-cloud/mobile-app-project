import 'dart:convert';
import 'package:animations/animations.dart';
import 'package:file_picker/file_picker.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../../core/ui/index.dart';
import '../../services/api_service.dart';
import 'ai_workspace_api.dart';

Route<T> _aiSharedAxisRoute<T>(Widget page) => PageRouteBuilder<T>(
  pageBuilder: (_, _, _) => page,
  transitionDuration: const Duration(milliseconds: 250),
  reverseTransitionDuration: const Duration(milliseconds: 250),
  transitionsBuilder: (context, animation, secondaryAnimation, child) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return SharedAxisTransition(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      transitionType: SharedAxisTransitionType.horizontal,
      child: child,
    );
  },
);

String _safeError(Object error) {
  final message = error.toString().replaceFirst(
    RegExp(r'^(Exception|StateError):\s*'),
    '',
  );
  if (message.toLowerCase().contains('timeout')) {
    return 'The request timed out. $message';
  }
  return message;
}

Map<String, dynamic> _map(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

List<dynamic> _list(dynamic value) => value is List ? value : const [];

String _text(dynamic value) => value?.toString() ?? '';

Widget _loadingList(String message, {int count = 3}) => Padding(
  padding: const EdgeInsets.all(AppSpacing.x4),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Center(child: AIProcessingIndicator(label: message)),
      const SizedBox(height: AppSpacing.x4),
      for (var i = 0; i < count; i++) ...[
        const LoadingSkeleton(height: 76),
        const SizedBox(height: AppSpacing.x3),
      ],
    ],
  ),
);

Widget _errorView(Object error, VoidCallback retry) =>
    ErrorState(error: _safeError(error), onRetry: retry);

Future<bool> _confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
}) async {
  final result = await showGlassDialog<bool>(
    context,
    title: title,
    content: Text(message),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(false),
        child: const Text('Cancel'),
      ),
      const SizedBox(width: AppSpacing.x2),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(true),
        child: Text(confirmLabel),
      ),
    ],
  );
  return result ?? false;
}

Future<Map<String, dynamic>?> _editReviewFields(
  BuildContext context,
  Map<String, dynamic> values, {
  required String title,
  Set<String> lowConfidence = const {},
  Map<String, double> confidence = const {},
}) async {
  final controllers = <String, TextEditingController>{
    for (final entry in values.entries)
      entry.key: TextEditingController(
        text: entry.value is String || entry.value is num || entry.value is bool
            ? _text(entry.value)
            : jsonEncode(entry.value),
      ),
  };
  final result = await showGlassBottomSheet<Map<String, dynamic>>(
    context,
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.78,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: AppSpacing.x2),
          const Text('Review and edit every extracted field before saving.'),
          const SizedBox(height: AppSpacing.x3),
          Expanded(
            child: ListView(
              children: [
                for (final entry in controllers.entries) ...[
                  if (lowConfidence.contains(entry.key))
                    GlassChip(
                      label:
                          'Review carefully${confidence[entry.key] == null ? '' : ' • ${(confidence[entry.key]! * 100).round()}% confidence'}',
                      icon: AppIcons.warning,
                    ),
                  const SizedBox(height: AppSpacing.x1),
                  GlassTextField(
                    controller: entry.value,
                    labelText: entry.key.replaceAll('_', ' '),
                    maxLines: entry.value.text.length > 70 ? 3 : 1,
                    errorText: lowConfidence.contains(entry.key)
                        ? 'Low confidence'
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.x3),
                ],
              ],
            ),
          ),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: AppSpacing.x2,
            runSpacing: AppSpacing.x2,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: AppSpacing.x2),
              FilledButton(
                onPressed: () {
                  final reviewed = <String, dynamic>{};
                  for (final entry in controllers.entries) {
                    final source = values[entry.key];
                    final value = entry.value.text.trim();
                    if (source is Map || source is List) {
                      try {
                        reviewed[entry.key] = jsonDecode(value);
                      } on FormatException {
                        reviewed[entry.key] = value;
                      }
                    } else {
                      reviewed[entry.key] = value;
                    }
                  }
                  Navigator.of(context).pop(reviewed);
                },
                child: const Text('Continue to confirmation'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
  for (final controller in controllers.values) {
    controller.dispose();
  }
  return result;
}

Widget _buildDisclaimer(BuildContext context, String text) => GlassContainer(
  blurSigma: 0,
  fillColor: context.appPalette.warning.withValues(alpha: 0.1),
  borderColor: context.appPalette.warning.withValues(alpha: 0.4),
  padding: const EdgeInsets.all(AppSpacing.x3),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(AppIcons.warningShield, size: 20),
      const SizedBox(width: AppSpacing.x2),
      Expanded(child: Text(text)),
    ],
  ),
);

class AiPhase7Hub extends StatefulWidget {
  final AiWorkspaceApi api;
  const AiPhase7Hub({super.key, this.api = const DjangoAiWorkspaceApi()});

  @override
  State<AiPhase7Hub> createState() => _AiPhase7HubState();
}

class _AiPhase7HubState extends State<AiPhase7Hub> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final destinations = [
      GlassNavDestination(icon: AppIcons.aiAssistant, label: 'AI'),
      GlassNavDestination(icon: AppIcons.aiAssistant, label: 'Chat'),
      GlassNavDestination(icon: AppIcons.report, label: 'Reports'),
      GlassNavDestination(icon: AppIcons.voice, label: 'Voice'),
    ];
    final content = switch (_tab) {
      1 => AiAssistantScreen(api: widget.api),
      2 => AiReportsScreen(api: widget.api),
      3 => VoiceAssistantScreen(api: widget.api),
      _ => _workspaceGrid(),
    };
    final transitionedContent = MediaQuery.disableAnimationsOf(context)
        ? content
        : PageTransitionSwitcher(
            duration: const Duration(milliseconds: 250),
            transitionBuilder: (child, primaryAnimation, secondaryAnimation) =>
                FadeThroughTransition(
                  animation: primaryAnimation,
                  secondaryAnimation: secondaryAnimation,
                  child: child,
                ),
            child: KeyedSubtree(key: ValueKey(_tab), child: content),
          );
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportWidth = MediaQuery.sizeOf(context).width;
        final width = constraints.maxWidth < viewportWidth
            ? constraints.maxWidth
            : viewportWidth;
        final medium = width >= 600;

        return ScreenScaffold(
          title: _tab == 0 ? 'AI Workspace' : destinations[_tab].label,
          padding: EdgeInsets.zero,
          scrollable: false,
          body: medium
              ? Row(
                  children: [
                    GlassContainer(
                      blurSigma: 0,
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.x2,
                      ),
                      child: NavigationRail(
                        selectedIndex: _tab,
                        extended: width >= 1024,
                        onDestinationSelected: (index) =>
                            setState(() => _tab = index),
                        destinations: [
                          for (final item in destinations)
                            NavigationRailDestination(
                              icon: Icon(item.icon),
                              label: Text(item.label),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.x3),
                    Expanded(child: transitionedContent),
                  ],
                )
              : Column(
                  children: [
                    GlassTabBar(
                      tabs: [for (final item in destinations) item.label],
                      selectedIndex: _tab,
                      onSelected: (index) => setState(() => _tab = index),
                    ),
                    const SizedBox(height: AppSpacing.x2),
                    Expanded(child: transitionedContent),
                  ],
                ),
        );
      },
    );
  }

  Widget _workspaceGrid() {
    final items = <_WorkspaceItem>[
      _WorkspaceItem('AI Assistant', AppIcons.aiAssistant, 1),
      _WorkspaceItem(
        'AI Resume Analyzer',
        AppIcons.resume,
        -1,
        const ResumeAnalyzerScreen(),
      ),
      _WorkspaceItem(
        'Document Scanner',
        AppIcons.scanner,
        -1,
        const DocumentScannerScreen(),
      ),
      _WorkspaceItem('AI Reports Dashboard', AppIcons.report, 2),
      if (ApiService.isAdmin)
        _WorkspaceItem(
          'Employee Insights',
          AppIcons.insights,
          -1,
          const EmployeeInsightsScreen(),
        ),
      _WorkspaceItem(
        'Customer Lead Scoring',
        AppIcons.leadScore,
        -1,
        const LeadScoringScreen(),
      ),
      _WorkspaceItem('Voice Assistant', AppIcons.voice, 3),
      if (ApiService.isAdmin)
        _WorkspaceItem(
          'Automation History',
          AppIcons.automation,
          -1,
          const AutomationHistoryScreen(),
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 1024
            ? 4
            : width >= 600
            ? 3
            : 2;
        return GridView.builder(
          padding: const EdgeInsets.all(AppSpacing.x2),
          itemCount: items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: AppSpacing.x3,
            crossAxisSpacing: AppSpacing.x3,
            childAspectRatio: width < 360 ? 0.95 : 1.14,
          ),
          itemBuilder: (context, index) {
            final item = items[index];
            return GlassEntrance(
              index: index,
              child: GlassIconTile(
                icon: item.icon,
                title: item.title,
                onTap: () {
                  if (item.tab >= 0) {
                    setState(() => _tab = item.tab);
                  } else {
                    Navigator.of(context).push(
                      _aiSharedAxisRoute(_withApi(item.screen!, widget.api)),
                    );
                  }
                },
              ),
            );
          },
        );
      },
    );
  }

  Widget _withApi(Widget screen, AiWorkspaceApi api) {
    if (screen is ResumeAnalyzerScreen) return ResumeAnalyzerScreen(api: api);
    if (screen is DocumentScannerScreen) return DocumentScannerScreen(api: api);
    if (screen is EmployeeInsightsScreen) {
      return EmployeeInsightsScreen(api: api);
    }
    if (screen is LeadScoringScreen) return LeadScoringScreen(api: api);
    if (screen is AutomationHistoryScreen) {
      return AutomationHistoryScreen(api: api);
    }
    return screen;
  }
}

class _WorkspaceItem {
  final String title;
  final IconData icon;
  final int tab;
  final Widget? screen;
  const _WorkspaceItem(this.title, this.icon, this.tab, [this.screen]);
}

class AiAssistantScreen extends StatefulWidget {
  final AiWorkspaceApi api;
  const AiAssistantScreen({super.key, this.api = const DjangoAiWorkspaceApi()});

  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _messages = <_ChatMessage>[];
  final _history = <Map<String, dynamic>>[];
  bool _loadingHistory = true;
  bool _sending = false;
  Object? _error;
  String? _conversationId;
  String _language = 'en';
  String? _lastPrompt;

  static const _prompts = [
    'Summarize today’s office activity',
    'Show employee records',
    'List customers with upcoming renewals',
    'இன்றைய அலுவலக செயல்பாடுகளை சுருக்கவும்',
  ];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    setState(() {
      _loadingHistory = true;
      _error = null;
    });
    try {
      final result = await widget.api.assistantHistory();
      if (mounted) {
        setState(() {
          _history
            ..clear()
            ..addAll(_list(result['items']).map(_map));
          _loadingHistory = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _loadingHistory = false;
        });
      }
    }
  }

  Future<void> _send([String? prompt, bool regenerate = false]) async {
    final text = (prompt ?? _input.text).trim();
    if (text.isEmpty || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
      _lastPrompt = text;
      if (!regenerate) _messages.add(_ChatMessage('user', text));
    });
    _input.clear();
    try {
      final result = await widget.api.chat(text, _conversationId);
      if (!mounted) return;
      setState(() {
        _conversationId = _text(result['conversation_id']);
        _messages.add(
          _ChatMessage('assistant', _text(result['reply']), prompt: text),
        );
      });
      await _scrollToEnd();
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _scrollToEnd() async {
    await WidgetsBinding.instance.endOfFrame;
    if (_scroll.hasClients) {
      await _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _openHistory() async {
    await showGlassBottomSheet<void>(
      context,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Recent conversations',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: AppSpacing.x3),
            Expanded(
              child: _history.isEmpty
                  ? EmptyState(
                      icon: AppIcons.history,
                      title: 'No conversation history',
                      message:
                          'Recent prompts appear here for this app session.',
                    )
                  : ListView.builder(
                      itemCount: _history.length,
                      itemBuilder: (context, index) {
                        final item = _history[index];
                        return GlassListTile(
                          leading: AppIcons.aiAssistant,
                          title: _text(item['message']),
                          subtitle: _text(item['reply']),
                          onTap: () {
                            _input.text = _text(item['message']);
                            Navigator.of(context).pop();
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingHistory) {
      return ScreenScaffold(
        title: 'AI Assistant',
        scrollable: false,
        actions: [
          IconButton(
            tooltip: 'Conversation history',
            onPressed: _openHistory,
            icon: Icon(AppIcons.history),
          ),
        ],
        body: _loadingList('Loading conversation history...'),
      );
    }
    if (_error != null && _messages.isEmpty) {
      return ScreenScaffold(
        title: 'AI Assistant',
        scrollable: false,
        body: _errorView(_error!, _loadHistory),
      );
    }

    return ScreenScaffold(
      title: 'AI Assistant',
      scrollable: false,
      actions: [
        IconButton(
          tooltip: 'Conversation history',
          onPressed: _openHistory,
          icon: Icon(AppIcons.history),
        ),
      ],
      body: Column(
        children: [
          GlassTabBar(
            tabs: const ['English', 'தமிழ்'],
            selectedIndex: _language == 'ta' ? 1 : 0,
            onSelected: (index) =>
                setState(() => _language = index == 0 ? 'en' : 'ta'),
          ),
          const SizedBox(height: AppSpacing.x2),
          Expanded(
            child: _messages.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(AppSpacing.x3),
                    children: [
                      EmptyState(
                        icon: AppIcons.aiAssistant,
                        title: 'Ask the iLOGIC assistant',
                        message:
                            'Chat in English or Tamil. AI responses are suggestions; verify important information.',
                      ),
                      const SizedBox(height: AppSpacing.x2),
                      Wrap(
                        spacing: AppSpacing.x2,
                        runSpacing: AppSpacing.x2,
                        children: [
                          for (final prompt in _prompts)
                            ActionChip(
                              label: Text(prompt),
                              avatar: Icon(
                                Icons.auto_awesome_rounded,
                                size: 16,
                                color: context.appPalette.primary,
                              ),
                              backgroundColor: context.appPalette.surface,
                              side: BorderSide(
                                color: context.appPalette.glassBorder,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                              onPressed: () => _send(prompt),
                            ),
                        ],
                      ),
                    ],
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(AppSpacing.x3),
                    itemCount: _messages.length + (_sending ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (_sending && index == _messages.length) {
                        return const Padding(
                          padding: EdgeInsets.only(bottom: AppSpacing.x3),
                          child: AIChatBubble(text: '', isTyping: true),
                        );
                      }
                      final message = _messages[index];
                      final isLastAssistant =
                          !message.isUser &&
                          index == _messages.length - 1 &&
                          !_sending;
                      return GlassEntrance(
                        index: index,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.x3),
                          child: Column(
                            crossAxisAlignment: message.isUser
                                ? CrossAxisAlignment.end
                                : CrossAxisAlignment.start,
                            children: [
                              AIChatBubble(
                                text: message.text,
                                isUser: message.isUser,
                                streaming: isLastAssistant,
                              ),
                              if (!message.isUser)
                                Wrap(
                                  children: [
                                    IconButton(
                                      tooltip: 'Copy response',
                                      onPressed: () async {
                                        await Clipboard.setData(
                                          ClipboardData(text: message.text),
                                        );
                                        if (context.mounted) {
                                          showGlassSnackbar(
                                            context,
                                            message: 'Response copied',
                                            icon: AppIcons.success,
                                          );
                                        }
                                      },
                                      icon: Icon(AppIcons.copy, size: 20),
                                    ),
                                    if (isLastAssistant &&
                                        message.prompt != null)
                                      IconButton(
                                        tooltip: 'Regenerate response',
                                        onPressed: () =>
                                            _send(message.prompt, true),
                                        icon: Icon(
                                          AppIcons.regenerate,
                                          size: 20,
                                        ),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          if (_error != null)
            GlassListTile(
              leading: AppIcons.warning,
              title: _safeError(_error!),
              trailing: IconButton(
                tooltip: 'Retry',
                onPressed: () => _send(_lastPrompt, true),
                icon: Icon(AppIcons.refresh),
              ),
            ),
          Row(
            children: [
              IconButton(
                tooltip: 'Open Voice Assistant',
                onPressed: () => Navigator.of(context).push(
                  _aiSharedAxisRoute(VoiceAssistantScreen(api: widget.api)),
                ),
                icon: Icon(AppIcons.voice),
              ),
              Expanded(
                child: GlassTextField(
                  controller: _input,
                  hintText: _language == 'ta'
                      ? 'தமிழ் அல்லது English-ல் கேளுங்கள்'
                      : 'Ask in English or Tamil',
                  onSubmitted: (_) => _send(),
                ),
              ),
              const SizedBox(width: AppSpacing.x2),
              GlassButton(
                icon: AppIcons.send,
                style: GlassButtonStyle.icon,
                loading: _sending,
                onPressed: _send,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChatMessage {
  final String role;
  final String text;
  final String? prompt;
  bool get isUser => role == 'user';
  const _ChatMessage(this.role, this.text, {this.prompt});
}

class ResumeAnalyzerScreen extends StatefulWidget {
  final AiWorkspaceApi api;
  const ResumeAnalyzerScreen({
    super.key,
    this.api = const DjangoAiWorkspaceApi(),
  });

  @override
  State<ResumeAnalyzerScreen> createState() => _ResumeAnalyzerScreenState();
}

class _ResumeAnalyzerScreenState extends State<ResumeAnalyzerScreen> {
  final _resume = TextEditingController();
  bool _loading = false;
  bool _resumeWasUploaded = false;
  Object? _error;
  Map<String, dynamic>? _result;
  int? _scanId;
  String _step = '';

  @override
  void dispose() {
    _resume.dispose();
    super.dispose();
  }

  Future<void> _pickResume() async {
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['txt', 'pdf', 'jpg', 'jpeg', 'png'],
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;
      final file = picked.files.single;
      final bytes = file.bytes;
      if (bytes == null) {
        throw StateError('The selected file could not be read.');
      }
      final extension = file.extension?.toLowerCase();
      if (extension == 'txt') {
        _resumeWasUploaded = false;
        _resume.text = utf8.decode(bytes, allowMalformed: true);
        await _analyzeText();
      } else {
        _resumeWasUploaded = true;
        await _scanResume(bytes, file.name);
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _scanResume(Uint8List bytes, String fileName) async {
    setState(() {
      _loading = true;
      _error = null;
      _step = 'Uploading';
      _result = null;
      _scanId = null;
    });
    try {
      final scanned = await widget.api.scanDocument(
        bytes: bytes,
        fileName: fileName,
        documentType: 'resume',
      );
      if (scanned['status'] != 'draft') {
        throw StateError(
          _text(scanned['detail']).isEmpty
              ? 'The resume scan did not produce a reviewable draft.'
              : _text(scanned['detail']),
        );
      }
      _scanId = int.tryParse(_text(scanned['scan_id']));
      final ocr = _map(scanned['ocr']);
      _resume.text = _text(ocr['text']);
      setState(() => _step = 'Reading');
      setState(() => _step = 'Analyzing');
      final result = await widget.api.analyzeResume(_resume.text.trim());
      if (mounted) {
        setState(() {
          _result = result;
          _loading = false;
          _step = '';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _loading = false;
          _step = '';
        });
      }
    }
  }

  Future<void> _analyzeText() async {
    if (_resume.text.trim().isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
      _result = null;
      _step = 'Reading';
    });
    try {
      setState(() => _step = 'Analyzing');
      final result = await widget.api.analyzeResume(_resume.text.trim());
      if (mounted) {
        setState(() {
          _result = result;
          _loading = false;
          _step = '';
          _scanId = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _loading = false;
          _step = '';
        });
      }
    }
  }

  void _retry() {
    if (_resumeWasUploaded && _scanId == null) {
      _pickResume();
    } else {
      _analyzeText();
    }
  }

  double _coverage(Map<String, dynamic> result) {
    final sections = [
      _text(result['summary']).trim().isNotEmpty,
      _list(result['skills']).isNotEmpty,
      _list(result['experience_highlights']).isNotEmpty,
      _list(result['education']).isNotEmpty,
    ];
    return sections.where((item) => item).length * 25;
  }

  Future<void> _saveProfile() async {
    if (_result == null) return;
    final result = _map(_result);
    final defaults = <String, dynamic>{
      'name': '',
      'email': '',
      'phone': '',
      'college': _list(result['education']).join(', '),
      'qualification': '',
      'department': '',
      'experience': _list(result['experience_highlights']).join('; '),
      'skills': _list(
        result['skills'],
      ).map((item) => {'name': _text(item), 'level': 'Medium'}).toList(),
    };
    final reviewed = await _editReviewFields(
      context,
      defaults,
      title: 'Review profile fields',
    );
    if (reviewed == null || !mounted) return;
    final target = await showGlassBottomSheet<String>(
      context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Choose profile type',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.x3),
          GlassButton(
            label: 'Save to employee profile',
            onPressed: () => Navigator.of(context).pop('employee'),
          ),
          const SizedBox(height: AppSpacing.x2),
          GlassButton(
            label: 'Save to intern profile',
            onPressed: () => Navigator.of(context).pop('intern'),
          ),
        ],
      ),
    );
    if (target == null || !mounted) return;
    final name = _text(reviewed['name']).trim();
    if (name.isEmpty) {
      setState(
        () => _error = StateError('Enter a profile name before saving.'),
      );
      return;
    }
    final confirmed = await _confirmAction(
      context,
      title: 'Confirm profile save',
      message:
          'Save the reviewed resume details to the $target profile for $name?',
      confirmLabel: 'Save profile',
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_scanId != null) {
        await widget.api.confirmDocument(
          scanId: _scanId!,
          target: target,
          reviewedData: {
            'full_name': reviewed['name'],
            'email': reviewed['email'],
            'phone': reviewed['phone'],
            'college': reviewed['college'],
            'highest_qualification': reviewed['qualification'],
            'department': reviewed['department'],
            'experience': reviewed['experience'],
            'skills': reviewed['skills'],
          },
        );
      } else {
        await widget.api.saveProfile(target, reviewed);
      }
      if (mounted) {
        showGlassSnackbar(
          context,
          message: 'Profile saved after confirmation',
          icon: AppIcons.success,
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _resultView() {
    final result = _map(_result);
    final skills = _list(result['skills']).map(_text).toList();
    final highlights = _list(
      result['experience_highlights'],
    ).map(_text).toList();
    final recommendations = _list(
      result['recommendations'],
    ).map(_text).toList();
    final coverage = _coverage(result);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlassContainer(
          padding: const EdgeInsets.all(AppSpacing.x4),
          child: Row(
            children: [
              MetricRing(value: coverage, label: 'Coverage'),
              const SizedBox(width: AppSpacing.x4),
              const Expanded(
                child: Text(
                  'Coverage reflects which analysis sections contain information; it is not a hiring score.',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.x3),
        SectionHeader(title: 'Skills'),
        Wrap(
          spacing: AppSpacing.x2,
          runSpacing: AppSpacing.x2,
          children: [
            for (final skill in skills) GlassChip(label: skill),
            if (skills.isEmpty)
              const Text('No skills were extracted. Review the source text.'),
          ],
        ),
        const SizedBox(height: AppSpacing.x3),
        _textSection('Experience highlights', highlights),
        const SizedBox(height: AppSpacing.x3),
        _textSection('Recommendations to review', recommendations),
        const SizedBox(height: AppSpacing.x3),
        _textSection('Summary', [_text(result['summary'])]),
        const SizedBox(height: AppSpacing.x4),
        GlassButton(
          label: 'Save to intern/employee profile',
          icon: AppIcons.success,
          onPressed: _saveProfile,
        ),
        const SizedBox(height: AppSpacing.x2),
        const Text('Saving requires review and an additional confirmation.'),
      ],
    );
  }

  Widget _textSection(String title, List<String> values) => GlassContainer(
    blurSigma: 0,
    padding: const EdgeInsets.all(AppSpacing.x4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: title),
        for (final value in values.where((item) => item.trim().isNotEmpty))
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.x2),
            child: Text('• $value'),
          ),
        if (values.every((item) => item.trim().isEmpty))
          const Text('No information returned.'),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return ScreenScaffold(
        title: 'AI Resume Analyzer',
        body: _loadingList('$_step...'),
      );
    }
    if (_error != null) {
      return ScreenScaffold(
        title: 'AI Resume Analyzer',
        body: _errorView(_error!, _result == null ? _retry : _saveProfile),
      );
    }
    return ScreenScaffold(
      title: 'AI Resume Analyzer',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GlassContainer(
            blurSigma: AppBlur.subtle,
            padding: const EdgeInsets.all(AppSpacing.x4),
            child: Column(
              children: [
                Icon(AppIcons.upload, size: 32),
                const SizedBox(height: AppSpacing.x2),
                const Text('Upload a resume or paste its text'),
                const SizedBox(height: AppSpacing.x3),
                GlassButton(
                  label: 'Choose TXT, PDF, JPG or PNG',
                  icon: AppIcons.resume,
                  style: GlassButtonStyle.secondary,
                  onPressed: _pickResume,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.x3),
          GlassTextField(
            controller: _resume,
            labelText: 'Resume text',
            hintText: 'Paste resume content here',
            maxLines: 8,
          ),
          const SizedBox(height: AppSpacing.x3),
          if (_loading)
            GlassTabBar(
              tabs: const ['Uploading', 'Reading', 'Analyzing'],
              selectedIndex: _step == 'Uploading'
                  ? 0
                  : _step == 'Reading'
                  ? 1
                  : 2,
              onSelected: (_) {},
            )
          else
            GlassButton(
              label: 'Analyze resume',
              icon: AppIcons.aiAssistant,
              onPressed: _analyzeText,
            ),
          if (_result == null) ...[
            const SizedBox(height: AppSpacing.x6),
            EmptyState(
              icon: AppIcons.resume,
              title: 'No resume analysis yet',
              message:
                  'Upload a supported file or paste text, then review the extracted information.',
            ),
          ] else ...[
            const SizedBox(height: AppSpacing.x6),
            _resultView(),
          ],
        ],
      ),
    );
  }
}

class DocumentScannerScreen extends StatefulWidget {
  final AiWorkspaceApi api;
  const DocumentScannerScreen({
    super.key,
    this.api = const DjangoAiWorkspaceApi(),
  });

  @override
  State<DocumentScannerScreen> createState() => _DocumentScannerScreenState();
}

class _DocumentScannerScreenState extends State<DocumentScannerScreen> {
  bool _loading = false;
  Object? _error;
  String _type = 'visiting_card';
  Map<String, dynamic>? _result;
  int? _scanId;
  String? _fileName;

  Future<void> _chooseFile() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      final bytes = file.bytes;
      if (bytes == null) {
        throw StateError('The selected file could not be read.');
      }
      await _scan(bytes, file.name);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _chooseImage(ImageSource source) async {
    try {
      final image = await ImagePicker().pickImage(
        source: source,
        imageQuality: 88,
      );
      if (image == null) return;
      await _scan(await image.readAsBytes(), image.name);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _scan(Uint8List bytes, String fileName) async {
    setState(() {
      _loading = true;
      _error = null;
      _result = null;
      _fileName = fileName;
    });
    try {
      final result = await widget.api.scanDocument(
        bytes: bytes,
        fileName: fileName,
        documentType: _type,
      );
      if (result['status'] != 'draft' || result['scan_id'] == null) {
        throw StateError(
          _text(result['detail']).isEmpty
              ? 'The scan did not return a reviewable draft.'
              : _text(result['detail']),
        );
      }
      if (mounted) {
        setState(() {
          _result = result;
          _scanId = int.tryParse(_text(result['scan_id']));
          _loading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }

  Future<void> _reviewAndSave() async {
    final result = _result;
    final scanId = _scanId;
    if (result == null || scanId == null) return;
    final fields = _map(result['data']);
    final confidenceRaw = _map(result['field_confidence']);
    final confidence = <String, double>{
      for (final entry in confidenceRaw.entries)
        entry.key: (entry.value as num).toDouble(),
    };
    final low = _list(result['low_confidence_fields']).map(_text).toSet();
    final reviewed = await _editReviewFields(
      context,
      fields,
      title: 'Review extracted fields',
      lowConfidence: low,
      confidence: confidence,
    );
    if (reviewed == null || !mounted) return;

    var target = 'customer';
    if (_type == 'resume' || _type == 'id_document') {
      final selected = await showGlassBottomSheet<String>(
        context,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Choose where to save',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: AppSpacing.x3),
            for (final value in ['employee', 'intern'])
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.x2),
                child: GlassButton(
                  label: 'Save to $value',
                  onPressed: () => Navigator.of(context).pop(value),
                ),
              ),
          ],
        ),
      );
      if (selected == null || !mounted) return;
      target = selected;
    }
    final confirmed = await _confirmAction(
      context,
      title: 'Confirm document save',
      message:
          'Save the reviewed ${_type.replaceAll('_', ' ')} fields to $target?',
      confirmLabel: 'Confirm & Save',
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.api.confirmDocument(
        scanId: scanId,
        target: target,
        reviewedData: reviewed,
      );
      if (mounted) {
        setState(() {
          _result = null;
          _scanId = null;
          _loading = false;
        });
        showGlassSnackbar(
          context,
          message: 'Document data saved after confirmation',
          icon: AppIcons.success,
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }

  void _retry() {
    if (_result == null) {
      _chooseFile();
    } else {
      _reviewAndSave();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return ScreenScaffold(
        title: 'Document Scanner',
        body: _loadingList('Scanning and extracting document fields...'),
      );
    }
    if (_error != null) {
      return ScreenScaffold(
        title: 'Document Scanner',
        body: _errorView(_error!, _retry),
      );
    }
    return ScreenScaffold(
      title: 'Document Scanner',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GlassTabBar(
            tabs: const ['Visiting card', 'Invoice', 'Resume', 'ID'],
            selectedIndex: [
              'visiting_card',
              'invoice',
              'resume',
              'id_document',
            ].indexOf(_type),
            onSelected: (index) => setState(() {
              _type = [
                'visiting_card',
                'invoice',
                'resume',
                'id_document',
              ][index];
              _result = null;
              _scanId = null;
            }),
          ),
          const SizedBox(height: AppSpacing.x3),
          GlassContainer(
            blurSigma: AppBlur.subtle,
            padding: const EdgeInsets.all(AppSpacing.x4),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Column(
                  children: [
                    Icon(AppIcons.scanner, size: 38),
                    const SizedBox(height: AppSpacing.x2),
                    const Text('Capture a clear image or choose a PDF'),
                    const SizedBox(height: AppSpacing.x3),
                    Wrap(
                      spacing: AppSpacing.x2,
                      runSpacing: AppSpacing.x2,
                      alignment: WrapAlignment.center,
                      children: [
                        GlassButton(
                          label: 'Camera',
                          icon: AppIcons.camera,
                          onPressed: () => _chooseImage(ImageSource.camera),
                        ),
                        GlassButton(
                          label: 'Gallery',
                          icon: AppIcons.scanner,
                          style: GlassButtonStyle.secondary,
                          onPressed: () => _chooseImage(ImageSource.gallery),
                        ),
                        GlassButton(
                          label: 'Browse',
                          icon: AppIcons.upload,
                          style: GlassButtonStyle.secondary,
                          onPressed: _chooseFile,
                        ),
                      ],
                    ),
                  ],
                ),
                const Positioned.fill(child: ScanLineOverlay()),
              ],
            ),
          ),
          if (_result == null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.x6),
              child: EmptyState(
                icon: AppIcons.scanner,
                title: 'No document scanned',
                message:
                    'Extracted fields will be editable and highlighted for review before saving.',
              ),
            )
          else ...[
            const SizedBox(height: AppSpacing.x3),
            GlassListTile(
              leading: AppIcons.resume,
              title: 'Scan draft ready',
              subtitle: _fileName,
              trailing: GlassBadge(
                text:
                    '${((_map(_result!['ocr'])['average_confidence'] as num?)?.toDouble() ?? 0) * 100 ~/ 1}%',
              ),
            ),
            const SizedBox(height: AppSpacing.x3),
            GlassButton(
              label: 'Review extracted fields',
              icon: AppIcons.edit,
              onPressed: _reviewAndSave,
            ),
          ],
        ],
      ),
    );
  }
}

class AiReportsScreen extends StatefulWidget {
  final AiWorkspaceApi api;
  const AiReportsScreen({super.key, this.api = const DjangoAiWorkspaceApi()});

  @override
  State<AiReportsScreen> createState() => _AiReportsScreenState();
}

class _AiReportsScreenState extends State<AiReportsScreen> {
  bool _loading = true;
  bool _generating = false;
  Object? _error;
  Map<String, dynamic> _metrics = {};
  Map<String, dynamic>? _report;
  int _range = 2;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await widget.api.reportMetrics();
      if (mounted) {
        setState(() {
          final metrics = _map(response['metrics']);
          _metrics = metrics.isEmpty ? response : metrics;
          _loading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }

  List<Map<String, dynamic>> get _monthly {
    final rows = _list(_metrics['monthly_purchase_totals']).map(_map).toList();
    final count = [3, 6, 12][_range];
    return rows.length <= count ? rows : rows.sublist(rows.length - count);
  }

  Future<void> _generateReport() async {
    setState(() {
      _generating = true;
      _error = null;
      _report = null;
    });
    try {
      final report = await widget.api.generateReport(
        jsonEncode({..._metrics, 'monthly_purchase_totals': _monthly}),
      );
      if (mounted) {
        setState(() {
          _report = report;
          _generating = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _generating = false;
        });
      }
    }
  }

  String _reportText() {
    final report = _report;
    if (report == null) return '';
    final sections = _list(report['sections'])
        .map(_map)
        .map(
          (section) =>
              '\n\n${_text(section['heading'])}\n${_text(section['content'])}',
        );
    return '${_text(report['title'])}\n\n${_text(report['summary'])}${sections.join()}';
  }

  Future<void> _saveReport() async {
    if (_report == null) return;
    final confirmed = await _confirmAction(
      context,
      title: 'Save report draft?',
      message:
          'Save this AI-generated report as an editable draft for human review?',
      confirmLabel: 'Save draft',
    );
    if (!confirmed || !mounted) return;
    setState(() => _generating = true);
    try {
      await widget.api.saveDraft(
        _text(_report!['title']).isEmpty
            ? 'AI report'
            : _text(_report!['title']),
        _reportText(),
      );
      if (mounted) {
        showGlassSnackbar(
          context,
          message: 'Report draft saved after confirmation',
          icon: AppIcons.success,
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _shareReport() async {
    final text = _report == null
        ? 'iLOGIC AI report metrics\n${jsonEncode(_metrics)}'
        : _reportText();
    try {
      await SharePlus.instance.share(ShareParams(text: text));
    } catch (error) {
      if (mounted) {
        showGlassSnackbar(
          context,
          message: _safeError(error),
          icon: AppIcons.warning,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return ScreenScaffold(
        title: 'AI Reports Dashboard',
        body: _loadingList('Loading business report metrics...'),
      );
    }
    if (_error != null && _metrics.isEmpty) {
      return ScreenScaffold(
        title: 'AI Reports Dashboard',
        body: _errorView(_error!, _load),
      );
    }
    final totals = _monthly;
    final maxAmount = totals.fold<double>(0, (maxValue, item) {
      final value = (item['amount'] as num?)?.toDouble() ?? 0;
      return value > maxValue ? value : maxValue;
    });
    return ScreenScaffold(
      title: 'AI Reports Dashboard',
      actions: [
        IconButton(
          tooltip: 'Share report',
          onPressed: _shareReport,
          icon: Icon(AppIcons.share),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DashboardGrid(
            children: [
              StatCard(
                icon: AppIcons.customer,
                label: 'Customers',
                value: (_metrics['customer_count'] as num?) ?? 0,
              ),
              StatCard(
                icon: AppIcons.success,
                label: 'Active customers',
                value: (_metrics['active_customer_count'] as num?) ?? 0,
              ),
              StatCard(
                icon: AppIcons.report,
                label: 'Renewals due',
                value: (_metrics['renewals_due_30_days'] as num?) ?? 0,
              ),
              StatCard(
                icon: AppIcons.leadScore,
                label: 'Next month forecast',
                value: (_metrics['forecast_next_month'] as num?) ?? 0,
                prefix: '₹',
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.x4),
          SectionHeader(title: 'Purchase trend'),
          const SizedBox(height: AppSpacing.x2),
          GlassTabBar(
            tabs: const ['3 months', '6 months', '12 months'],
            selectedIndex: _range,
            onSelected: (index) => setState(() => _range = index),
          ),
          const SizedBox(height: AppSpacing.x3),
          GlassContainer(
            blurSigma: AppBlur.subtle,
            padding: const EdgeInsets.all(AppSpacing.x4),
            child: SizedBox(
              height: 230,
              child: totals.isEmpty
                  ? EmptyState(
                      icon: AppIcons.report,
                      title: 'No dated purchases',
                      message:
                          'Recorded purchase dates will appear in this chart.',
                    )
                  : BarChart(
                      BarChartData(
                        maxY: maxAmount <= 0 ? 1 : maxAmount * 1.15,
                        gridData: const FlGridData(show: true),
                        borderData: FlBorderData(show: false),
                        titlesData: const FlTitlesData(
                          topTitles: AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          rightTitles: AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                        ),
                        barGroups: [
                          for (var index = 0; index < totals.length; index++)
                            BarChartGroupData(
                              x: index,
                              barRods: [
                                BarChartRodData(
                                  toY:
                                      (totals[index]['amount'] as num?)
                                          ?.toDouble() ??
                                      0,
                                  width: 18,
                                  borderRadius: BorderRadius.circular(8),
                                  gradient: LinearGradient(
                                    colors: [
                                      context.appPalette.primary,
                                      context.appPalette.accent,
                                    ],
                                    begin: Alignment.bottomCenter,
                                    end: Alignment.topCenter,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                      duration: const Duration(milliseconds: 400),
                    ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.x3),
            GlassListTile(
              leading: AppIcons.warning,
              title: _safeError(_error!),
              trailing: IconButton(
                tooltip: 'Retry',
                onPressed: _load,
                icon: Icon(AppIcons.refresh),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.x4),
          GlassButton(
            label: 'Generate AI report',
            icon: AppIcons.aiAssistant,
            loading: _generating,
            onPressed: _generating ? null : _generateReport,
          ),
          if (_generating)
            const Padding(
              padding: EdgeInsets.all(AppSpacing.x3),
              child: AIProcessingIndicator(label: 'Generating report...'),
            ),
          if (_report != null) ...[
            const SizedBox(height: AppSpacing.x3),
            GlassContainer(
              padding: const EdgeInsets.all(AppSpacing.x4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionHeader(title: _text(_report!['title'])),
                  Text(_text(_report!['summary'])),
                  const SizedBox(height: AppSpacing.x3),
                  GlassButton(
                    label: 'Review & save draft',
                    icon: AppIcons.success,
                    style: GlassButtonStyle.secondary,
                    onPressed: _saveReport,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class EmployeeInsightsScreen extends StatefulWidget {
  final AiWorkspaceApi api;
  final bool? isAdmin;
  const EmployeeInsightsScreen({
    super.key,
    this.api = const DjangoAiWorkspaceApi(),
    this.isAdmin,
  });

  @override
  State<EmployeeInsightsScreen> createState() => _EmployeeInsightsScreenState();
}

class _EmployeeInsightsScreenState extends State<EmployeeInsightsScreen> {
  static const _disclaimer =
      'Insights support decisions; not the sole basis for HR actions.';
  bool _loading = true;
  Object? _error;
  Map<String, dynamic> _performance = {};
  Map<String, dynamic> _attendance = {};
  List<Map<String, dynamic>> _interns = [];

  bool get _isAdmin => widget.isAdmin ?? ApiService.isAdmin;

  @override
  void initState() {
    super.initState();
    if (_isAdmin) {
      _load();
    } else {
      _loading = false;
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.api.predict('employee_performance'),
        widget.api.predict('attendance_analytics'),
        widget.api.interns(),
      ]);
      if (mounted) {
        setState(() {
          _performance = _map(results[0]);
          _attendance = _map(results[1]);
          _interns = (results[2] as List<Map<String, dynamic>>);
          _loading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isAdmin) {
      return ScreenScaffold(
        title: 'Employee Insights',
        body: EmptyState(
          icon: AppIcons.insights,
          title: 'Admin access required',
          message: 'Employee insights are restricted to administrators.',
        ),
      );
    }
    if (_loading) {
      return ScreenScaffold(
        title: 'Employee Insights',
        body: _loadingList('Loading employee insight metrics...'),
      );
    }
    if (_error != null) {
      return ScreenScaffold(
        title: 'Employee Insights',
        body: _errorView(_error!, _load),
      );
    }
    final insufficient =
        _performance['status'] == 'insufficient_data' ||
        _attendance['status'] == 'insufficient_data';
    final insufficientResult = _attendance['status'] == 'insufficient_data'
        ? _attendance
        : _performance;
    final average = (_attendance['mean_percentage'] as num?)?.toDouble() ?? 0;
    final median = (_attendance['median_percentage'] as num?)?.toDouble() ?? 0;
    return ScreenScaffold(
      title: 'Employee Insights',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildDisclaimer(context, _disclaimer),
          const SizedBox(height: AppSpacing.x3),
          if (insufficient)
            EmptyState(
              icon: AppIcons.insights,
              title: 'Insufficient data',
              message:
                  '${_text(insufficientResult['reason'])}. Available ${_text(insufficientResult['available_rows'])} of ${_text(insufficientResult['minimum_rows'])} required records.',
            )
          else ...[
            DashboardGrid(
              children: [
                StatCard(
                  icon: AppIcons.insights,
                  label: 'Mean attendance',
                  value: average,
                  trend: average >= median ? 1 : -1,
                ),
                StatCard(
                  icon: AppIcons.report,
                  label: 'Median attendance',
                  value: median,
                ),
                StatCard(
                  icon: AppIcons.warning,
                  label: 'Below 80%',
                  value: (_attendance['below_80_percent'] as num?) ?? 0,
                  trend: -1,
                ),
                StatCard(
                  icon: AppIcons.employee,
                  label: 'Employee outcomes',
                  value: (_performance['available_rows'] as num?) ?? 0,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.x4),
            SectionHeader(title: 'Recorded intern attendance'),
            if (_interns.isEmpty)
              EmptyState(
                icon: AppIcons.intern,
                title: 'No intern records',
                message:
                    'Intern attendance heat strip will appear when available.',
              )
            else
              for (final intern in _interns.take(30))
                GlassEntrance(
                  index: _interns.indexOf(intern),
                  child: _attendanceTile(context, intern),
                ),
          ],
        ],
      ),
    );
  }

  Widget _attendanceTile(BuildContext context, Map<String, dynamic> intern) {
    final attendance =
        (num.tryParse(_text(intern['attendance_percentage'])) ?? 0).toDouble();
    final color = attendance >= 80
        ? context.appPalette.success
        : attendance >= 60
        ? context.appPalette.warning
        : context.appPalette.danger;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.x2),
      child: GlassContainer(
        blurSigma: 0,
        padding: const EdgeInsets.all(AppSpacing.x3),
        child: Row(
          children: [
            Expanded(child: Text(_text(intern['intern_name']))),
            for (var index = 0; index < 7; index++)
              Container(
                width: 12,
                height: 20,
                margin: const EdgeInsets.only(left: 3),
                decoration: BoxDecoration(
                  color: color.withValues(
                    alpha: index < (attendance / 15).ceil() ? 0.8 : 0.12,
                  ),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            const SizedBox(width: AppSpacing.x2),
            Text('${attendance.toStringAsFixed(0)}%'),
          ],
        ),
      ),
    );
  }
}

class LeadScoringScreen extends StatefulWidget {
  final AiWorkspaceApi api;
  const LeadScoringScreen({super.key, this.api = const DjangoAiWorkspaceApi()});

  @override
  State<LeadScoringScreen> createState() => _LeadScoringScreenState();
}

class _LeadScoringScreenState extends State<LeadScoringScreen> {
  bool _loading = true;
  Object? _error;
  List<_Lead> _leads = [];
  Map<String, dynamic>? _insufficientData;
  String _filter = 'All';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _leads = [];
      _insufficientData = null;
    });
    try {
      final customers = await widget.api.customers();
      final leads = <_Lead>[];
      for (final customer in customers) {
        final features = <String, dynamic>{
          for (final key in [
            'city',
            'business_type',
            'product',
            'lead_source',
            'referral_source',
          ])
            if (customer[key] != null && customer[key].toString().isNotEmpty)
              key: customer[key],
          if (customer['covered_users'] != null)
            'covered_users': customer['covered_users'],
          if (customer['demo_date'] != null)
            'demo_age_days': _daysSince(_text(customer['demo_date'])),
        };
        final score = await widget.api.predict('lead_scoring', features);
        if (score['status'] == 'insufficient_data') {
          _insufficientData = score;
          break;
        }
        leads.add(_Lead(customer, score));
      }
      leads.sort((left, right) => right.score.compareTo(left.score));
      if (mounted) {
        setState(() {
          _leads = leads;
          _loading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }

  int? _daysSince(String date) {
    final parsed = DateTime.tryParse(date);
    return parsed == null ? null : DateTime.now().difference(parsed).inDays;
  }

  String _category(double score) => score >= 0.7
      ? 'Hot'
      : score >= 0.35
      ? 'Warm'
      : 'Cold';

  Color _categoryColor(BuildContext context, String category) {
    final palette = context.appPalette;
    return switch (category) {
      'Hot' => palette.danger,
      'Warm' => palette.warning,
      _ => palette.primary,
    };
  }

  Future<void> _openLead(_Lead lead) async {
    final customer = lead.customer;
    await showGlassBottomSheet<void>(
      context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _text(customer['company_name']),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.x2),
          MetricRing(
            value: lead.score * 100,
            label: 'Lead score',
            color: _categoryColor(context, _category(lead.score)),
          ),
          const SizedBox(height: AppSpacing.x3),
          const Text('Recorded factors used by the model:'),
          for (final key in [
            'status',
            'city',
            'business_type',
            'product',
            'lead_source',
            'referral_source',
            'covered_users',
            'demo_date',
          ])
            if (_text(customer[key]).isNotEmpty)
              GlassListTile(
                title: key.replaceAll('_', ' '),
                subtitle: _text(customer[key]),
              ),
          const SizedBox(height: AppSpacing.x2),
          const Text(
            'Score is a model estimate, not a guarantee. Review customer context before acting.',
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return ScreenScaffold(
        title: 'Customer Lead Scoring',
        body: _loadingList('Scoring customer leads...'),
      );
    }
    if (_error != null) {
      return ScreenScaffold(
        title: 'Customer Lead Scoring',
        body: _errorView(_error!, _load),
      );
    }
    if (_leads.isEmpty) {
      return ScreenScaffold(
        title: 'Customer Lead Scoring',
        body: EmptyState(
          icon: AppIcons.leadScore,
          title: 'No customers to score',
          message: 'Customer records will appear here when available.',
        ),
      );
    }
    if (_insufficientData != null) {
      final response = _insufficientData!;
      return ScreenScaffold(
        title: 'Customer Lead Scoring',
        body: EmptyState(
          icon: AppIcons.leadScore,
          title: 'Insufficient training data',
          message:
              '${_text(response['reason'])}. ${_text(response['available_rows'])}/${_text(response['minimum_rows'])} labeled outcomes are available.',
        ),
      );
    }
    final visible = _filter == 'All'
        ? _leads
        : _leads.where((lead) => _category(lead.score) == _filter).toList();
    return ScreenScaffold(
      title: 'Customer Lead Scoring',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GlassTabBar(
            tabs: const ['All', 'Hot', 'Warm', 'Cold'],
            selectedIndex: ['All', 'Hot', 'Warm', 'Cold'].indexOf(_filter),
            onSelected: (index) =>
                setState(() => _filter = ['All', 'Hot', 'Warm', 'Cold'][index]),
          ),
          const SizedBox(height: AppSpacing.x3),
          if (visible.isEmpty)
            EmptyState(
              icon: AppIcons.leadScore,
              title: 'No leads in this category',
              message: 'Choose another lead temperature filter.',
            )
          else
            for (var index = 0; index < visible.length; index++)
              GlassEntrance(
                index: index,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.x2),
                  child: GlassListTile(
                    leading: AppIcons.customer,
                    title: _text(visible[index].customer['company_name']),
                    subtitle:
                        '${_text(visible[index].customer['city'])} • ${_text(visible[index].customer['product'])}',
                    trailing: GlassBadge(
                      text:
                          '${_category(visible[index].score)} ${(visible[index].score * 100).round()}%',
                      color: _categoryColor(
                        context,
                        _category(visible[index].score),
                      ),
                    ),
                    onTap: () => _openLead(visible[index]),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _Lead {
  final Map<String, dynamic> customer;
  final Map<String, dynamic> prediction;
  double get score => ((prediction['lead_score'] as num?) ?? 0).toDouble();
  const _Lead(this.customer, this.prediction);
}

class VoiceAssistantScreen extends StatefulWidget {
  final AiWorkspaceApi api;
  const VoiceAssistantScreen({
    super.key,
    this.api = const DjangoAiWorkspaceApi(),
  });

  @override
  State<VoiceAssistantScreen> createState() => _VoiceAssistantScreenState();
}

class _VoiceAssistantScreenState extends State<VoiceAssistantScreen> {
  final _speech = stt.SpeechToText();
  final _transcript = TextEditingController();
  bool _listening = false;
  bool _loading = false;
  String _language = 'auto';
  Object? _error;
  Map<String, dynamic>? _proposal;

  @override
  void dispose() {
    _speech.cancel();
    _transcript.dispose();
    super.dispose();
  }

  Future<void> _toggleMic() async {
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    try {
      final available = await _speech.initialize(
        onError: (error) {
          if (mounted) setState(() => _error = StateError(error.errorMsg));
        },
      );
      if (!available) {
        throw StateError(
          'Microphone or speech recognition permission is unavailable. Check app permissions.',
        );
      }
      if (mounted) {
        setState(() {
          _listening = true;
          _error = null;
        });
      }
      await _speech.listen(
        listenOptions: stt.SpeechListenOptions(
          localeId: _language == 'ta'
              ? 'ta_IN'
              : _language == 'en'
              ? 'en_IN'
              : 'en_IN',
        ),
        onResult: (result) {
          if (mounted) {
            setState(() => _transcript.text = result.recognizedWords);
          }
        },
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _listening = false;
        });
      }
    }
  }

  Future<void> _propose() async {
    if (_transcript.text.trim().isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
      _proposal = null;
    });
    try {
      final proposal = await widget.api.voiceCommand(
        _transcript.text.trim(),
        _language,
      );
      if (mounted) {
        setState(() {
          _proposal = proposal;
          _loading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }

  Future<void> _confirmCustomerDraft() async {
    final proposal = _proposal;
    final draftId = _text(proposal?['draft_id']);
    if (proposal == null ||
        draftId.isEmpty ||
        proposal['requires_confirmation'] != true) {
      return;
    }
    final action = _map(proposal['proposed_action']);
    final data = _map(action['data']);
    final reviewed = await _editReviewFields(
      context,
      data,
      title: 'Review customer details',
    );
    if (reviewed == null || !mounted) return;
    final confirmed = await _confirmAction(
      context,
      title: 'Confirm customer creation',
      message:
          'Create this customer using the reviewed fields? No record is saved until you confirm.',
      confirmLabel: 'Create customer',
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.api.confirmVoice(draftId, reviewed);
      if (mounted) {
        setState(() {
          _proposal = null;
          _transcript.clear();
          _loading = false;
        });
        showGlassSnackbar(
          context,
          message: 'Customer saved after confirmation',
          icon: AppIcons.success,
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return ScreenScaffold(
        title: 'Voice Assistant',
        body: _loadingList('Preparing a proposed voice action...'),
      );
    }
    if (_error != null && _proposal == null) {
      return ScreenScaffold(
        title: 'Voice Assistant',
        body: _errorView(_error!, _propose),
      );
    }
    return ScreenScaffold(
      title: 'Voice Assistant',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          GlassTabBar(
            tabs: const ['Auto', 'English', 'தமிழ்'],
            selectedIndex: ['auto', 'en', 'ta'].indexOf(_language),
            onSelected: (index) =>
                setState(() => _language = ['auto', 'en', 'ta'][index]),
          ),
          const SizedBox(height: AppSpacing.x4),
          PulsingMicButton(listening: _listening, onPressed: _toggleMic),
          VoiceWaveform(active: _listening),
          Text(_listening ? 'Listening…' : 'Tap the microphone to speak'),
          const SizedBox(height: AppSpacing.x4),
          GlassTextField(
            controller: _transcript,
            labelText: 'Editable transcript',
            hintText: 'Speech will appear here; edit before proposing',
            maxLines: 4,
          ),
          const SizedBox(height: AppSpacing.x3),
          GlassButton(
            label: 'Analyze transcript',
            icon: AppIcons.aiAssistant,
            onPressed: _propose,
          ),
          if (_proposal == null) ...[
            const SizedBox(height: AppSpacing.x4),
            EmptyState(
              icon: AppIcons.voice,
              title: 'No proposed action',
              message:
                  'Transcript stays editable. Database changes require a separate confirmation.',
            ),
          ] else ...[
            const SizedBox(height: AppSpacing.x4),
            GlassContainer(
              blurSigma: AppBlur.subtle,
              padding: const EdgeInsets.all(AppSpacing.x4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionHeader(title: 'Detected intent'),
                  GlassChip(label: _text(_proposal!['intent'])),
                  const SizedBox(height: AppSpacing.x2),
                  Text(
                    const JsonEncoder.withIndent(
                      '  ',
                    ).convert(_proposal!['proposed_action']),
                  ),
                  if (_proposal!['requires_confirmation'] == true) ...[
                    const SizedBox(height: AppSpacing.x3),
                    GlassButton(
                      label: 'Review & confirm customer save',
                      icon: AppIcons.success,
                      onPressed: _confirmCustomerDraft,
                    ),
                    TextButton(
                      onPressed: () => setState(() => _proposal = null),
                      child: const Text('Cancel proposed action'),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.x3),
            GlassListTile(
              leading: AppIcons.warning,
              title: _safeError(_error!),
              trailing: IconButton(
                tooltip: 'Retry',
                onPressed: _propose,
                icon: Icon(AppIcons.refresh),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class AutomationHistoryScreen extends StatefulWidget {
  final AiWorkspaceApi api;
  final bool? isAdmin;
  const AutomationHistoryScreen({
    super.key,
    this.api = const DjangoAiWorkspaceApi(),
    this.isAdmin,
  });

  @override
  State<AutomationHistoryScreen> createState() =>
      _AutomationHistoryScreenState();
}

class _AutomationHistoryScreenState extends State<AutomationHistoryScreen> {
  bool _loading = true;
  Object? _error;
  List<Map<String, dynamic>> _tasks = [];
  List<Map<String, dynamic>> _workflows = [];
  int _tab = 0;
  String _filter = 'All';
  bool get _isAdmin => widget.isAdmin ?? ApiService.isAdmin;

  @override
  void initState() {
    super.initState();
    if (_isAdmin) {
      _load();
    } else {
      _loading = false;
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.api.taskLogs(),
        widget.api.workflowLogs(),
      ]);
      if (mounted) {
        setState(() {
          _tasks = results[0];
          _workflows = results[1];
          _loading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }

  String _status(Map<String, dynamic> row) =>
      _text(row['status']).toLowerCase();

  Color _statusColor(BuildContext context, String status) {
    final palette = context.appPalette;
    if (status.contains('fail')) return palette.danger;
    if (status.contains('retry')) return palette.warning;
    return palette.success;
  }

  Future<void> _showDetails(Map<String, dynamic> row, bool workflow) async {
    await showGlassBottomSheet<void>(
      context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            workflow ? _text(row['workflow']) : _text(row['task_name']),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.x3),
          GlassChip(label: _text(row['status'])),
          const SizedBox(height: AppSpacing.x3),
          for (final entry in row.entries)
            if (entry.key == 'error' && _text(entry.value).isNotEmpty)
              GlassListTile(
                leading: AppIcons.error,
                title: 'Error',
                subtitle: _safeError(StateError(_text(entry.value))),
              )
            else if (entry.key != 'payload' &&
                entry.key != 'result' &&
                entry.key != 'error')
              GlassListTile(
                title: entry.key.replaceAll('_', ' '),
                subtitle: _text(entry.value),
              ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_isAdmin) {
      return ScreenScaffold(
        title: 'Automation History',
        body: EmptyState(
          icon: AppIcons.automation,
          title: 'Admin access required',
          message: 'Automation logs are restricted to administrators.',
        ),
      );
    }
    if (_loading) {
      return ScreenScaffold(
        title: 'Automation History',
        body: _loadingList('Loading automation logs...'),
      );
    }
    if (_error != null) {
      return ScreenScaffold(
        title: 'Automation History',
        body: _errorView(_error!, _load),
      );
    }
    final rows = _tab == 0 ? _tasks : _workflows;
    final filtered = _filter == 'All'
        ? rows
        : rows
              .where((row) => _status(row).contains(_filter.toLowerCase()))
              .toList();
    return ScreenScaffold(
      title: 'Automation History',
      scrollable: false,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            GlassTabBar(
              tabs: const ['Tasks', 'Workflows'],
              selectedIndex: _tab,
              onSelected: (value) => setState(() {
                _tab = value;
                _filter = 'All';
              }),
            ),
            const SizedBox(height: AppSpacing.x3),
            Wrap(
              spacing: AppSpacing.x2,
              children: [
                for (final filter in ['All', 'Completed', 'Failed', 'Retry'])
                  GlassChip(
                    label: filter,
                    selected: _filter == filter,
                    onTap: () => setState(() => _filter = filter),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.x3),
            if (filtered.isEmpty)
              EmptyState(
                icon: AppIcons.automation,
                title: rows.isEmpty
                    ? 'No ${_tab == 0 ? 'task' : 'workflow'} logs'
                    : 'No matching logs',
                message: 'Run an automation or change the status filter.',
                actionLabel: rows.isEmpty ? null : 'Show all',
                onAction: () => setState(() => _filter = 'All'),
              )
            else
              for (var index = 0; index < filtered.length; index++)
                GlassEntrance(
                  index: index,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.x2),
                    child: GlassListTile(
                      leading: _tab == 0 ? AppIcons.list : AppIcons.automation,
                      title: _tab == 0
                          ? _text(filtered[index]['task_name'])
                          : _text(filtered[index]['workflow']),
                      subtitle:
                          '${_text(filtered[index]['event']).isEmpty ? _text(filtered[index]['started_at']) : _text(filtered[index]['event'])} • ${_text(filtered[index]['status'])}',
                      trailing: GlassBadge(
                        text: _text(filtered[index]['status']),
                        color: _statusColor(context, _status(filtered[index])),
                      ),
                      onTap: () => _showDetails(filtered[index], _tab == 1),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

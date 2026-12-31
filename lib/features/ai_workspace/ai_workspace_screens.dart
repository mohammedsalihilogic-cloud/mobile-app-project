import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:animations/animations.dart';
import 'package:file_picker/file_picker.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/ui/index.dart';
import '../../services/api_service.dart';
import '../../services/wav_encoder.dart';
import 'ai_workspace_api.dart';
import 'voice_activity_detector.dart';
import 'voice_navigation.dart';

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
    RegExp(r'^(Exception|StateError|TimeoutException):\s*'),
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

String? _documentReviewFieldError(String key, String value) {
  if (value.isEmpty) return null;
  final field = key.split('.').last.toLowerCase();
  if (field == 'email' &&
      !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$').hasMatch(value)) {
    return 'Enter a valid email address.';
  }
  if ({
    'phone',
    'whatsapp',
    'alternate_phone',
    'emergency_contact_phone',
  }.contains(field)) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (!RegExp(r'^[+0-9().\-\s]+$').hasMatch(value) ||
        digits.length < 7 ||
        digits.length > 15) {
      return 'Check the phone number; use 7 to 15 digits.';
    }
  }
  if (field.endsWith('_date') || field == 'date_of_birth') {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
      return 'Enter a date as YYYY-MM-DD. Dates are not auto-corrected.';
    }
    final parsed = DateTime.tryParse(value);
    if (parsed == null || parsed.toIso8601String().substring(0, 10) != value) {
      return 'Enter a real calendar date as YYYY-MM-DD.';
    }
  }
  return null;
}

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
  Map<String, String> fieldWarnings = const {},
  String? Function(String field, String value)? validateField,
  List<Map<String, dynamic>> ocrLines = const [],
}) async {
  final controllers = <String, TextEditingController>{
    for (final entry in values.entries)
      entry.key: TextEditingController(
        text: entry.value == null
            ? ''
            : entry.value is String || entry.value is num || entry.value is bool
            ? _text(entry.value)
            : jsonEncode(entry.value),
      ),
  };
  bool isLowConfidence(String field) => lowConfidence.any(
    (candidate) => candidate == field || candidate.startsWith('$field.'),
  );
  final fieldErrors = <String, String>{};
  final result = await showGlassBottomSheet<Map<String, dynamic>>(
    context,
    child: StatefulBuilder(
      builder: (context, setDialogState) => SizedBox(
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
                    if (isLowConfidence(entry.key))
                      GlassChip(
                        label:
                            'Review carefully${confidence[entry.key] == null ? '' : ' • ${(confidence[entry.key]! * 100).round()}% confidence'}',
                        icon: AppIcons.warning,
                      ),
                    if (fieldWarnings[entry.key] != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.x2),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              AppIcons.warning,
                              size: 18,
                              color: context.appPalette.warning,
                            ),
                            const SizedBox(width: AppSpacing.x2),
                            Expanded(
                              child: Text(
                                fieldWarnings[entry.key]!,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: context.appPalette.warning,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: AppSpacing.x1),
                    GlassTextField(
                      controller: entry.value,
                      labelText: entry.key.replaceAll('_', ' '),
                      maxLines: entry.value.text.length > 70 ? 3 : 1,
                      errorText:
                          fieldErrors[entry.key] ??
                          (isLowConfidence(entry.key)
                              ? 'Low confidence'
                              : null),
                    ),
                    const SizedBox(height: AppSpacing.x3),
                  ],
                  if (ocrLines.isNotEmpty) ...[
                    Text(
                      'OCR lines — highlighted lines need checking',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: AppSpacing.x2),
                    for (final line in ocrLines)
                      Builder(
                        builder: (context) {
                          final rawScore = line['confidence'];
                          final score = rawScore is num
                              ? rawScore.toDouble()
                              : 0.0;
                          final low =
                              line['low_confidence'] == true || score < 0.75;
                          return Container(
                            margin: const EdgeInsets.only(
                              bottom: AppSpacing.x2,
                            ),
                            padding: const EdgeInsets.all(AppSpacing.x2),
                            decoration: BoxDecoration(
                              color: low
                                  ? context.appPalette.warning.withValues(
                                      alpha: 0.14,
                                    )
                                  : null,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Expanded(child: Text(_text(line['text']))),
                                const SizedBox(width: AppSpacing.x2),
                                Text('${(score * 100).round()}%'),
                              ],
                            ),
                          );
                        },
                      ),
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
                    final errors = <String, String>{};
                    if (validateField != null) {
                      for (final entry in controllers.entries) {
                        final error = validateField(
                          entry.key,
                          entry.value.text,
                        );
                        if (error != null) errors[entry.key] = error;
                      }
                    }
                    if (errors.isNotEmpty) {
                      setDialogState(() {
                        fieldErrors
                          ..clear()
                          ..addAll(errors);
                      });
                      return;
                    }
                    final reviewed = <String, dynamic>{};
                    for (final entry in controllers.entries) {
                      final source = values[entry.key];
                      final value = entry.value.text;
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
  final ValueChanged<VoiceNavigationIntent>? onNavigate;

  const AiPhase7Hub({
    super.key,
    this.api = const DjangoAiWorkspaceApi(),
    this.onNavigate,
  });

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
      1 => AiAssistantScreen(api: widget.api, onNavigate: widget.onNavigate),
      2 => AiReportsScreen(api: widget.api),
      3 => VoiceAssistantScreen(api: widget.api, onNavigate: widget.onNavigate),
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
  final ValueChanged<VoiceNavigationIntent>? onNavigate;

  const AiAssistantScreen({
    super.key,
    this.api = const DjangoAiWorkspaceApi(),
    this.onNavigate,
  });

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
                  _aiSharedAxisRoute(
                    VoiceAssistantScreen(
                      api: widget.api,
                      onNavigate: widget.onNavigate == null
                          ? null
                          : (intent) {
                              voiceNavigationDebugLog(
                                'AI Assistant forwarding ${intent.action.name} to dashboard',
                              );
                              widget.onNavigate!(intent);
                              if (Navigator.of(context).canPop()) {
                                voiceNavigationDebugLog(
                                  'closing Voice Assistant route after dashboard callback',
                                );
                                Navigator.of(context).pop();
                              }
                            },
                    ),
                  ),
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
  static const _maxUploadBytes = 8 * 1024 * 1024;
  static const _scanPollInterval = Duration(seconds: 2);
  static const _scanPollLimit = Duration(minutes: 7);

  bool _loading = false;
  Object? _error;
  String _type = 'visiting_card';
  Map<String, dynamic>? _result;
  int? _scanId;
  String? _fileName;

  bool get _supportsImageCropper =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<CroppedFile?> _cropImage(String path) => ImageCropper().cropImage(
    sourcePath: path,
    compressFormat: ImageCompressFormat.jpg,
    compressQuality: 100,
    uiSettings: [
      if (defaultTargetPlatform == TargetPlatform.android)
        AndroidUiSettings(
          toolbarTitle: 'Crop & rotate',
          toolbarColor: Theme.of(context).colorScheme.surface,
          toolbarWidgetColor: Theme.of(context).colorScheme.onSurface,
          lockAspectRatio: false,
        ),
      if (defaultTargetPlatform == TargetPlatform.iOS)
        IOSUiSettings(title: 'Crop & rotate'),
    ],
  );

  Future<void> _chooseFile() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
        withReadStream: true,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      if (file.size > _maxUploadBytes) {
        throw StateError('The selected file is too large (maximum 8 MB).');
      }
      var bytes = file.bytes;
      if (bytes == null && file.readStream != null) {
        final builder = BytesBuilder(copy: false);
        await for (final chunk in file.readStream!) {
          builder.add(chunk);
        }
        bytes = builder.takeBytes();
      }
      if (bytes == null) {
        throw StateError('The selected file could not be read.');
      }
      var fileName = file.name;
      final extension = file.name.split('.').last.toLowerCase();
      if (!{'jpg', 'jpeg', 'png', 'pdf'}.contains(extension)) {
        throw StateError('Unsupported file. Choose a JPG, PNG, or PDF.');
      }
      if (extension != 'pdf' && _supportsImageCropper && file.path != null) {
        final cropped = await _cropImage(file.path!);
        if (cropped == null) return;
        bytes = await cropped.readAsBytes();
        fileName = '${file.name.split('.').first}.jpg';
      }
      if (bytes.length > _maxUploadBytes) {
        throw StateError('The selected file is too large (maximum 8 MB).');
      }
      await _scan(bytes, fileName);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _chooseImage(ImageSource source) async {
    try {
      final image = await ImagePicker().pickImage(
        source: source,
        imageQuality: 100,
      );
      if (image == null) return;
      if (!_supportsImageCropper && await image.length() > _maxUploadBytes) {
        throw StateError('The image is too large (maximum 8 MB).');
      }
      final cropped = _supportsImageCropper
          ? await _cropImage(image.path)
          : null;
      if (_supportsImageCropper && cropped == null) return;
      final bytes = cropped == null
          ? await image.readAsBytes()
          : await cropped.readAsBytes();
      if (bytes.length > _maxUploadBytes) {
        throw StateError('The image is too large (maximum 8 MB).');
      }
      final fileName = cropped == null
          ? image.name
          : '${image.name.split('.').first}.jpg';
      await _scan(bytes, fileName);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<Map<String, dynamic>> _waitForScan(
    Map<String, dynamic> response,
  ) async {
    if (response['status'] != 'scanning') return response;
    final scanId = int.tryParse(_text(response['scan_id']));
    if (scanId == null) {
      throw StateError('The server did not return a valid scan ID.');
    }

    final deadline = DateTime.now().add(_scanPollLimit);
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(_scanPollInterval);
      if (!mounted) return response;
      final status = await widget.api.documentScanStatus(scanId);
      switch (_text(status['status'])) {
        case 'draft':
          return status;
        case 'failed':
          throw StateError(
            _text(status['detail']).isEmpty
                ? 'The server could not process this document. Try another image or PDF.'
                : _text(status['detail']),
          );
        case 'scanning':
          break;
        default:
          throw StateError('The scan returned an unexpected server status.');
      }
    }
    throw TimeoutException(
      'The document scan is taking too long. Retry or choose another file.',
    );
  }

  Future<void> _scan(Uint8List bytes, String fileName) async {
    if (!mounted) return;
    final extension = fileName.split('.').last.toLowerCase();
    if (!{'jpg', 'jpeg', 'png', 'pdf'}.contains(extension)) {
      setState(
        () =>
            _error = StateError('Unsupported file. Choose a JPG, PNG, or PDF.'),
      );
      return;
    }
    if (bytes.length > _maxUploadBytes) {
      setState(
        () => _error = StateError(
          'The selected file is too large (maximum 8 MB).',
        ),
      );
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _result = null;
      _fileName = fileName;
    });
    try {
      final accepted = await widget.api.scanDocument(
        bytes: bytes,
        fileName: fileName,
        documentType: _type,
      );
      final result = await _waitForScan(accepted);
      final scanId = int.tryParse(_text(result['scan_id']));
      if (result['status'] != 'draft' || scanId == null) {
        throw StateError(
          _text(result['detail']).isEmpty
              ? 'The scan did not return a reviewable draft.'
              : _text(result['detail']),
        );
      }
      if (mounted) {
        setState(() {
          _result = result;
          _scanId = scanId;
          _loading = false;
        });
      }
      if (mounted) {
        final chooseAnother = await _askForRetakeIfNeeded(result);
        if (mounted && !chooseAnother) await _reviewAndSave();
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

  Future<bool> _askForRetakeIfNeeded(Map<String, dynamic> result) async {
    final warnings = _list(result['warnings']).map(_text).toSet();
    final reasons = <String>[
      if (warnings.contains('image_blurry') ||
          warnings.contains('blurry_or_low_quality_image'))
        'The text may be blurry or difficult to read.',
      if (warnings.contains('image_too_dark')) 'The image may be too dark.',
      if (warnings.contains('image_too_small'))
        'The image may be too small to read clearly.',
    ];
    if (reasons.isEmpty || !mounted) return false;

    final chooseAnother = await showGlassDialog<bool>(
      context,
      title: 'Check image quality',
      content: Text(
        '${reasons.join('\n')}\n\nRetake or choose another file for better results, or review this scan anyway.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Review anyway'),
        ),
        const SizedBox(width: AppSpacing.x2),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Choose another'),
        ),
      ],
    );
    if (chooseAnother == true && mounted) {
      await _chooseFile();
      return true;
    }
    return false;
  }

  Future<void> _reviewAndSave() async {
    final result = _result;
    final scanId = _scanId;
    if (result == null || scanId == null) return;
    final fields = _map(result['data']);
    final confidenceRaw = _map(result['field_confidence']);
    final confidence = <String, double>{};
    for (final entry in confidenceRaw.entries) {
      if (entry.value is num) {
        confidence[entry.key] = (entry.value as num).toDouble();
      }
    }
    final low = _list(result['low_confidence_fields']).map(_text).toSet();
    final fieldWarnings = {
      for (final entry in _map(result['field_warnings']).entries)
        entry.key: _text(entry.value),
    };
    final reviewed = await _editReviewFields(
      context,
      fields,
      title: 'Review extracted fields',
      lowConfidence: low,
      confidence: confidence,
      fieldWarnings: fieldWarnings,
      validateField: _documentReviewFieldError,
      ocrLines: _list(_map(result['ocr'])['lines']).map(_map).toList(),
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
    final ocr = _map(_result?['ocr']);
    final ocrLines = _list(ocr['lines']).map(_map).toList();
    final averageConfidence = ocr['average_confidence'];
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
                text: averageConfidence is num
                    ? '${(averageConfidence * 100).round()}%'
                    : '—',
              ),
            ),
            const SizedBox(height: AppSpacing.x3),
            if (ocrLines.isNotEmpty) ...[
              Text(
                'OCR text — highlighted lines need checking',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: AppSpacing.x2),
              GlassContainer(
                blurSigma: 0,
                padding: const EdgeInsets.all(AppSpacing.x3),
                child: SizedBox(
                  height: 220,
                  child: ListView.separated(
                    itemCount: ocrLines.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.x2),
                    itemBuilder: (context, index) {
                      final line = ocrLines[index];
                      final rawScore = line['confidence'];
                      final score = rawScore is num ? rawScore.toDouble() : 0.0;
                      final lowConfidence =
                          line['low_confidence'] == true || score < 0.75;
                      return Container(
                        padding: const EdgeInsets.all(AppSpacing.x2),
                        decoration: BoxDecoration(
                          color: lowConfidence
                              ? context.appPalette.warning.withValues(
                                  alpha: 0.14,
                                )
                              : null,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _text(line['text']),
                                style: TextStyle(
                                  color: lowConfidence
                                      ? context.appPalette.warning
                                      : null,
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.x2),
                            Text('${(score * 100).round()}%'),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.x3),
            ],
            GlassButton(
              label: 'Review & edit extracted fields',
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
  final ValueChanged<VoiceNavigationIntent>? onNavigate;

  const VoiceAssistantScreen({
    super.key,
    this.api = const DjangoAiWorkspaceApi(),
    this.onNavigate,
  });

  @override
  State<VoiceAssistantScreen> createState() => _VoiceAssistantScreenState();
}

class _VoiceAssistantScreenState extends State<VoiceAssistantScreen> {
  static const _recordingLimit = Duration(seconds: 60);
  static const _recordConfig = RecordConfig(
    encoder: AudioEncoder.pcm16bits,
    sampleRate: 16000,
    numChannels: 1,
    noiseSuppress: true,
    echoCancel: true,
    autoGain: true,
  );

  late final _recorder = AudioRecorder();
  late final _tts = FlutterTts();
  final _activityDetector = VoiceActivitySilenceDetector();
  final _transcript = TextEditingController();
  BytesBuilder _pcm = BytesBuilder(copy: false);
  StreamSubscription<Uint8List>? _audioSubscription;
  Completer<void>? _streamDone;
  Timer? _recordingTimer;
  bool _listening = false;
  bool _processing = false;
  bool _speaking = false;
  bool _recorderUsed = false;
  bool _ttsUsed = false;
  Object? _error;
  String _status = 'Tap the microphone once, speak, then pause.';
  VoidCallback _retryAction = () {};
  Map<String, dynamic>? _proposal;
  String _nameMatchTranscript = '';
  List<Map<String, dynamic>> _nameMatches = [];
  bool _nameMatchesResolved = true;
  VoiceNavigationMatch? _navigationMatch;
  String _speechLanguage = 'en';

  @override
  void dispose() {
    _recordingTimer?.cancel();
    _activityDetector.dispose();
    _audioSubscription?.cancel();
    unawaited(_releaseResources());
    _transcript.dispose();
    super.dispose();
  }

  Future<void> _releaseResources() async {
    if (_recorderUsed) {
      if (await _recorder.isRecording()) await _recorder.cancel();
      await _audioSubscription?.cancel();
      await _recorder.dispose();
    }
    if (_ttsUsed) await _tts.stop();
  }

  Future<void> _toggleMic() async {
    if (_speaking) {
      setState(() => _status = 'Wait until the assistant finishes speaking.');
      return;
    }
    if (_listening) {
      await _stopAndTranscribe();
      return;
    }

    await _startRecording();
  }

  Future<void> _startRecording() async {
    if (_speaking) {
      setState(() => _status = 'Wait until the assistant finishes speaking.');
      return;
    }
    setState(() {
      _processing = true;
      _error = null;
      _proposal = null;
      _nameMatchTranscript = '';
      _nameMatches = [];
      _nameMatchesResolved = true;
      _navigationMatch = null;
      _status = 'Requesting microphone access...';
    });
    try {
      _recorderUsed = true;
      if (!await _recorder.hasPermission()) {
        throw StateError(
          'Microphone permission is unavailable. Check app permissions.',
        );
      }
      _activityDetector.reset();
      _pcm = BytesBuilder(copy: false);
      _transcript.clear();
      final done = Completer<void>();
      _streamDone = done;
      final stream = await _recorder.startStream(_recordConfig);
      _audioSubscription = stream.listen(
        (frame) {
          _pcm.add(frame);
          _activityDetector.addPcm16Frame(frame, _stopAfterSilence);
        },
        onError: (Object error, StackTrace stackTrace) {
          unawaited(_handleRecordingError(error));
        },
        onDone: () {
          if (!done.isCompleted) done.complete();
        },
      );
      if (!mounted) {
        await _recorder.cancel();
        return;
      }
      setState(() {
        _listening = true;
        _processing = false;
        _status = 'Listening. I will stop after 1.5 seconds of silence.';
      });
      _recordingTimer = Timer(_recordingLimit, _stopAtRecordingLimit);
    } catch (error) {
      Object failure = error;
      try {
        if (_recorderUsed && await _recorder.isRecording()) {
          await _recorder.cancel();
        }
      } on Exception catch (cleanupError) {
        failure = StateError('$error; recording cleanup failed: $cleanupError');
      }
      if (mounted) {
        setState(() {
          _error = failure;
          _retryAction = _startRecording;
          _listening = false;
          _processing = false;
          _status = 'Could not start recording.';
        });
      }
    }
  }

  void _stopAfterSilence() {
    voiceNavigationDebugLog(
      'speech silence threshold reached; stopping recorder',
    );
    unawaited(_stopAndTranscribe());
  }

  void _stopAtRecordingLimit() {
    voiceNavigationDebugLog(
      '60-second recording limit reached; stopping recorder',
    );
    unawaited(_stopAndTranscribe());
  }

  Future<void> _handleRecordingError(Object error) async {
    _recordingTimer?.cancel();
    _activityDetector.reset();
    try {
      await _recorder.cancel();
    } on Exception catch (cleanupError) {
      error = StateError('$error; recording cleanup failed: $cleanupError');
    }
    if (mounted) {
      setState(() {
        _error = error;
        _retryAction = _startRecording;
        _listening = false;
        _processing = false;
        _status = 'Recording failed.';
      });
    }
  }

  Future<void> _stopAndTranscribe() async {
    if (!_listening) return;
    _recordingTimer?.cancel();
    _activityDetector.reset();
    setState(() {
      _listening = false;
      _processing = true;
      _error = null;
      _status = 'Processing audio...';
    });
    try {
      await _recorder.stop();
      await _streamDone?.future;
      await _audioSubscription?.cancel();
      _audioSubscription = null;

      final pcm = _pcm.takeBytes();
      if (pcm.isEmpty) {
        throw StateError('No speech detected. Please speak and try again.');
      }
      voiceNavigationDebugLog(
        'sending audio for transcription; language=$_speechLanguage',
      );
      final result = await widget.api.transcribeVoice(
        bytes: pcm16ToWav(pcm),
        fileName: 'voice.wav',
        language: _speechLanguage,
      );
      final recognizedText = _text(result['text']).trim();
      if (recognizedText.isEmpty) {
        throw StateError('No speech detected. Please repeat your request.');
      }
      voiceNavigationDebugLog(
        'transcription complete; language=$_speechLanguage, characters=${recognizedText.length}',
      );
      final nameMatches = _list(
        result['name_matches'],
      ).whereType<Map>().map(_map).toList();
      if (!mounted) return;
      setState(() {
        _transcript.text = recognizedText;
        _nameMatchTranscript = recognizedText;
        _nameMatches = nameMatches;
        _nameMatchesResolved = nameMatches.isEmpty;
        _processing = false;
        _status = nameMatches.isEmpty
            ? 'Speech recognized. Review the transcript below.'
            : 'Possible record names found. Resolve each before continuing.';
      });
      _routeRecognizedNavigation(recognizedText);
    } catch (error) {
      voiceNavigationDebugLog(
        'transcription failed; errorType=${error.runtimeType}',
      );
      if (mounted) {
        setState(() {
          _error = error;
          _retryAction = _startRecording;
          _processing = false;
          _status = 'Could not transcribe the recording.';
        });
      }
    }
  }

  void _onTranscriptChanged(String text) {
    setState(() {
      _nameMatchTranscript = text;
      _nameMatches = [];
      _nameMatchesResolved = true;
      _navigationMatch = null;
    });
  }

  bool _routeRecognizedNavigation(String text) {
    final isStaff = ApiService.isStaff;
    final isAdmin = ApiService.isAdmin;
    final match = VoiceNavigationMatcher.match(
      text,
      isStaff: isStaff,
      isAdmin: isAdmin,
      language: _speechLanguage,
    );
    voiceNavigationDebugLog(
      'intent match status=${match.status.name}, action=${match.intent?.action.name ?? 'none'}',
    );
    voiceNavigationDebugLog(
      'permission check staff=$isStaff, admin=$isAdmin, result=${match.status == VoiceNavigationStatus.denied
          ? 'denied'
          : match.status == VoiceNavigationStatus.matched
          ? 'allowed'
          : 'not-applicable'}',
    );
    if (match.status == VoiceNavigationStatus.notNavigation) return false;

    setState(() {
      _navigationMatch = match;
      _processing = false;
      _status = switch (match.status) {
        VoiceNavigationStatus.matched =>
          'Command understood: ${match.intent?.understoodCommand ?? 'Navigation'}',
        VoiceNavigationStatus.unclear =>
          'Command unclear. Choose from the supported options.',
        VoiceNavigationStatus.denied =>
          'Voice navigation is not available for this account role.',
        VoiceNavigationStatus.notNavigation => _status,
      };
    });

    final intent = match.intent;
    if (match.status != VoiceNavigationStatus.matched || intent == null) {
      return true;
    }
    final onNavigate = widget.onNavigate;
    if (onNavigate == null) {
      voiceNavigationDebugLog('navigation callback missing; staying on Voice');
      return true;
    }
    voiceNavigationDebugLog(
      'invoking navigation callback for ${intent.action.name}',
    );
    onNavigate(intent);
    return true;
  }

  void _submitTranscript(String text) {
    if (_processing || _listening || text.trim().isEmpty) return;
    voiceNavigationDebugLog('transcript submitted for local intent matching');
    _routeRecognizedNavigation(text.trim());
  }

  void _onNameMatchesResolved(String text) {
    if (!mounted) return;
    setState(() {
      _transcript.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
      _nameMatchesResolved = true;
      _status = 'Name selections applied. Review the transcript below.';
    });
  }

  Future<void> _propose() async {
    if (_processing ||
        !_nameMatchesResolved ||
        _transcript.text.trim().isEmpty) {
      return;
    }
    setState(() {
      _processing = true;
      _error = null;
      _proposal = null;
      _status = 'Processing the recognized text...';
    });
    if (_routeRecognizedNavigation(_transcript.text.trim())) return;
    try {
      final proposal = await widget.api.voiceCommand(
        _transcript.text.trim(),
        _speechLanguage,
      );
      if (!mounted) return;
      setState(() {
        _proposal = proposal;
        _navigationMatch = null;
        _processing = false;
        _status = 'Review the response or proposed action below.';
      });
      final action = _map(proposal['proposed_action']);
      final reply = _text(action['reply']).trim();
      if (reply.isNotEmpty) unawaited(_speakReply(reply));
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _retryAction = _propose;
          _processing = false;
          _status = 'Could not process the recognized text.';
        });
      }
    }
  }

  Future<void> _speakReply(String reply) async {
    if (_listening) return;
    _speaking = true;
    if (mounted) {
      setState(() => _status = 'Speaking the response...');
    }
    try {
      _ttsUsed = true;
      await _tts.awaitSpeakCompletion(true);
      await _tts.setLanguage(_speechLanguage == 'ta' ? 'en-IN' : 'en-US');
      await _tts.speak(reply);
    } on Exception catch (error) {
      if (mounted) {
        setState(() {
          _error = StateError(
            'Reply is visible, but speech playback failed: $error',
          );
          _retryAction = () => _speakReply(reply);
          _status = 'Reply is ready; speech playback failed.';
        });
      }
    } finally {
      _speaking = false;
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
      _processing = true;
      _error = null;
      _status = 'Saving the confirmed customer...';
    });
    try {
      await widget.api.confirmVoice(draftId, reviewed);
      if (mounted) {
        setState(() {
          _proposal = null;
          _transcript.clear();
          _processing = false;
          _status = 'Customer saved after confirmation.';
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
          _retryAction = _confirmCustomerDraft;
          _processing = false;
          _status = 'Could not save the confirmed customer.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final proposal = _proposal;
    final action = _map(proposal?['proposed_action']);
    final reply = _text(action['reply']).trim();
    return ScreenScaffold(
      title: 'Voice Assistant',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          PulsingMicButton(
            listening: _listening,
            onPressed: _processing || _speaking ? () {} : _toggleMic,
          ),
          VoiceWaveform(active: _listening),
          const SizedBox(height: AppSpacing.x2),
          const Text('Speech language'),
          IgnorePointer(
            ignoring: _processing || _listening,
            child: Opacity(
              opacity: _processing || _listening ? 0.6 : 1,
              child: GlassTabBar(
                tabs: const ['English', 'Tamil / Tanglish'],
                selectedIndex: _speechLanguage == 'ta' ? 1 : 0,
                onSelected: (index) {
                  setState(() => _speechLanguage = index == 0 ? 'en' : 'ta');
                },
              ),
            ),
          ),
          Text(_status, textAlign: TextAlign.center),
          if (_listening)
            const Text(
              'Stops after 1.5 seconds of silence; 60 seconds maximum.',
            ),
          if (_processing) ...[
            const SizedBox(height: AppSpacing.x2),
            const AIProcessingIndicator(label: 'Please wait'),
          ],
          const SizedBox(height: AppSpacing.x4),
          GlassTextField(
            controller: _transcript,
            labelText: 'Recognized text',
            hintText: _speechLanguage == 'ta'
                ? 'Tamil or Tanglish speech will appear here; review or edit it.'
                : 'Your English speech will appear here; review or edit it.',
            maxLines: 4,
            textInputAction: TextInputAction.done,
            onChanged: _onTranscriptChanged,
            onSubmitted: _submitTranscript,
          ),
          if (_nameMatches.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.x3),
            VoiceNameMatchReview(
              transcript: _nameMatchTranscript,
              matches: _nameMatches,
              onResolved: _onNameMatchesResolved,
            ),
          ],
          const SizedBox(height: AppSpacing.x3),
          GlassButton(
            label: 'Analyze recognized text',
            icon: AppIcons.aiAssistant,
            onPressed:
                _processing ||
                    _listening ||
                    !_nameMatchesResolved ||
                    _transcript.text.trim().isEmpty
                ? null
                : _propose,
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.x3),
            GlassListTile(
              leading: AppIcons.warning,
              title: _safeError(_error!),
              trailing: IconButton(
                tooltip: 'Retry',
                onPressed: _processing ? null : _retryAction,
                icon: Icon(AppIcons.refresh),
              ),
            ),
          ],
          if (_navigationMatch != null) ...[
            const SizedBox(height: AppSpacing.x3),
            _buildVoiceNavigationFeedback(_navigationMatch!),
          ] else if (proposal == null) ...[
            const SizedBox(height: AppSpacing.x4),
            EmptyState(
              icon: AppIcons.voice,
              title: 'No proposed action',
              message:
                  'Review the recognized text before continuing. Changes to records require confirmation.',
            ),
          ] else ...[
            const SizedBox(height: AppSpacing.x4),
            GlassContainer(
              blurSigma: AppBlur.subtle,
              padding: const EdgeInsets.all(AppSpacing.x4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionHeader(
                    title: reply.isEmpty
                        ? 'Detected intent'
                        : 'Assistant reply',
                  ),
                  if (reply.isNotEmpty) ...[
                    Text(reply),
                    const SizedBox(height: AppSpacing.x2),
                    TextButton.icon(
                      onPressed: () => _speakReply(reply),
                      icon: Icon(AppIcons.voice),
                      label: const Text('Speak reply'),
                    ),
                  ],
                  if (reply.isEmpty) ...[
                    GlassChip(label: _text(proposal['intent'])),
                    const SizedBox(height: AppSpacing.x2),
                    Text(
                      const JsonEncoder.withIndent(
                        '  ',
                      ).convert(proposal['proposed_action']),
                    ),
                  ],
                  if (proposal['requires_confirmation'] == true) ...[
                    const SizedBox(height: AppSpacing.x3),
                    GlassButton(
                      label: 'Review & confirm customer save',
                      icon: AppIcons.success,
                      onPressed: _processing ? null : _confirmCustomerDraft,
                    ),
                    TextButton(
                      onPressed: _processing
                          ? null
                          : () => setState(() => _proposal = null),
                      child: const Text('Cancel proposed action'),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildVoiceNavigationFeedback(VoiceNavigationMatch match) {
    final intent = match.intent;
    return GlassContainer(
      blurSigma: AppBlur.subtle,
      padding: const EdgeInsets.all(AppSpacing.x4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: switch (match.status) {
              VoiceNavigationStatus.matched => 'Command understood',
              VoiceNavigationStatus.unclear => 'Choose a supported command',
              VoiceNavigationStatus.denied => 'Navigation unavailable',
              VoiceNavigationStatus.notNavigation => 'Voice navigation',
            },
          ),
          if (intent != null) ...[
            Text('Understood: ${intent.understoodCommand}'),
            const SizedBox(height: AppSpacing.x1),
            Text('Destination: ${intent.destination}'),
            const SizedBox(height: AppSpacing.x3),
            if (widget.onNavigate == null)
              const Text('Open Voice Assistant from the dashboard to navigate.')
            else
              Text(
                'Opening ${intent.destination}...',
                textAlign: TextAlign.center,
              ),
          ] else if (match.status == VoiceNavigationStatus.unclear) ...[
            const Text(
              'I could not identify one destination. Try one of these:',
            ),
            const SizedBox(height: AppSpacing.x2),
            Wrap(
              spacing: AppSpacing.x2,
              runSpacing: AppSpacing.x2,
              children: [
                for (final option in match.options)
                  ActionChip(
                    label: Text(option),
                    onPressed: () {
                      _transcript.text = option;
                      _onTranscriptChanged(option);
                      _routeRecognizedNavigation(option);
                    },
                  ),
              ],
            ),
          ] else
            const Text(
              'Sign in with an authorized staff account to use voice navigation.',
            ),
        ],
      ),
    );
  }
}

class VoiceNameMatchReview extends StatefulWidget {
  final String transcript;
  final List<Map<String, dynamic>> matches;
  final ValueChanged<String> onResolved;

  const VoiceNameMatchReview({
    super.key,
    required this.transcript,
    required this.matches,
    required this.onResolved,
  });

  @override
  State<VoiceNameMatchReview> createState() => _VoiceNameMatchReviewState();
}

class _VoiceNameMatchReviewState extends State<VoiceNameMatchReview> {
  final Map<int, String> _selections = {};

  @override
  void didUpdateWidget(covariant VoiceNameMatchReview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transcript != widget.transcript ||
        !identical(oldWidget.matches, widget.matches)) {
      _selections.clear();
    }
  }

  String _optionKey(Map<String, dynamic> option) =>
      '${_text(option['entity_type'])}:${_text(option['id'])}';

  void _select(int index, String value) {
    setState(() => _selections[index] = value);
    if (_selections.length == widget.matches.length) {
      final resolved = _resolvedTranscript();
      if (resolved != null) widget.onResolved(resolved);
    }
  }

  String? _resolvedTranscript() {
    var transcript = widget.transcript;
    final replacements = <({int start, int end, String name})>[];
    for (var index = 0; index < widget.matches.length; index++) {
      final selection = _selections[index];
      if (selection == null || selection == 'none') continue;
      final match = widget.matches[index];
      final options = _list(match['options']).whereType<Map>().map(_map);
      Map<String, dynamic>? chosen;
      for (final option in options) {
        if (_optionKey(option) == selection) {
          chosen = option;
          break;
        }
      }
      if (chosen == null) return null;
      final start = int.tryParse(_text(match['start']));
      final end = int.tryParse(_text(match['end']));
      if (start == null ||
          end == null ||
          start < 0 ||
          end < start ||
          end > transcript.length ||
          transcript.substring(start, end) != _text(match['recognized_text'])) {
        return null;
      }
      replacements.add((start: start, end: end, name: _text(chosen['name'])));
    }
    replacements.sort((left, right) => right.start.compareTo(left.start));
    for (final replacement in replacements) {
      transcript = transcript.replaceRange(
        replacement.start,
        replacement.end,
        replacement.name,
      );
    }
    return transcript;
  }

  @override
  Widget build(BuildContext context) => GlassContainer(
    blurSigma: AppBlur.subtle,
    padding: const EdgeInsets.all(AppSpacing.x3),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Confirm recognized names'),
        const Text(
          'Choose a matching record or keep the spoken text. Analysis stays '
          'disabled until every name is resolved.',
        ),
        for (var index = 0; index < widget.matches.length; index++) ...[
          const SizedBox(height: AppSpacing.x2),
          Text(
            'Possible ${_text(widget.matches[index]['entity_type'])} name: '
            '“${_text(widget.matches[index]['recognized_text'])}”',
          ),
          DropdownButton<String>(
            isExpanded: true,
            value: _selections[index],
            hint: const Text('Choose a record'),
            items: [
              for (final option in _list(
                widget.matches[index]['options'],
              ).whereType<Map>().map(_map))
                DropdownMenuItem(
                  value: _optionKey(option),
                  child: Text(
                    '${_text(option['name'])} — '
                    '${_text(option['entity_type'])} #${_text(option['id'])}',
                  ),
                ),
              const DropdownMenuItem(
                value: 'none',
                child: Text('None of these; keep the transcript'),
              ),
            ],
            onChanged: (value) {
              if (value != null) _select(index, value);
            },
          ),
        ],
        if (_selections.length == widget.matches.length &&
            _resolvedTranscript() == null)
          const Text(
            'Could not apply a name choice safely. Edit the transcript to continue.',
          ),
      ],
    ),
  );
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

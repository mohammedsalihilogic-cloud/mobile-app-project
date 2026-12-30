import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilogic_mobile_app/core/ui/widgets/glass_button.dart';
import 'package:ilogic_mobile_app/features/ai_workspace/ai_workspace_api.dart';
import 'package:ilogic_mobile_app/features/ai_workspace/ai_workspace_screens.dart';

class _FakeAiWorkspaceApi implements AiWorkspaceApi {
  int chatCalls = 0;
  int resumeCalls = 0;
  int documentConfirmCalls = 0;
  int voiceConfirmCalls = 0;
  int profileSaveCalls = 0;
  int draftSaveCalls = 0;
  Object? resumeError;

  @override
  Future<Map<String, dynamic>> assistantHistory() async => {'items': []};

  @override
  Future<Map<String, dynamic>> chat(
    String message,
    String? conversationId,
  ) async {
    chatCalls++;
    return {
      'reply': 'Fake assistant reply',
      'conversation_id': 'conversation-1',
    };
  }

  @override
  Future<Map<String, dynamic>> analyzeResume(String text) async {
    resumeCalls++;
    if (resumeError != null) throw resumeError!;
    return {
      'summary': 'Reviewed resume summary',
      'skills': ['Dart', 'Flutter'],
      'experience_highlights': ['Built a mobile application'],
      'education': ['Computer Science'],
      'recommendations': ['Review manually'],
    };
  }

  @override
  Future<Map<String, dynamic>> scanDocument({
    required Uint8List bytes,
    required String fileName,
    required String documentType,
  }) async => {
    'status': 'draft',
    'scan_id': 3,
    'ocr': {'text': 'Sample document', 'average_confidence': 0.9},
    'data': {'full_name': 'Ada Lovelace'},
  };

  @override
  Future<Map<String, dynamic>> confirmDocument({
    required int scanId,
    required String target,
    required Map<String, dynamic> reviewedData,
  }) async {
    documentConfirmCalls++;
    return {'status': 'confirmed'};
  }

  @override
  Future<Map<String, dynamic>> voiceCommand(
    String transcript,
    String language,
  ) async => {
    'intent': 'customer_entry',
    'requires_confirmation': true,
    'draft_id': 'draft-1',
    'proposed_action': {
      'type': 'create_customer',
      'data': {
        'company_name': 'Acme Ltd',
        'contact_person': 'Ada Lovelace',
        'phone': '1234567890',
      },
    },
  };

  @override
  Future<Map<String, dynamic>> confirmVoice(
    String draftId,
    Map<String, dynamic> reviewedData,
  ) async {
    voiceConfirmCalls++;
    return {'status': 'confirmed'};
  }

  @override
  Future<Map<String, dynamic>> reportMetrics() async => {
    'customer_count': 3,
    'active_customer_count': 2,
    'renewals_due_30_days': 1,
    'forecast_next_month': 1200,
    'monthly_purchase_totals': [
      {'month': '2026-01', 'amount': 100},
      {'month': '2026-02', 'amount': 200},
    ],
  };

  @override
  Future<Map<String, dynamic>> generateReport(String text) async => {
    'title': 'Generated report',
    'summary': 'Report summary for review',
    'sections': [],
  };

  @override
  Future<Map<String, dynamic>> saveDraft(String title, String content) async {
    draftSaveCalls++;
    return {'id': 1};
  }

  @override
  Future<Map<String, dynamic>> predict(
    String useCase, [
    Map<String, dynamic>? features,
  ]) async {
    if (useCase == 'attendance_analytics') {
      return {
        'status': 'insufficient_data',
        'reason': 'Not enough recorded attendance',
        'available_rows': 1,
        'minimum_rows': 5,
      };
    }
    if (useCase == 'employee_performance') {
      return {'status': 'ok', 'available_rows': 8};
    }
    return {'status': 'ok', 'lead_score': 0.82};
  }

  @override
  Future<List<Map<String, dynamic>>> customers() async => [
    {
      'company_name': 'Acme Ltd',
      'city': 'Chennai',
      'product': 'Support',
      'status': 'active',
    },
  ];

  @override
  Future<List<Map<String, dynamic>>> interns() async => [];

  @override
  Future<List<Map<String, dynamic>>> taskLogs() async => [];

  @override
  Future<List<Map<String, dynamic>>> workflowLogs() async => [];

  @override
  Future<Map<String, dynamic>> saveProfile(
    String target,
    Map<String, dynamic> reviewedData,
  ) async {
    profileSaveCalls++;
    return {'id': 1};
  }
}

Future<void> _pumpScreen(
  WidgetTester tester,
  Widget screen, {
  Size size = const Size(412, 915),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(1.3)),
        child: screen,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  final exception = tester.takeException();
  if (exception != null) debugDumpRenderTree();
  expect(
    exception,
    isNull,
    reason: exception is FlutterError
        ? exception.diagnostics.map((node) => node.toStringDeep()).join('\n')
        : '$exception',
  );
}

void main() {
  testWidgets('assistant sends a prompt to the API and shows its reply', (
    tester,
  ) async {
    final api = _FakeAiWorkspaceApi();
    await _pumpScreen(tester, AiAssistantScreen(api: api));

    await tester.enterText(find.byType(TextField).last, 'Hello assistant');
    await tester.tap(find.byType(GlassButton).last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    expect(api.chatCalls, 1);
    expect(find.text('Fake assistant reply'), findsOneWidget);
  });

  testWidgets('resume analysis displays results without saving a profile', (
    tester,
  ) async {
    final api = _FakeAiWorkspaceApi();
    await _pumpScreen(tester, ResumeAnalyzerScreen(api: api));

    await tester.enterText(find.byType(TextField).first, 'Resume details');
    await tester.ensureVisible(find.text('Analyze resume'));
    await tester.tap(find.text('Analyze resume'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    expect(api.resumeCalls, 1);
    expect(find.textContaining('Reviewed resume summary'), findsOneWidget);
    expect(api.profileSaveCalls, 0);
  });

  testWidgets(
    'resume analysis displays the service error for troubleshooting',
    (tester) async {
      final api = _FakeAiWorkspaceApi()
        ..resumeError = Exception('Local AI service is unavailable.');
      await _pumpScreen(tester, ResumeAnalyzerScreen(api: api));

      await tester.enterText(find.byType(TextField).first, 'Resume details');
      await tester.ensureVisible(find.text('Analyze resume'));
      await tester.tap(find.text('Analyze resume'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));

      expect(
        find.textContaining('Local AI service is unavailable.'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);
    },
  );

  testWidgets('document scanner starts in a review-before-save state', (
    tester,
  ) async {
    final api = _FakeAiWorkspaceApi();
    await _pumpScreen(tester, DocumentScannerScreen(api: api));

    expect(find.text('No document scanned'), findsOneWidget);
    expect(find.text('Visiting card'), findsOneWidget);
    expect(api.documentConfirmCalls, 0);
  });

  testWidgets(
    'reports require confirmation before saving the generated draft',
    (tester) async {
      final api = _FakeAiWorkspaceApi();
      await _pumpScreen(tester, AiReportsScreen(api: api));

      expect(find.text('Customers'), findsOneWidget);
      await tester.ensureVisible(find.text('Generate AI report'));
      await tester.tap(find.text('Generate AI report'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Report summary for review'), findsOneWidget);

      await tester.ensureVisible(find.text('Review & save draft'));
      await tester.tap(find.text('Review & save draft'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(api.draftSaveCalls, 0);
      await tester.tap(find.text('Save draft'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(api.draftSaveCalls, 1);
    },
  );

  testWidgets('insights honor admin access and report insufficient data', (
    tester,
  ) async {
    final api = _FakeAiWorkspaceApi();
    await _pumpScreen(
      tester,
      EmployeeInsightsScreen(api: api, isAdmin: false),
      size: const Size(360, 640),
    );
    expect(find.text('Admin access required'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    await _pumpScreen(
      tester,
      EmployeeInsightsScreen(api: api, isAdmin: true),
      size: const Size(360, 640),
    );
    expect(find.text('Insufficient data'), findsOneWidget);
    expect(
      find.textContaining('Not enough recorded attendance'),
      findsOneWidget,
    );
  });

  testWidgets('lead scoring loads a ranked lead', (tester) async {
    final api = _FakeAiWorkspaceApi();
    await _pumpScreen(tester, LeadScoringScreen(api: api));

    expect(find.text('Acme Ltd'), findsOneWidget);
    expect(find.textContaining('Hot 82%'), findsOneWidget);
  });

  testWidgets('voice-created customer is saved only after confirmation', (
    tester,
  ) async {
    final api = _FakeAiWorkspaceApi();
    await _pumpScreen(
      tester,
      VoiceAssistantScreen(api: api),
      size: const Size(360, 640),
    );

    await tester.enterText(find.byType(TextField).first, 'Create Acme Ltd');
    await tester.ensureVisible(find.text('Analyze transcript'));
    await tester.tap(find.text('Analyze transcript'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('customer_entry'), findsOneWidget);
    expect(api.voiceConfirmCalls, 0);

    await tester.ensureVisible(find.text('Review & confirm customer save'));
    await tester.tap(find.text('Review & confirm customer save'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Continue to confirmation'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(api.voiceConfirmCalls, 0);
    await tester.tap(find.text('Create customer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(api.voiceConfirmCalls, 1);
  });

  testWidgets('automation history is restricted and available to admins', (
    tester,
  ) async {
    final api = _FakeAiWorkspaceApi();
    await _pumpScreen(
      tester,
      AutomationHistoryScreen(api: api, isAdmin: false),
      size: const Size(360, 640),
    );
    expect(find.text('Admin access required'), findsOneWidget);

    await _pumpScreen(
      tester,
      AutomationHistoryScreen(api: api, isAdmin: true),
      size: const Size(360, 640),
    );
    expect(find.text('Tasks'), findsOneWidget);
    expect(find.text('No task logs'), findsOneWidget);
  });

  testWidgets('AI hub adapts across phone and tablet sizes', (tester) async {
    final api = _FakeAiWorkspaceApi();
    for (final size in [
      const Size(360, 640),
      const Size(412, 915),
      const Size(800, 1280),
    ]) {
      await _pumpScreen(tester, AiPhase7Hub(api: api), size: size);
      expect(find.text('AI Workspace'), findsOneWidget);
      if (size.width < 600) {
        expect(find.byType(NavigationRail), findsNothing);
        expect(find.text('Chat'), findsOneWidget);
      } else {
        expect(find.byType(NavigationRail), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    }
  });

  testWidgets('AI hub uses phone navigation in a wider host', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 800);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(360, 800)),
          child: AiPhase7Hub(api: _FakeAiWorkspaceApi()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(NavigationRail), findsNothing);
    expect(find.text('Chat'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

import 'dart:typed_data';

import '../../services/ai_service.dart';
import '../../services/api_service.dart';

abstract interface class AiWorkspaceApi {
  Future<Map<String, dynamic>> assistantHistory();
  Future<Map<String, dynamic>> chat(String message, String? conversationId);
  Future<Map<String, dynamic>> analyzeResume(String text);
  Future<Map<String, dynamic>> transcribeVoice({
    required Uint8List bytes,
    required String fileName,
    required String language,
  });
  Future<Map<String, dynamic>> scanDocument({
    required Uint8List bytes,
    required String fileName,
    required String documentType,
  });
  Future<Map<String, dynamic>> documentScanStatus(int scanId);
  Future<Map<String, dynamic>> confirmDocument({
    required int scanId,
    required String target,
    required Map<String, dynamic> reviewedData,
  });
  Future<Map<String, dynamic>> voiceCommand(String transcript, String language);
  Future<Map<String, dynamic>> confirmVoice(
    String draftId,
    Map<String, dynamic> reviewedData,
  );
  Future<Map<String, dynamic>> reportMetrics();
  Future<Map<String, dynamic>> generateReport(String text);
  Future<Map<String, dynamic>> saveDraft(String title, String content);
  Future<Map<String, dynamic>> predict(
    String useCase, [
    Map<String, dynamic>? features,
  ]);
  Future<List<Map<String, dynamic>>> customers();
  Future<List<Map<String, dynamic>>> interns();
  Future<List<Map<String, dynamic>>> taskLogs();
  Future<List<Map<String, dynamic>>> workflowLogs();
  Future<Map<String, dynamic>> saveProfile(
    String target,
    Map<String, dynamic> reviewedData,
  );
}

class DjangoAiWorkspaceApi implements AiWorkspaceApi {
  const DjangoAiWorkspaceApi();

  static final List<Map<String, dynamic>> _sessionHistory = [];

  @override
  Future<Map<String, dynamic>> assistantHistory() async => {
    'items': List<Map<String, dynamic>>.unmodifiable(_sessionHistory),
  };

  @override
  Future<Map<String, dynamic>> chat(
    String message,
    String? conversationId,
  ) async {
    final result = await AiService.assistantChat(message, conversationId);
    _sessionHistory.insert(0, {
      'message': message,
      'reply': result['reply']?.toString() ?? '',
      'conversation_id': result['conversation_id']?.toString(),
      'created_at': DateTime.now().toIso8601String(),
    });
    if (_sessionHistory.length > 30) _sessionHistory.removeLast();
    return result;
  }

  @override
  Future<Map<String, dynamic>> analyzeResume(String text) =>
      AiService.resumeAnalyze(text);

  @override
  Future<Map<String, dynamic>> transcribeVoice({
    required Uint8List bytes,
    required String fileName,
    required String language,
  }) => AiService.transcribeVoice(
    bytes: bytes,
    fileName: fileName,
    language: language,
  );

  @override
  Future<Map<String, dynamic>> scanDocument({
    required Uint8List bytes,
    required String fileName,
    required String documentType,
  }) => AiService.documentScan(
    bytes: bytes,
    fileName: fileName,
    documentType: documentType,
  );

  @override
  Future<Map<String, dynamic>> documentScanStatus(int scanId) =>
      AiService.documentScanStatus(scanId);

  @override
  Future<Map<String, dynamic>> confirmDocument({
    required int scanId,
    required String target,
    required Map<String, dynamic> reviewedData,
  }) => AiService.confirmDocument(
    scanId: scanId,
    target: target,
    reviewedData: reviewedData,
  );

  @override
  Future<Map<String, dynamic>> voiceCommand(
    String transcript,
    String language,
  ) => AiService.voiceCommand(transcript: transcript, language: language);

  @override
  Future<Map<String, dynamic>> confirmVoice(
    String draftId,
    Map<String, dynamic> reviewedData,
  ) => AiService.confirmVoice(draftId: draftId, reviewedData: reviewedData);

  @override
  Future<Map<String, dynamic>> reportMetrics() => AiService.insights();

  @override
  Future<Map<String, dynamic>> generateReport(String text) =>
      AiService.summarize(text: text, kind: 'report');

  @override
  Future<Map<String, dynamic>> saveDraft(String title, String content) =>
      AiService.saveDraft(action: title, content: content);

  @override
  Future<Map<String, dynamic>> predict(
    String useCase, [
    Map<String, dynamic>? features,
  ]) => ApiService.addData(
    'ml/predict/$useCase',
    features == null ? <String, dynamic>{} : {'features': features},
  );

  @override
  Future<List<Map<String, dynamic>>> customers() async {
    final rows = await ApiService.getCustomers();
    return rows.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  @override
  Future<List<Map<String, dynamic>>> interns() async {
    final rows = await ApiService.getInterns();
    return rows.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  @override
  Future<List<Map<String, dynamic>>> taskLogs() => AiService.taskLogs();

  @override
  Future<List<Map<String, dynamic>>> workflowLogs() => AiService.workflowLogs();

  @override
  Future<Map<String, dynamic>> saveProfile(
    String target,
    Map<String, dynamic> reviewedData,
  ) async {
    final common = <String, dynamic>{
      'phone': reviewedData['phone'],
      'email': reviewedData['email'],
      'college': reviewedData['college'],
      'skills': reviewedData['skills'],
    };
    if (target == 'employee') {
      final code = await ApiService.nextCode('employee');
      return ApiService.addEmployee({
        ...common,
        'employee_name': reviewedData['name'],
        'highest_qualification': reviewedData['qualification'],
        'experience': reviewedData['experience'],
        'employee_code': code,
      });
    }
    final code = await ApiService.nextCode('intern');
    return ApiService.addIntern({
      ...common,
      'intern_name': reviewedData['name'],
      'qualification': reviewedData['qualification'],
      'department': reviewedData['department'],
      'intern_code': code,
    });
  }
}

import 'api_service.dart';
import 'dart:typed_data';

class AiService {
  static Future<Map<String, dynamic>> assistantChat(
    String message,
    String? conversationId,
  ) => ApiService.addData('ai/chat', {
    'message': message,
    'conversation_id': conversationId,
  });

  static Future<Map<String, dynamic>> resumeAnalyze(String text) =>
      ApiService.addData('ai/resume-analyze', {
        'text': text,
      }, timeout: ApiService.aiAnalysisTimeout);

  static Future<Map<String, dynamic>> summarize({
    required String text,
    String kind = 'summary',
  }) => ApiService.addData('ai/summarize', {'text': text, 'kind': kind});

  static Future<Map<String, dynamic>> documentScan({
    required Uint8List bytes,
    required String fileName,
    required String documentType,
  }) => ApiService.multipartData(
    'document-ai/scan',
    fields: {'document_type': documentType, 'process_async': 'true'},
    bytes: bytes,
    fileField: 'file',
    fileName: fileName,
    timeout: ApiService.documentProcessingTimeout,
  );

  static Future<Map<String, dynamic>> documentScanStatus(int scanId) =>
      ApiService.getObjectData('document-ai/scan/$scanId');

  static Future<Map<String, dynamic>> confirmDocument({
    required int scanId,
    required String target,
    required Map<String, dynamic> reviewedData,
  }) => ApiService.addData('document-ai/confirm', {
    'scan_id': scanId,
    'target': target,
    'reviewed_data': reviewedData,
  });

  static Future<Map<String, dynamic>> transcribeVoice({
    required Uint8List bytes,
    required String fileName,
    required String language,
  }) => ApiService.multipartData(
    'voice/transcribe',
    fields: {'language': language},
    bytes: bytes,
    fileField: 'file',
    fileName: fileName,
    timeout: ApiService.voiceTranscriptionTimeout,
  );

  static Future<Map<String, dynamic>> voiceCommand({
    required String transcript,
    required String language,
  }) => ApiService.addData('voice/command', {
    'transcript': transcript,
    'language': language,
  });

  static Future<Map<String, dynamic>> confirmVoice({
    required String draftId,
    required Map<String, dynamic> reviewedData,
  }) => ApiService.addData('voice/confirm', {
    'draft_id': draftId,
    'confirmed': true,
    'reviewed_data': reviewedData,
  });

  static Future<List<Map<String, dynamic>>> taskLogs() async {
    final rows = await ApiService.getData('automation/task-logs');
    return rows.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  static Future<List<Map<String, dynamic>>> workflowLogs() async {
    final rows = await ApiService.getData('automation/n8n/logs');
    return rows.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  static Future<Map<String, dynamic>> mlPredict(
    String useCase,
    Map<String, dynamic> features,
  ) => ApiService.addData('ml/predict/$useCase', {'features': features});
  static Future<List<Map<String, dynamic>>> features() async {
    final rows = await ApiService.getData('ai/features');
    return rows.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  static Future<Map<String, dynamic>> setFeature(
    String feature,
    bool enabled,
  ) => ApiService.patchData('ai/features', {
    'feature': feature,
    'enabled': enabled,
  });

  static Future<Map<String, dynamic>> scheduleReminder({
    required int customerId,
    required String kind,
    required DateTime runAt,
  }) => ApiService.addData('ai/reminders', {
    'customer_id': customerId,
    'kind': kind,
    'run_at': runAt.toIso8601String(),
  });

  static Future<Map<String, dynamic>> search(
    String query, {
    String entity = 'all',
  }) => ApiService.getObjectData('ai/search', {'q': query, 'entity': entity});

  static Future<Map<String, dynamic>> ask(String question) =>
      ApiService.addData('ai/assistant', {'question': question});

  static Future<Map<String, dynamic>> generate({
    required String action,
    String text = '',
    String tone = 'professional',
    int? customerId,
    int? internId,
  }) => ApiService.addData('ai/generate', {
    'action': action,
    'text': text,
    'tone': tone,
    'customer_id': customerId,
    'intern_id': internId,
  });

  static Future<Map<String, dynamic>> insights() =>
      ApiService.getObjectData('ai/insights');

  static Future<Map<String, dynamic>> duplicates(String entity) =>
      ApiService.getObjectData('ai/duplicates', {'entity': entity});

  static Future<List<Map<String, dynamic>>> notifications() async {
    final rows = await ApiService.getData('ai/notifications');
    return rows.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  static Future<Map<String, dynamic>> quotaSettings() =>
      ApiService.getObjectData('ai/usage/quota');

  static Future<Map<String, dynamic>> saveQuotaSettings({
    required int monthlyTokenLimit,
    required List<int> warningPercentages,
    required bool inAppEnabled,
    required bool emailEnabled,
    required bool whatsappEnabled,
    required bool smsEnabled,
    required String whatsappPhone,
    required String smsPhone,
  }) => ApiService.addData('ai/usage/quota', {
    'monthly_token_limit': monthlyTokenLimit,
    'warning_percentages': warningPercentages,
    'in_app_enabled': inAppEnabled,
    'email_enabled': emailEnabled,
    'whatsapp_enabled': whatsappEnabled,
    'sms_enabled': smsEnabled,
    'whatsapp_phone': whatsappPhone,
    'sms_phone': smsPhone,
  });

  static Future<Map<String, dynamic>> markRead(int id) =>
      ApiService.addData('ai/notifications/$id/read', {});

  static Future<Map<String, dynamic>> approveWhatsApp(int id) =>
      ApiService.addData('ai/notifications/$id/approve', {});

  static Future<Map<String, dynamic>> setWhatsAppConsent({
    required int customerId,
    required bool optedIn,
    required String source,
  }) => ApiService.addData('ai/whatsapp/consent', {
    'customer_id': customerId,
    'opted_in': optedIn,
    'consent_source': source,
  });

  static Future<Map<String, dynamic>> saveDraft({
    required String action,
    required String content,
    Map<String, dynamic> sourceContext = const {},
  }) => ApiService.addData('ai/drafts', {
    'action': action,
    'content': content,
    'source_context': sourceContext,
  });

  static Future<Map<String, dynamic>> queueWhatsAppDraft({
    required int customerId,
    required String message,
  }) => ApiService.addData('ai/whatsapp/queue', {
    'customer_id': customerId,
    'message': message,
  });
}

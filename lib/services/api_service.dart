import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

class ApiException implements Exception {
  final String message;
  ApiException(this.message);
  @override
  String toString() => message;
}

class ApiService {
  /// Android emulators reach the host machine through 10.0.2.2.
  /// Physical devices must set API_BASE_URL to the PC's current LAN address.
  static const String _androidEmulatorServer = 'http://10.0.2.2:8000/api';
  static const String _configuredBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
  );

  static String baseUrl = _configuredBaseUrl.isNotEmpty
      ? _configuredBaseUrl
      : kIsWeb
      ? _webServer()
      : _androidEmulatorServer;

  static String _webServer() {
    final host = Uri.base.host;
    final h = (host.isEmpty || host == 'localhost') ? '127.0.0.1' : host;
    return 'http://$h:8000/api';
  }

  static String? _token;
  static String? username;
  static bool isStaff = false;
  static bool isSuperuser = false;
  static bool get isAdmin => isSuperuser;
  static bool get isLoggedIn => _token != null;

  static const _timeout = Duration(seconds: 20);
  static const aiAnalysisTimeout = Duration(minutes: 4);
  static const documentProcessingTimeout = Duration(minutes: 5);
  static const voiceTranscriptionTimeout = Duration(minutes: 3);

  static Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    if (_token != null) 'Authorization': 'Token $_token',
  };

  // Django routes end with "/". Without it a POST/PUT is redirected and fails,
  // so always add the trailing slash here.
  static Uri _uri(String path, [Map<String, String>? query]) {
    final clean = path.endsWith('/') ? path : '$path/';
    return Uri.parse(
      '$baseUrl/$clean',
    ).replace(queryParameters: (query == null || query.isEmpty) ? null : query);
  }

  static MediaType contentTypeForFileName(String fileName) {
    final extension = fileName.split('.').last.toLowerCase();
    return switch (extension) {
      'jpg' || 'jpeg' => MediaType('image', 'jpeg'),
      'png' => MediaType('image', 'png'),
      'pdf' => MediaType('application', 'pdf'),
      'wav' => MediaType('audio', 'wav'),
      'mp3' => MediaType('audio', 'mpeg'),
      'm4a' => MediaType('audio', 'mp4'),
      'ogg' => MediaType('audio', 'ogg'),
      'webm' => MediaType('audio', 'webm'),
      _ => MediaType('application', 'octet-stream'),
    };
  }

  // Turns DRF error bodies into a readable message.
  static String _errorText(http.Response r) {
    try {
      final body = jsonDecode(utf8.decode(r.bodyBytes));
      if (body is Map) {
        if (body['detail'] != null) return body['detail'].toString();
        return body.entries
            .map((e) {
              final v = e.value is List
                  ? (e.value as List).join(', ')
                  : e.value;
              return '${e.key}: $v';
            })
            .join('\n');
      }
      return body.toString();
    } catch (_) {
      return 'Server error (${r.statusCode})';
    }
  }

  static ApiException _timeoutError(Duration timeout, Object error) =>
      ApiException(
        'API request to $baseUrl timed out after ${timeout.inSeconds} seconds. '
        'The server may still be processing; verify Django and Ollama are '
        'running before retrying. ($error)',
      );

  static ApiException _connectionError(Object error) => ApiException(
    'Cannot connect to API at $baseUrl. Ensure Django is running on port 8000. '
    '($error)',
  );

  static Future<http.Response> _send(
    Future<http.Response> Function() call, {
    Duration timeout = _timeout,
  }) async {
    try {
      return await call().timeout(timeout);
    } on TimeoutException catch (e) {
      throw _timeoutError(timeout, e);
    } on http.ClientException catch (e) {
      throw _connectionError(e);
    } on Exception catch (e) {
      throw ApiException('API request failed: $e');
    }
  }

  static dynamic _decode(http.Response r, List<int> okCodes) {
    if (r.statusCode == 401 && _token != null) {
      _token = null;
      throw ApiException('Session expired. Please login again.');
    }
    if (!okCodes.contains(r.statusCode)) throw ApiException(_errorText(r));
    if (r.statusCode == 204 || r.body.isEmpty) return null;
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  // ---------------- auth ----------------
  static Future<void> login(String user, String password) async {
    final r = await _send(
      () => http.post(
        _uri('login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'username': user, 'password': password}),
      ),
    );
    final data = _decode(r, [200]);
    _token = data['token'];
    username = data['username'];
    isStaff = data['is_staff'] == true;
    isSuperuser = data['is_superuser'] == true;
  }

  static Future<void> logout() async {
    try {
      if (_token != null) {
        await http.post(_uri('logout'), headers: _headers).timeout(_timeout);
      }
    } catch (_) {}
    _token = null;
    username = null;
    isStaff = false;
    isSuperuser = false;
  }

  // ---------------- generic CRUD ----------------
  static Future<List<dynamic>> getData(
    String endpoint, [
    Map<String, String>? query,
  ]) async {
    final r = await _send(
      () => http.get(_uri(endpoint, query), headers: _headers),
    );
    return _decode(r, [200]) as List<dynamic>;
  }

  static Future<Map<String, dynamic>> getObjectData(
    String endpoint, [
    Map<String, String>? query,
  ]) async {
    final r = await _send(
      () => http.get(_uri(endpoint, query), headers: _headers),
    );
    return _decode(r, [200]) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> addData(
    String endpoint,
    Map<String, dynamic> data, {
    Duration timeout = _timeout,
  }) async {
    final r = await _send(
      () =>
          http.post(_uri(endpoint), headers: _headers, body: jsonEncode(data)),
      timeout: timeout,
    );
    return _decode(r, [200, 201]) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> updateData(
    String endpoint,
    int id,
    Map<String, dynamic> data,
  ) async {
    final r = await _send(
      () => http.put(
        _uri('$endpoint/$id'),
        headers: _headers,
        body: jsonEncode(data),
      ),
    );
    return _decode(r, [200]) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> patchData(
    String endpoint,
    Map<String, dynamic> data,
  ) async {
    final r = await _send(
      () =>
          http.patch(_uri(endpoint), headers: _headers, body: jsonEncode(data)),
    );
    return _decode(r, [200]) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> patchObjectData(
    String endpoint,
    int id,
    Map<String, dynamic> data,
  ) async {
    final r = await _send(
      () => http.patch(
        _uri('$endpoint/$id'),
        headers: _headers,
        body: jsonEncode(data),
      ),
    );
    return _decode(r, [200]) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> multipartData(
    String endpoint, {
    required Map<String, String> fields,
    required Uint8List bytes,
    required String fileField,
    required String fileName,
    Duration timeout = const Duration(seconds: 120),
  }) async {
    final req = http.MultipartRequest('POST', _uri(endpoint))
      ..fields.addAll(fields);
    if (_token != null) req.headers['Authorization'] = 'Token $_token';
    req.files.add(
      http.MultipartFile.fromBytes(
        fileField,
        bytes,
        filename: fileName,
        contentType: contentTypeForFileName(fileName),
      ),
    );
    try {
      final streamed = await req.send().timeout(timeout);
      final r = await http.Response.fromStream(streamed);
      final okCodes = endpoint == 'document-ai/scan' ? [200, 201, 202] : [200];
      return _decode(r, okCodes) as Map<String, dynamic>;
    } on ApiException {
      rethrow;
    } on TimeoutException catch (e) {
      throw _timeoutError(timeout, e);
    } on http.ClientException catch (e) {
      throw _connectionError(e);
    } on Exception catch (e) {
      throw ApiException('Multipart API request failed: $e');
    }
  }

  static Future<void> deleteData(String endpoint, int id) async {
    final r = await _send(
      () => http.delete(_uri('$endpoint/$id'), headers: _headers),
    );
    _decode(r, [204]);
  }

  // ---------------- admin tools ----------------
  static Future<List<dynamic>> getAdminUsers() => getData('admin/users');
  static Future<Map<String, dynamic>> createAdminUser(
    Map<String, dynamic> data,
  ) => addData('admin/users', data);
  static Future<Map<String, dynamic>> updateAdminUser(
    int id,
    Map<String, dynamic> data,
  ) => patchObjectData('admin/users', id, data);
  static Future<void> deleteAdminUser(int id) => deleteData('admin/users', id);
  static Future<List<dynamic>> getAuditLogs() => getData('admin/audit-logs');

  // ---------------- modules ----------------
  static Future<List<dynamic>> getEmployees() => getData('employees');
  static Future<Map<String, dynamic>> addEmployee(Map<String, dynamic> d) =>
      addData('employees', d);
  static Future<Map<String, dynamic>> updateEmployee(
    int id,
    Map<String, dynamic> d,
  ) => updateData('employees', id, d);
  static Future<void> deleteEmployee(int id) => deleteData('employees', id);

  static Future<List<dynamic>> getCustomers() => getData('customers');
  static Future<Map<String, dynamic>> addCustomer(Map<String, dynamic> d) =>
      addData('customers', d);
  static Future<Map<String, dynamic>> updateCustomer(
    int id,
    Map<String, dynamic> d,
  ) => updateData('customers', id, d);
  static Future<void> deleteCustomer(int id) => deleteData('customers', id);

  static Future<List<dynamic>> getInterns() => getData('interns');
  static Future<Map<String, dynamic>> addIntern(Map<String, dynamic> d) =>
      addData('interns', d);
  static Future<Map<String, dynamic>> updateIntern(
    int id,
    Map<String, dynamic> d,
  ) => updateData('interns', id, d);
  static Future<void> deleteIntern(int id) => deleteData('interns', id);

  static Future<Map<String, dynamic>> scheduleReminder({
    required String kind,
    required int customerId,
    required DateTime runAt,
  }) => addData('ai/reminders', {
    'kind': kind,
    'customer_id': customerId,
    'run_at': runAt.toUtc().toIso8601String(),
  });

  // ---------------- history records ----------------
  static Future<List<dynamic>> getRecords(String entity, int entityId) =>
      getData('records', {'entity': entity, 'entity_id': '$entityId'});

  static Future<Map<String, dynamic>> addRecord(
    String entity,
    int entityId,
    String category,
    String text,
  ) => addData('records', {
    'entity': entity,
    'entity_id': entityId,
    'category': category,
    'text': text,
  });

  static Future<void> deleteRecord(int id) => deleteData('records', id);

  static Future<Map<String, dynamic>> updateRecordText(int id, String text) =>
      patchObjectData('records', id, {'text': text});

  // ---------------- AI auto-fill ----------------
  /// kind = 'employee', 'intern' or 'customer'.
  /// Send a file (resume / visiting card / quotation / invoice), pasted text, or both.
  /// Returns the fields found; "mode" says whether AI or the free parser answered.
  static Future<Map<String, dynamic>> autofill(
    String kind, {
    Uint8List? bytes,
    String fileName = '',
    String text = '',
  }) async {
    final req = http.MultipartRequest('POST', _uri('autofill'))
      ..fields['kind'] = kind;
    if (text.trim().isNotEmpty) req.fields['text'] = text.trim();
    if (bytes != null) {
      req.files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: fileName.isEmpty ? 'file.jpg' : fileName,
        ),
      );
    }
    if (_token != null) req.headers['Authorization'] = 'Token $_token';
    try {
      final streamed = await req.send().timeout(const Duration(seconds: 120));
      final r = await http.Response.fromStream(streamed);
      return _decode(r, [200]) as Map<String, dynamic>;
    } on ApiException {
      rethrow;
    } on Exception catch (e) {
      throw ApiException('Cannot reach server at $baseUrl.\n($e)');
    }
  }

  /// Old name, kept so nothing else breaks.
  static Future<Map<String, dynamic>> parseResume(
    String kind,
    Uint8List bytes,
    String fileName,
  ) => autofill(kind, bytes: bytes, fileName: fileName);

  /// Next free ID from the server, e.g. CLI-007 (kind = customer / employee / intern).
  static Future<String> nextCode(String kind) async {
    final r = await _send(
      () => http.get(_uri('next-code', {'kind': kind}), headers: _headers),
    );
    final data = _decode(r, [200]) as Map<String, dynamic>;
    return (data['code'] ?? '').toString();
  }

  // ---------------- alerts ----------------
  static Future<List<dynamic>> getAlerts() => getData('alerts');
}

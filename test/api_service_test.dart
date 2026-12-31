import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ilogic_mobile_app/services/api_service.dart';

void main() {
  group('ApiService.contentTypeForFileName', () {
    test('provides MIME types accepted by the document scanner', () {
      expect(
        ApiService.contentTypeForFileName('card.jpg').toString(),
        'image/jpeg',
      );
      expect(
        ApiService.contentTypeForFileName('card.JPEG').toString(),
        'image/jpeg',
      );
      expect(
        ApiService.contentTypeForFileName('scan.png').toString(),
        'image/png',
      );
      expect(
        ApiService.contentTypeForFileName('invoice.pdf').toString(),
        'application/pdf',
      );
    });

    test('preserves audio MIME types and uses a safe fallback', () {
      expect(
        ApiService.contentTypeForFileName('recording.mp3').toString(),
        'audio/mpeg',
      );
      expect(
        ApiService.contentTypeForFileName('unknown.bin').toString(),
        'application/octet-stream',
      );
    });
  });

  test(
    'reports request timeouts separately from connection failures',
    () async {
      final originalBaseUrl = ApiService.baseUrl;
      ApiService.baseUrl = 'http://127.0.0.1:8000/api';
      addTearDown(() => ApiService.baseUrl = originalBaseUrl);

      await http.runWithClient(
        () => expectLater(
          ApiService.addData('ai/resume-analyze', {
            'text': 'Resume details',
          }, timeout: const Duration(milliseconds: 1)),
          throwsA(
            isA<ApiException>().having(
              (error) => error.message,
              'message',
              allOf(contains('timed out'), isNot(contains('Cannot connect'))),
            ),
          ),
        ),
        () => MockClient((_) => Completer<http.Response>().future),
      );
    },
  );

  test('accepts queued document scan responses', () async {
    final originalBaseUrl = ApiService.baseUrl;
    ApiService.baseUrl = 'http://127.0.0.1:8000/api';
    addTearDown(() => ApiService.baseUrl = originalBaseUrl);

    final response = await http.runWithClient(
      () => ApiService.multipartData(
        'document-ai/scan',
        fields: const {
          'document_type': 'visiting_card',
          'process_async': 'true',
        },
        bytes: Uint8List.fromList([1, 2, 3]),
        fileField: 'file',
        fileName: 'card.png',
      ),
      () => MockClient(
        (_) async => http.Response('{"scan_id":12,"status":"scanning"}', 202),
      ),
    );

    expect(response['scan_id'], 12);
    expect(response['status'], 'scanning');
  });

  test('reports an unavailable API as a connection failure', () async {
    final originalBaseUrl = ApiService.baseUrl;
    ApiService.baseUrl = 'http://127.0.0.1:8000/api';
    addTearDown(() => ApiService.baseUrl = originalBaseUrl);

    await http.runWithClient(
      () => expectLater(
        ApiService.addData('ai/resume-analyze', {'text': 'Resume details'}),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            allOf(contains('Cannot connect'), isNot(contains('timed out'))),
          ),
        ),
      ),
      () => MockClient((_) async => throw http.ClientException('offline')),
    );
  });
}

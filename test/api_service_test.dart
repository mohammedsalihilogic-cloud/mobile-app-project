import 'package:flutter_test/flutter_test.dart';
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
}

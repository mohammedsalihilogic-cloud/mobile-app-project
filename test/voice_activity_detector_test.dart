import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ilogic_mobile_app/features/ai_workspace/voice_activity_detector.dart';

void main() {
  testWidgets('stops 1.5 seconds after the last speech frame', (tester) async {
    final detector = VoiceActivitySilenceDetector();
    addTearDown(detector.dispose);
    var stopped = false;

    detector.addPcm16Frame(_frame(0), () => stopped = true);
    await tester.pump(const Duration(seconds: 2));
    expect(stopped, isFalse);

    detector.addPcm16Frame(_frame(1200), () => stopped = true);
    await tester.pump(const Duration(seconds: 1));
    detector.addPcm16Frame(_frame(1200), () => stopped = true);
    await tester.pump(const Duration(milliseconds: 1499));
    expect(stopped, isFalse);
    await tester.pump(const Duration(milliseconds: 1));
    expect(stopped, isTrue);
  });
}

Uint8List _frame(int sample) {
  final data = ByteData(8);
  for (var index = 0; index < 4; index++) {
    data.setInt16(index * 2, sample, Endian.little);
  }
  return data.buffer.asUint8List();
}

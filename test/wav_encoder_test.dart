import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ilogic_mobile_app/services/wav_encoder.dart';

void main() {
  test('wraps mono 16 kHz PCM in a valid 16-bit WAV header', () {
    final pcm = Uint8List.fromList([0x34, 0x12, 0xCD, 0xAB]);
    final wav = pcm16ToWav(pcm);
    final header = ByteData.sublistView(wav);

    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    expect(header.getUint16(20, Endian.little), 1);
    expect(header.getUint16(22, Endian.little), 1);
    expect(header.getUint32(24, Endian.little), 16000);
    expect(header.getUint16(34, Endian.little), 16);
    expect(header.getUint32(40, Endian.little), pcm.length);
    expect(wav.sublist(44), pcm);
  });

  test('rejects incomplete PCM samples', () {
    expect(() => pcm16ToWav(Uint8List.fromList([1])), throwsArgumentError);
  });
}

import 'dart:typed_data';

Uint8List pcm16ToWav(
  Uint8List pcm, {
  int sampleRate = 16000,
  int channels = 1,
}) {
  if (pcm.length.isOdd) {
    throw ArgumentError.value(pcm.length, 'pcm.length', 'Must be even.');
  }
  if (sampleRate <= 0 || channels <= 0) {
    throw ArgumentError('Sample rate and channel count must be positive.');
  }

  final header = ByteData(44);
  void writeTag(int offset, String value) {
    for (var index = 0; index < value.length; index++) {
      header.setUint8(offset + index, value.codeUnitAt(index));
    }
  }

  writeTag(0, 'RIFF');
  header.setUint32(4, 36 + pcm.length, Endian.little);
  writeTag(8, 'WAVE');
  writeTag(12, 'fmt ');
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, 1, Endian.little);
  header.setUint16(22, channels, Endian.little);
  header.setUint32(24, sampleRate, Endian.little);
  header.setUint32(28, sampleRate * channels * 2, Endian.little);
  header.setUint16(32, channels * 2, Endian.little);
  header.setUint16(34, 16, Endian.little);
  writeTag(36, 'data');
  header.setUint32(40, pcm.length, Endian.little);

  return Uint8List.fromList([...header.buffer.asUint8List(), ...pcm]);
}

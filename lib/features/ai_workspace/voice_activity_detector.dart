import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

class VoiceActivitySilenceDetector {
  VoiceActivitySilenceDetector({
    this.silenceDuration = const Duration(milliseconds: 1500),
    this.minimumRms = 300,
  });

  final Duration silenceDuration;
  final double minimumRms;
  Timer? _silenceTimer;
  bool _speechDetected = false;

  bool get speechDetected => _speechDetected;

  void addPcm16Frame(Uint8List bytes, void Function() onSilence) {
    final sampleCount = bytes.length ~/ 2;
    if (sampleCount == 0) return;

    final samples = ByteData.sublistView(bytes);
    var sumSquares = 0.0;
    for (var index = 0; index < sampleCount; index++) {
      final sample = samples.getInt16(index * 2, Endian.little);
      sumSquares += sample * sample;
    }
    final rms = math.sqrt(sumSquares / sampleCount);
    if (rms < minimumRms) return;

    _speechDetected = true;
    _silenceTimer?.cancel();
    _silenceTimer = Timer(silenceDuration, onSilence);
  }

  void reset() {
    _silenceTimer?.cancel();
    _silenceTimer = null;
    _speechDetected = false;
  }

  void dispose() => reset();
}

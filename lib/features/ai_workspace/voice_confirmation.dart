import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:record/record.dart';

import '../../services/wav_encoder.dart';
import 'ai_workspace_api.dart';
import 'voice_activity_detector.dart';

enum VoiceSaveAnswer { yes, no, unclear }

VoiceSaveAnswer parseVoiceSaveAnswer(String transcript) {
  final answer = transcript.trim().toLowerCase();
  final yes = RegExp(
    r'\b(yes|yeah|yep|confirm|save|aama|ama|aamam|sari)\b|(?:ஆம்|ஆமாம்|சரி)',
  ).hasMatch(answer);
  final no = RegExp(
    r'\b(no|nope|cancel|illai|illa|vendam|venam)\b|(?:இல்லை|வேண்டாம்)',
  ).hasMatch(answer);
  if (yes == no) return VoiceSaveAnswer.unclear;
  return yes ? VoiceSaveAnswer.yes : VoiceSaveAnswer.no;
}

Future<void> speakVoiceSaveSummary({
  required String summary,
  required String language,
}) async {
  final tts = FlutterTts();
  try {
    await tts.awaitSpeakCompletion(true);
    await tts.setLanguage(language == 'ta' ? 'en-IN' : 'en-US');
    await tts.speak(summary);
  } finally {
    await tts.stop();
  }
}

Future<bool?> showVoiceSaveConfirmation(
  BuildContext context, {
  required String summary,
  required String language,
  AiWorkspaceApi api = const DjangoAiWorkspaceApi(),
}) => showDialog<bool>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _VoiceSaveConfirmationDialog(
    summary: summary,
    language: language,
    api: api,
  ),
);

class _VoiceSaveConfirmationDialog extends StatefulWidget {
  final String summary;
  final String language;
  final AiWorkspaceApi api;

  const _VoiceSaveConfirmationDialog({
    required this.summary,
    required this.language,
    required this.api,
  });

  @override
  State<_VoiceSaveConfirmationDialog> createState() =>
      _VoiceSaveConfirmationDialogState();
}

class _VoiceSaveConfirmationDialogState
    extends State<_VoiceSaveConfirmationDialog> {
  static const _recordingLimit = Duration(seconds: 60);
  static const _recordConfig = RecordConfig(
    encoder: AudioEncoder.pcm16bits,
    sampleRate: 16000,
    numChannels: 1,
    noiseSuppress: true,
    echoCancel: true,
    autoGain: true,
  );

  final _recorder = AudioRecorder();
  final _tts = FlutterTts();
  final _activityDetector = VoiceActivitySilenceDetector();
  BytesBuilder _pcm = BytesBuilder(copy: false);
  StreamSubscription<Uint8List>? _audioSubscription;
  Completer<void>? _streamDone;
  Timer? _recordingTimer;
  bool _speaking = false;
  bool _listening = false;
  bool _processing = false;
  String _status = 'Reading the details before confirmation.';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_speakThenListen());
    });
  }

  Future<void> _speakThenListen() async {
    if (!mounted || _processing || _listening) return;
    setState(() {
      _speaking = true;
      _status = 'Reading the details before confirmation.';
    });
    try {
      await _tts.awaitSpeakCompletion(true);
      await _tts.setLanguage(widget.language == 'ta' ? 'en-IN' : 'en-US');
      final instruction = widget.language == 'ta'
          ? 'Save panna yes sollunga; cancel panna no sollunga.'
          : 'Say yes to save or no to cancel.';
      await _tts.speak('${widget.summary}. $instruction');
    } catch (error) {
      if (mounted) {
        setState(() {
          _status =
              'Speech playback failed: $error. You can still confirm by tap.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _speaking = false);
        await _startRecording();
      }
    }
  }

  Future<void> _startRecording() async {
    if (!mounted || _speaking || _processing || _listening) return;
    try {
      if (!await _recorder.hasPermission()) {
        throw StateError('Microphone permission is unavailable.');
      }
      _activityDetector.reset();
      _pcm = BytesBuilder(copy: false);
      final done = Completer<void>();
      _streamDone = done;
      final stream = await _recorder.startStream(_recordConfig);
      _audioSubscription = stream.listen(
        (frame) {
          _pcm.add(frame);
          _activityDetector.addPcm16Frame(
            frame,
            () => unawaited(_stopAndTranscribe()),
          );
        },
        onError: (Object error, StackTrace stackTrace) {
          unawaited(_stopRecordingAfterError(error));
        },
        onDone: () {
          if (!done.isCompleted) done.complete();
        },
      );
      if (!mounted) {
        await _recorder.cancel();
        return;
      }
      setState(() {
        _listening = true;
        _status = 'Listening for yes or no. You can also tap a choice.';
      });
      _recordingTimer = Timer(
        _recordingLimit,
        () => unawaited(_stopAndTranscribe()),
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _listening = false;
          _status = 'Could not start microphone: $error';
        });
      }
    }
  }

  Future<void> _stopRecordingAfterError(Object error) async {
    _recordingTimer?.cancel();
    _activityDetector.reset();
    try {
      await _recorder.cancel();
      await _audioSubscription?.cancel();
    } catch (cleanupError) {
      error = StateError('$error; recording cleanup failed: $cleanupError');
    }
    if (mounted) {
      setState(() {
        _listening = false;
        _status = 'Recording failed: $error';
      });
    }
  }

  Future<void> _stopAndTranscribe() async {
    if (!_listening || _processing) return;
    _recordingTimer?.cancel();
    _activityDetector.reset();
    setState(() {
      _listening = false;
      _processing = true;
      _status = 'Checking your answer...';
    });
    try {
      await _recorder.stop();
      await _streamDone?.future;
      await _audioSubscription?.cancel();
      _audioSubscription = null;
      final pcm = _pcm.takeBytes();
      if (pcm.isEmpty) throw StateError('No speech detected.');
      final result = await widget.api.transcribeVoice(
        bytes: pcm16ToWav(pcm),
        fileName: 'voice-confirmation.wav',
        language: widget.language,
      );
      final answer = (result['text'] ?? '').toString().trim().toLowerCase();
      if (answer.isEmpty) throw StateError('No speech detected.');
      final parsedAnswer = parseVoiceSaveAnswer(answer);
      if (parsedAnswer != VoiceSaveAnswer.unclear) {
        if (mounted) {
          Navigator.of(context).pop(parsedAnswer == VoiceSaveAnswer.yes);
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        _processing = false;
        _status = 'I could not confirm yes or no. Please answer again.';
      });
      await _speakThenListen();
    } catch (error) {
      if (mounted) {
        setState(() {
          _processing = false;
          _status = 'Could not understand the answer: $error';
        });
      }
    }
  }

  @override
  void dispose() {
    _recordingTimer?.cancel();
    _activityDetector.dispose();
    _audioSubscription?.cancel();
    unawaited(_disposeResources());
    super.dispose();
  }

  Future<void> _disposeResources() async {
    try {
      if (await _recorder.isRecording()) await _recorder.cancel();
      await _recorder.dispose();
      await _tts.stop();
    } catch (error) {
      debugPrint('Voice save confirmation cleanup failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Confirm save'),
    content: Text(_status),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(false),
        child: const Text('No, cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(true),
        child: const Text('Yes, save'),
      ),
      if (!_listening && !_processing)
        TextButton(
          onPressed: _speakThenListen,
          child: const Text('Try voice again'),
        ),
    ],
  );
}

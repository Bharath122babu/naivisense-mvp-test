import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:speech_to_text/speech_to_text.dart';

abstract class VoiceRecognizer {
  Future<bool> initialize({
    required void Function(String) onError,
    required void Function(String) onStatus,
  });
  Future<void> listen(void Function(String) onResult);
  Future<void> stop();
  Future<void> cancel();
}

class DeviceVoiceRecognizer implements VoiceRecognizer {
  final SpeechToText _speech = SpeechToText();
  @override
  Future<bool> initialize({
    required void Function(String) onError,
    required void Function(String) onStatus,
  }) => _speech.initialize(
    onError: (e) => onError(e.errorMsg),
    onStatus: onStatus,
    options: [SpeechToText.androidNoBluetooth],
  );
  @override
  Future<void> listen(void Function(String) onResult) async {
    await _speech.listen(
      onResult: (r) => onResult(r.recognizedWords),
      listenFor: const Duration(seconds: 45),
      pauseFor: const Duration(seconds: 5),
      listenOptions: SpeechListenOptions(
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.dictation,
      ),
    );
  }

  @override
  Future<void> stop() => _speech.stop();
  @override
  Future<void> cancel() => _speech.cancel();
}

final voiceInputProvider = ChangeNotifierProvider<VoiceInputService>(
  (ref) => VoiceInputService(DeviceVoiceRecognizer()),
);

/// Only one recognizer per app. Permission is requested when the user starts it.
/// Audio is handled by the device's speech service; this app stores no audio.
class VoiceInputService extends ChangeNotifier {
  final VoiceRecognizer recognizer;
  VoiceInputService(this.recognizer);
  bool listening = false, busy = false;
  bool _ready = false, _disposed = false, _active = false;
  int _generation = 0;
  void Function(String)? _failure;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> start({
    required void Function(String) onTranscript,
    required void Function(String) onFailure,
  }) async {
    if (busy || listening || _disposed) return;
    final generation = ++_generation;
    _failure = onFailure;
    _active = true;
    busy = true;
    _notify();
    try {
      if (!_ready) {
        _ready = await recognizer.initialize(
          onError: (code) {
            if (!_active || _disposed) return;
            listening = false;
            _failure?.call(
              code.contains('permission')
                  ? 'Microphone or speech permission was denied. You can keep typing.'
                  : code.contains('no_match') || code.contains('speech_timeout')
                  ? 'No speech detected. Try again or type your message.'
                  : 'Voice input is unavailable. Your text is kept; please type or retry.',
            );
            _notify();
          },
          onStatus: (status) {
            if (!_active || _disposed) return;
            listening = status == 'listening';
            _notify();
          },
        );
      }
      if (_disposed || generation != _generation) return;
      if (!_ready) {
        onFailure(
          'Voice input is unavailable or permission was denied. You can keep typing.',
        );
        return;
      }
      listening = true;
      await recognizer.listen((words) {
        if (!_disposed && generation == _generation && words.trim().isNotEmpty)
          onTranscript(words);
      });
    } catch (_) {
      listening = false;
      if (!_disposed && generation == _generation)
        onFailure('Voice input could not start. You can keep typing.');
    } finally {
      if (!_disposed && generation == _generation) {
        busy = false;
        _notify();
      }
    }
  }

  Future<void> stop() async {
    try {
      await recognizer.stop();
    } catch (_) {
      /* Text already received is kept. */
    }
    listening = false;
    _notify();
  }

  Future<void> cancel({bool notify = true}) async {
    ++_generation;
    _active = false;
    _failure = null;
    listening = false;
    busy = false;
    if (notify) _notify();
    try {
      await recognizer.cancel();
    } catch (_) {
      /* No audio fallback/upload. */
    }
  }

  @override
  void dispose() {
    _disposed = true;
    ++_generation;
    _failure = null;
    recognizer.cancel();
    super.dispose();
  }
}

/// Replace the recognizer's partial result instead of repeatedly appending it.
TextEditingValue insertDictation(TextEditingValue before, String transcript) {
  final start = before.selection.isValid
      ? before.selection.start
      : before.text.length;
  final end = before.selection.isValid
      ? before.selection.end
      : before.text.length;
  final prefix = before.text.substring(0, start);
  final suffix = before.text.substring(end);
  final separator = prefix.isNotEmpty && !prefix.endsWith(' ') ? ' ' : '';
  final text = '$prefix$separator$transcript$suffix';
  if (text.length > 10000) return before;
  return TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(
      offset: prefix.length + separator.length + transcript.length,
    ),
  );
}

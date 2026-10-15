import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/services/voice_input_service.dart';

class FakeVoiceRecognizer implements VoiceRecognizer {
  bool available = true;
  Completer<bool>? permission;
  void Function(String)? result;
  void Function(String)? error;
  void Function(String)? status;
  int listens = 0;
  @override
  Future<bool> initialize({
    required void Function(String) onError,
    required void Function(String) onStatus,
  }) async {
    error = onError;
    status = onStatus;
    return permission == null ? available : permission!.future;
  }

  @override
  Future<void> listen(void Function(String) onResult) async {
    listens++;
    result = onResult;
    status?.call('listening');
  }

  @override
  Future<void> stop() async {
    status?.call('done');
  }

  @override
  Future<void> cancel() async {
    status?.call('done');
  }
}

void main() {
  test(
    'partial dictation replaces the partial result and preserves selected text boundaries',
    () {
      const before = TextEditingValue(
        text: 'Ask today',
        selection: TextSelection(baseOffset: 4, extentOffset: 9),
      );
      expect(insertDictation(before, 'Riya').text, 'Ask Riya');
      expect(
        insertDictation(before, 'Riya progress').text,
        'Ask Riya progress',
      );
      expect(insertDictation(before, 'a' * 10001), before);
    },
  );
  test(
    'cancel ignores late speech and preserves the last accepted transcript',
    () async {
      final driver = FakeVoiceRecognizer();
      final voice = VoiceInputService(driver);
      String text = '';
      await voice.start(
        onTranscript: (s) => text = s,
        onFailure: (_) => fail('Unexpected voice error'),
      );
      driver.result!('Review Asha');
      expect(text, 'Review Asha');
      await voice.cancel();
      driver.result!('Late result from old child');
      expect(text, 'Review Asha');
      expect(voice.listening, false);
      voice.dispose();
    },
  );
  test(
    'denied permission never listens and returns an actionable typed fallback',
    () async {
      final driver = FakeVoiceRecognizer()..available = false;
      final voice = VoiceInputService(driver);
      String? error;
      await voice.start(
        onTranscript: (_) => fail('Permission denied'),
        onFailure: (s) => error = s,
      );
      expect(driver.listens, 0);
      expect(error, contains('typing'));
      expect(voice.busy, false);
      voice.dispose();
    },
  );
  test(
    'cancelling during permission prompt does not begin a stale recording',
    () async {
      final driver = FakeVoiceRecognizer()..permission = Completer<bool>();
      final voice = VoiceInputService(driver);
      final pending = voice.start(
        onTranscript: (_) => fail('Stale recording'),
        onFailure: (_) => fail('Stale failure'),
      );
      await voice.cancel();
      driver.permission!.complete(true);
      await pending;
      expect(driver.listens, 0);
      voice.dispose();
    },
  );
}

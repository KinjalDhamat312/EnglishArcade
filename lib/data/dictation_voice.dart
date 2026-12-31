import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../domain/dictation/dictation_session.dart';
import '../domain/dictation/voice_option.dart';
import 'clear_voice.dart';
import 'feedback_service.dart';

/// Device speech for dictation. Unlike game sounds, failures are reported to the player.
class DictationVoice extends Speaker {
  DictationVoice(this._voiceId);

  final String? Function() _voiceId;
  late final FlutterTts _tts = FlutterTts()
    ..setCompletionHandler(() => _finish())
    ..setErrorHandler((message) {
      final text = '$message'.toLowerCase();
      // Stopping on purpose is reported as an error by some browsers.
      if (!text.contains('cancel') && !text.contains('interrupt')) _finish(StateError(text));
    });
  Completer<void>? _pending;
  bool _interrupted = false;

  /// Changes on every stop, so speech that was still being set up never starts.
  int _generation = 0;

  /// Each platform has its own scale for "normal speed".
  @visibleForTesting
  static double rateFor(double speed, {required bool web, required TargetPlatform platform}) {
    if (web) return speed;
    // The Android plugin doubles the value it is given.
    if (platform == TargetPlatform.android) return speed * 0.5;
    // Apple rates are not linear: 0.5 is normal and small steps change a lot.
    return switch (speed) {
      0.5 => 0.35,
      0.75 => 0.43,
      1.25 => 0.54,
      1.5 => 0.58,
      _ => 0.5,
    };
  }

  @override
  void prime() {
    // Safari only allows speech that first starts from a tap.
    if (kIsWeb) unawaited(_tts.speak(' ').then((_) {}, onError: (_) {}));
  }

  @override
  Future<void> speak(String text, double speed) async {
    final generation = _generation;
    // Speaking again too soon after stopping is silently ignored by browsers.
    if (_interrupted) {
      _interrupted = false;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    await useVoice(_tts, _voiceId());
    await _tts.setSpeechRate(rateFor(speed, web: kIsWeb, platform: defaultTargetPlatform));
    if (generation != _generation) return;
    final done = _pending = Completer<void>();
    done.future.ignore();
    if (await _tts.speak(text) == 0) throw StateError('The voice did not start');
    final words = text.split(' ').length;
    await done.future.timeout(Duration(seconds: 8 + (words / speed).ceil()));
  }

  @override
  Future<void> stop() async {
    _generation++;
    if (_pending != null) {
      _interrupted = true;
      _finish();
    }
    try {
      await _tts.stop();
    } catch (error) {
      debugPrint('Speech could not be stopped: $error');
    }
  }

  @override
  Future<List<VoiceOption>> voices() => loadVoices(_tts);

  @override
  void release() {
    unawaited(_tts.setSpeechRate(FeedbackService.wordRate).then((_) {}, onError: (_) {}));
  }

  void _finish([Object? error]) {
    final done = _pending;
    _pending = null;
    if (done == null || done.isCompleted) return;
    error == null ? done.complete() : done.completeError(error);
  }
}

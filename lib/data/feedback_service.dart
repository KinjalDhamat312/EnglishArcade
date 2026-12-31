import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../domain/progress.dart';
import 'clear_voice.dart';

enum Sfx { shoot, explode, miss, wrong, power, win, lose }

enum Buzz { light, medium, heavy }

/// Sound, music, voice and vibration. Failures here never interrupt the game.
class FeedbackService {
  FeedbackService(this._settings);

  /// Speed for single words. Dictation borrows the voice and restores this.
  static const wordRate = kIsWeb ? 0.9 : 0.5;

  final Settings Function() _settings;
  final Map<Sfx, AudioPool> _pools = {};
  late final AudioPlayer _music = AudioPlayer();
  late final FlutterTts _voice = FlutterTts();
  bool _musicWanted = false;

  Future<void> init() async {
    await _guard(() => AudioPlayer.global.setAudioContext(
          AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build(),
        ));
    for (final sfx in Sfx.values) {
      await _guard(() async {
        _pools[sfx] = await AudioPool.create(
          source: AssetSource('audio/${sfx.name}.wav'),
          maxPlayers: sfx == Sfx.shoot ? 4 : 2,
        );
      });
    }
    await _guard(() => _music.setReleaseMode(ReleaseMode.loop));
    await _guard(() async {
      await _voice.setLanguage('en-US');
      await _voice.setSpeechRate(wordRate);
    });
  }

  void play(Sfx sfx, {double volume = 0.7}) {
    if (!_settings().sound) return;
    unawaited(_guard(() async => _pools[sfx]?.start(volume: volume)));
  }

  void say(String word) {
    if (!_settings().voice) return;
    unawaited(_guard(() async {
      await _voice.stop();
      await useVoice(_voice, _settings().voiceId);
      await _voice.speak(word);
    }));
  }

  void buzz(Buzz strength) {
    if (!_settings().vibration) return;
    unawaited(_guard(() => switch (strength) {
          Buzz.light => HapticFeedback.selectionClick(),
          Buzz.medium => HapticFeedback.mediumImpact(),
          Buzz.heavy => HapticFeedback.heavyImpact(),
        }));
  }

  void startMusic() {
    _musicWanted = true;
    syncMusic();
  }

  void stopMusic() {
    _musicWanted = false;
    syncMusic();
  }

  /// Applies the current music setting.
  void syncMusic() {
    unawaited(_guard(() async {
      if (_musicWanted && _settings().music) {
        await _music.play(AssetSource('audio/music.wav'), volume: 0.35);
      } else {
        await _music.stop();
      }
    }));
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      debugPrint('Feedback unavailable: $error');
    }
  }
}

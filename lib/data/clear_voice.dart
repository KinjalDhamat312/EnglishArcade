import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../domain/dictation/voice_option.dart';

List<VoiceOption> _cache = const [];

/// The voices on this device. Browsers may need a moment before they list any.
Future<List<VoiceOption>> loadVoices(FlutterTts tts) async {
  if (_cache.isNotEmpty) return _cache;
  final raw = await tts.getVoices as List? ?? const [];
  return _cache = englishVoices([
    for (final voice in raw) {for (final e in (voice as Map).entries) '${e.key}': '${e.value ?? ''}'},
  ]);
}

/// Switches to the chosen voice, or to a clear default when there is no choice
/// or that voice has been removed.
Future<void> useVoice(FlutterTts tts, String? id) async {
  await tts.setLanguage('en-US');
  // Android and iOS already pick a good default. Browsers pick the first voice
  // in the alphabet, which can be a novelty one such as "Albert".
  if (id == null && !kIsWeb) return;
  try {
    final voices = await loadVoices(tts);
    final voice = voices.where((v) => v.id == id).firstOrNull ?? (kIsWeb ? voices.firstOrNull : null);
    if (voice != null) await tts.setVoice(voice.platform);
  } catch (error) {
    debugPrint('Voice could not be chosen: $error');
  }
}

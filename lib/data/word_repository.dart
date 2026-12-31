import 'dart:convert';

import 'package:flutter/services.dart';

import '../domain/word.dart';

/// Meaning languages, as (own name, English name). To add one: ship
/// `assets/words/<code>.json`, list it here, and bundle a font for its script.
const supportedLanguages = {
  'hi': ('हिन्दी', 'Hindi'),
  'gu': ('ગુજરાતી', 'Gujarati'),
};

class WordRepository {
  const WordRepository(this._bundle);

  final AssetBundle _bundle;

  Future<Map<Tier, List<Word>>> load(String language) async {
    final meanings =
        (jsonDecode(await _bundle.loadString('assets/words/$language.json')) as Map).cast<String, String>();
    return {
      for (final tier in Tier.values)
        tier: parseTier(tier, await _bundle.loadString('assets/words/${tier.name}.json'), meanings),
    };
  }

  static List<Word> parseTier(Tier tier, String source, Map<String, String> meanings) {
    final entries = (jsonDecode(source) as List).cast<Map<String, dynamic>>();
    final byMeaning = <String, List<String>>{};
    for (final e in entries) {
      byMeaning.putIfAbsent(meanings[e['id']]!, () => []).add(e['en'] as String);
    }
    return [
      for (final e in entries)
        Word(
          id: e['id'] as String,
          en: e['en'] as String,
          meaning: meanings[e['id']]!,
          tier: tier,
          accepted: {
            ...(e['also'] as List? ?? const []).cast<String>(),
            // Words sharing a meaning always accept each other.
            ...byMeaning[meanings[e['id']]!]!.where((en) => en != e['en']),
          }.toList(),
        ),
    ];
  }
}

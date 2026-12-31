import 'dart:io';
import 'dart:convert';

import 'package:word_shooter/data/feedback_service.dart';
import 'package:word_shooter/data/word_repository.dart';
import 'package:word_shooter/domain/progress.dart';
import 'package:word_shooter/domain/run_plan.dart';
import 'package:word_shooter/domain/word.dart';

String readWords(String name) => File('assets/words/$name.json').readAsStringSync();

String readPassages() => File('assets/passages/passages.json').readAsStringSync();

Map<String, String> meanings(String language) => (jsonDecode(readWords(language)) as Map).cast<String, String>();

LevelCatalog realCatalog([String language = 'hi']) => LevelCatalog({
      for (final tier in Tier.values) tier: WordRepository.parseTier(tier, readWords(tier.name), meanings(language)),
    });

Word testWord(String en, {List<String> accepted = const []}) =>
    Word(id: en, en: en, meaning: 'm-$en', tier: Tier.easy, accepted: accepted);

class SilentFeedback extends FeedbackService {
  SilentFeedback() : super(Settings.new);

  final List<String> spoken = [];

  @override
  void play(Sfx sfx, {double volume = 0.7}) {}
  @override
  void say(String word) => spoken.add(word);
  @override
  void buzz(Buzz strength) {}
  @override
  void syncMusic() {}
}

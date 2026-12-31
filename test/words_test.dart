import 'package:flutter_test/flutter_test.dart';
import 'package:word_shooter/data/word_repository.dart';
import 'package:word_shooter/domain/progress.dart';
import 'package:word_shooter/domain/run_plan.dart';
import 'package:word_shooter/domain/run_session.dart';
import 'package:word_shooter/domain/word.dart';

import 'helpers.dart';

void main() {
  final catalog = realCatalog();

  test('every tier fills whole levels with valid, unique words', () {
    final seen = <String>{};
    for (final tier in Tier.values) {
      final words = catalog.tierWords(tier);
      expect(words, isNotEmpty);
      expect(words.length % LevelCatalog.wordsPerLevel, 0, reason: tier.name);
      for (final w in words) {
        expect(seen.add(w.id), isTrue, reason: '${w.id} is repeated');
        expect(w.en, matches(RegExp(r'^[a-z]+$')));
        expect(w.en.length, inInclusiveRange(tier.minLetters, tier.maxLetters), reason: w.en);
      }
    }
    expect(meanings('hi').keys.toSet(), seen);
  });

  test('every word has a meaning in every language, in its own script', () {
    final scripts = {'hi': RegExp(r'^[\u0900-\u097F\s-]+$'), 'gu': RegExp(r'^[\u0A80-\u0AFF\s-]+$')};
    expect(scripts.keys, supportedLanguages.keys);
    for (final MapEntry(key: code, value: script) in scripts.entries) {
      expect(meanings(code).keys.toSet(), meanings('hi').keys.toSet());
      meanings(code).forEach((id, meaning) => expect(meaning, matches(script), reason: '$code $id'));
    }
  });

  test('words sharing a meaning accept each other', () {
    final all = [...catalog.allWords, ...realCatalog('gu').allWords];
    for (final a in all) {
      for (final b in all) {
        if (a.id != b.id && a.tier == b.tier && a.meaning == b.meaning) {
          expect(a.accepted, contains(b.en));
        }
      }
    }
  });

  test('adding 18 words adds one level and leaves progress alone', () {
    final words = catalog.tierWords(Tier.easy);
    final progress = Progress()
      ..stars['easy:10'] = 3
      ..recordCorrect(words.first, Stage.master, 1);
    final grown = LevelCatalog({
      Tier.easy: [...words, for (var i = 0; i < 18; i++) testWord('new${String.fromCharCode(97 + i)}')],
    });

    expect(grown.levelCount(Tier.easy), catalog.levelCount(Tier.easy) + 1);
    for (var level = 1; level <= catalog.levelCount(Tier.easy); level++) {
      expect(grown.levelWords(Tier.easy, level), catalog.levelWords(Tier.easy, level));
    }
    expect(progress.isUnlocked(Tier.easy, 11), isTrue);
    expect(progress.words[words.first.id]!.mastered, isTrue);
  });

  test('100 levels per tier work without code changes', () {
    final many = LevelCatalog({Tier.easy: [for (var i = 0; i < 1800; i++) testWord('w$i')]});
    expect(many.levelCount(Tier.easy), 100);
    expect(many.level(Tier.easy, 100, Progress(), 1).waves.last.tasks, hasLength(6));
  });

  test('a remix of the weakest words follows the last written level', () {
    final progress = Progress();
    final weak = catalog.tierWords(Tier.easy)[40];
    for (var i = 0; i < 4; i++) {
      progress.recordMiss(weak, 1);
    }
    final last = catalog.level(Tier.easy, catalog.levelCount(Tier.easy), progress, 1);
    final remix = catalog.next(last, progress, 1);
    expect(remix.mode, RunMode.remix);
    expect(remix.waves.first.tasks.map((t) => t.word), contains(weak));
    expect(catalog.next(remix, progress, 1).level, remix.level + 1);
  });

  test('words failed in level 1, even in its final wave, come back in level 2 until passed', () {
    final progress = Progress();
    final session = RunSession(catalog.level(Tier.easy, 1, progress, 1), progress, today: 1);
    final words = catalog.levelWords(Tier.easy, 1);
    final failed = {words[3], words[8], words[17]};
    while (true) {
      while (!session.queue.isComplete) {
        final spawn = session.queue.next()!;
        final active = spawn.layers.first;
        if (session.isLastWave && failed.contains(active.word) && session.failsOf(active.word) == 0) {
          active.word == words[3] ? session.answeredWithHelp(spawn, active) : session.landed(spawn, active);
          continue;
        }
        session
          ..answered(active)
          ..destroyed(spawn, active.word);
      }
      if (session.isLastWave) break;
      session.nextWave();
    }
    List<Word> review(RunPlan plan) => [for (final t in plan.waves.last.tasks.skip(18)) t.word];

    final two = catalog.next(session.plan, progress, 1);
    expect(review(two), hasLength(8));
    expect(review(two).take(3).toSet(), failed);
    expect(review(two).toSet().difference(words.toSet()), isEmpty);

    // Passing one in level 2 takes it off the list; the others stay on it.
    RunSession(two, progress, today: 1).answered(ActiveWord(words[3], Stage.master));
    expect(progress.toReview, {words[8].id, words[17].id});
    expect(Progress.fromJson(progress.toJson()).toReview, progress.toReview);
  });

  test('level structure: 2 waves of 9, a final wave, and a boss every 10th level', () {
    final progress = Progress();
    for (final w in catalog.levelWords(Tier.easy, 1)) {
      progress.recordCorrect(w, Stage.master, 1);
    }
    final two = catalog.level(Tier.easy, 2, progress, 2);
    expect(two.waves.map((w) => w.tasks.length), [9, 9, 26]);
    expect(catalog.level(Tier.easy, 10, progress, 2).waves, hasLength(4));
  });
}

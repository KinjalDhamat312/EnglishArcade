import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:word_shooter/domain/combat.dart';
import 'package:word_shooter/domain/cosmetics.dart';
import 'package:word_shooter/domain/difficulty.dart';
import 'package:word_shooter/domain/progress.dart';
import 'package:word_shooter/domain/run_session.dart';
import 'package:word_shooter/domain/streaks.dart';
import 'package:word_shooter/domain/wave.dart';
import 'package:word_shooter/domain/word.dart';

import 'helpers.dart';

void main() {
  group('typing', () {
    test('the English is never shown before it is typed', () {
      for (final stage in Stage.values) {
        final active = ActiveWord(testWord('cloud'), stage);
        expect(active.hint, '·····');
        active.type('c');
        expect((active.typed, active.hint), ('c', '····'));
      }
    });

    test('help shows the rest of the answer', () {
      final active = ActiveWord(testWord('cloud'), Stage.learn)
        ..type('c')
        ..helped = true;
      expect(active.hint, 'loud');
    });

    test('wrong letters are ignored and synonyms are accepted', () {
      final active = ActiveWord(testWord('happy', accepted: ['glad']), Stage.master);
      expect(active.type('x'), isFalse);
      for (final c in 'glad'.split('')) {
        expect(active.type(c), isTrue);
      }
      expect(active.isComplete, isTrue);
      expect(active.answer, 'glad');
    });
  });

  group('wave queue', () {
    WaveQueue learnQueue(int words) => WaveQueue(
          WaveSpec(WaveKind.learn, '', [
            for (var i = 0; i < words; i++) WaveTask(testWord('w$i'), start: Stage.learn, end: Stage.recall),
          ]),
          random: Random(1),
        );

    test('each word is learned, then recalled', () {
      final queue = learnQueue(6);
      final stages = <String, List<Stage>>{};
      var shown = 0;
      while (!queue.isComplete) {
        final spawn = queue.next()!;
        if (++shown == 6) expect(stages, hasLength(5), reason: 'all 6 words come before any repeat');
        stages.putIfAbsent(spawn.layers.first.word.id, () => []).add(spawn.layers.first.stage);
        queue.destroyed(spawn);
      }
      expect(stages, hasLength(6));
      expect(stages.values, everyElement([Stage.learn, Stage.recall]));
    });

    test('a missed word needs no extra passes and returns after 4-6 other words', () {
      final queue = WaveQueue(
        WaveSpec(WaveKind.finalMix, '', [
          for (var i = 0; i < 8; i++) WaveTask(testWord('w$i'), start: Stage.master, end: Stage.master),
        ]),
        random: Random(3),
      );
      final missed = queue.next()!;
      final id = missed.layers.first.word.id;
      queue.returnLater(missed);
      var others = 0;
      while (true) {
        final spawn = queue.next()!;
        if (spawn.layers.first.word.id == id) {
          queue.destroyed(spawn);
          break;
        }
        others++;
        queue.destroyed(spawn);
      }
      expect(others, inInclusiveRange(4, 6));
      expect(queue.remaining, 8 - others - 1);
    });

    test('nemesis has two layers and is done once beaten', () {
      final queue = WaveQueue(WaveSpec(WaveKind.finalMix, '', [
        WaveTask(testWord('foe'), start: Stage.master, end: Stage.master, isNemesis: true),
      ]));
      final first = queue.next()!;
      expect(first.layers, hasLength(2));
      queue.returnLater(first);
      queue.destroyed(queue.next()!);
      expect(queue.isComplete, isTrue);
    });
  });

  group('combat', () {
    test('clearing heals by word length up to the cap; landing costs untyped letters', () {
      final c = Combat()..clearWord(5);
      expect(c.hp, 25);
      expect(c.land(3).damage, 3);
      expect((c.hp, c.combo), (22, 0));
      for (var i = 0; i < 10; i++) {
        c.clearWord(5);
      }
      expect(c.hp, Combat.maxHp);
      expect(c.land(99).isDead, isTrue);
    });

    test('combo powers arrive at 5, 10, 20 and 30', () {
      final c = Combat();
      final powers = {for (var i = 1; i <= 30; i++) i: c.clearWord(3)};
      expect(powers[10], Power.freeze);
      expect(powers[20], Power.shield);
      expect(powers[30], Power.supernova);
      expect(powers.values.whereType<Power>(), hasLength(3));
      expect(c.multiplier, 2);
      final hp = c.hp;
      expect(c.land(5).shielded, isTrue);
      expect((c.hp, c.combo), (hp, 30));
    });
  });

  group('daily streak', () {
    // Monday of a week.
    final monday = dayNumber(DateTime(2026, 12, 28));

    test('grows once per day and resets after a long gap', () {
      final s = DailyStreak();
      expect(s.record(monday), isTrue);
      expect(s.record(monday), isFalse);
      s.record(monday + 1);
      expect(s.current, 2);
      s.record(monday + 5);
      expect((s.current, s.best), (1, 2));
    });

    test('one missed day a week is forgiven', () {
      final s = DailyStreak()..record(monday);
      expect(s.visible(monday + 2), 1);
      s.record(monday + 2);
      expect(s.current, 2);
      expect(s.visible(monday + 4), 0);
      s.record(monday + 4);
      expect(s.current, 1);
    });

    test('the free skip returns the next week', () {
      final s = DailyStreak()
        ..record(monday)
        ..record(monday + 2);
      for (var d = 3; d <= 6; d++) {
        s.record(monday + d);
      }
      s.record(monday + 8);
      expect(s.current, 7);
    });

    test('calendar days cross month and year ends', () {
      expect(dayNumber(DateTime(2027, 1, 1)) - dayNumber(DateTime(2026, 12, 31, 23, 59)), 1);
      expect(weekNumber(monday), weekNumber(monday - 1) + 1);
    });
  });

  test('perfect streak ignores replays of perfect levels', () {
    final s = PerfectStreak()
      ..record(stars: 3, previousStars: 0)
      ..record(stars: 3, previousStars: 3);
    expect(s.current, 1);
    s.record(stars: 2, previousStars: 0);
    expect((s.current, s.best), (0, 1));
  });

  test('speed rises with level and is capped', () {
    for (final tier in Tier.values) {
      final falls = [for (var l = 1; l <= 100; l++) Difficulty.forLevel(tier, l).fallSeconds];
      for (var i = 1; i < falls.length; i++) {
        expect(falls[i], lessThan(falls[i - 1]));
      }
      expect(falls.last, greaterThan(10));
    }
  });

  test('three misses make a nemesis, and beating it earns a trophy', () {
    final p = Progress();
    final w = testWord('foe');
    for (var i = 0; i < 3; i++) {
      p.recordMiss(w, 1);
    }
    expect(p.words['foe']!.isNemesis, isTrue);
    p.recordNemesisBeaten(w);
    expect(p.words['foe']!.isNemesis, isFalse);
    expect(p.trophies, {'foe'});
  });

  test('progress survives saving', () {
    final p = Progress()
      ..stars['easy:1'] = 3
      ..recordCorrect(testWord('cat'), Stage.master, 9)
      ..equipped['trail'] = 'comet'
      ..checkpoint = const Checkpoint(levelKey: 'easy:2', wave: 2, score: 50, misses: 1, restarts: 0)
      ..daily.record(100);
    p.settings.music = false;
    final json = jsonEncode(p.toJson());
    expect(jsonEncode(Progress.fromJson(jsonDecode(json) as Map<String, dynamic>).toJson()), json);
  });

  test('locked looks cannot be equipped', () {
    final p = Progress()..equipped['trail'] = 'aurora';
    expect(equipped(p, CosmeticSlot.trail).id, 'gold');
    p.daily.best = 60;
    expect(equipped(p, CosmeticSlot.trail).id, 'aurora');
  });

  group('session', () {
    final catalog = realCatalog();

    test('0 HP restarts only the current wave', () {
      final session = RunSession(catalog.level(Tier.easy, 1, Progress(), 1), Progress(), today: 1);
      while (!session.queue.isComplete) {
        final spawn = session.queue.next()!;
        session.answered(spawn.layers.first);
        session.destroyed(spawn, spawn.layers.first.word);
      }
      session.nextWave();
      Landing? last;
      while (last == null || !last.isDead) {
        final spawn = session.queue.next()!;
        last = session.landed(spawn, spawn.layers.first);
      }
      session.restartWave();
      expect((session.waveIndex, session.combat.hp, session.restarts), (1, Combat.startHp, 1));
    });

    test('missing a brand-new word costs 1 HP and no star; later misses cost full', () {
      final progress = Progress();
      final session = RunSession(catalog.level(Tier.advanced, 1, progress, 1), progress, today: 1);
      final spawn = session.queue.next()!;
      final word = spawn.layers.first;
      expect(session.landed(spawn, word).damage, 1);
      expect(session.misses, 0);
      expect(session.landed(spawn, ActiveWord(word.word, Stage.learn)).damage, word.word.en.length);
      expect(session.misses, 1);
    });

    test('a word answered with help earns nothing and must be passed later', () {
      final progress = Progress();
      final session = RunSession(catalog.level(Tier.easy, 1, progress, 1), progress, today: 1);
      final before = session.queue.remaining;
      final spawn = session.queue.next()!;
      final word = spawn.layers.first..helped = true;
      session
        ..hitLetter(helped: true)
        ..answeredWithHelp(spawn, word);
      expect(session.queue.remaining, before);
      expect((session.combat.score, session.combat.combo, session.combat.hp), (0, 0, Combat.startHp));
      expect(progress.words[word.word.id]!.correct, 0);
    });

    test('every level has 18 words, and a passed word appears exactly twice', () {
      final session = RunSession(catalog.level(Tier.easy, 3, Progress(), 1), Progress(), today: 1);
      final shown = <String, int>{};
      while (true) {
        while (!session.queue.isComplete) {
          final spawn = session.queue.next()!;
          final active = spawn.layers.first;
          shown.update(active.word.id, (n) => n + 1, ifAbsent: () => 1);
          session
            ..answered(active)
            ..destroyed(spawn, active.word);
          if (shown.length < 9) expect(shown.values, everyElement(1));
        }
        if (session.isLastWave) break;
        session.nextWave();
      }
      expect(shown, hasLength(18));
      expect(shown.values, everyElement(2));
    });

    test('failing one word 4 times, by miss or help, is game over', () {
      final progress = Progress();
      final session = RunSession(catalog.level(Tier.easy, 1, progress, 1), progress, today: 1)..nextWave();
      final spawn = session.queue.next()!;
      final word = spawn.layers.first;
      session
        ..landed(spawn, word)
        ..answeredWithHelp(spawn, word)
        ..landed(spawn, word);
      expect((session.failsOf(word.word), session.lostTo), (3, null));
      expect(progress.checkpoint, isNotNull);
      session.answeredWithHelp(spawn, word);
      expect(session.lostTo, word.word);
      expect(session.missedWords, [word.word]);
      expect(progress.checkpoint, isNull, reason: 'the level restarts from its first wave');
    });

    test('a level resumes at its checkpoint', () {
      final progress = Progress();
      final plan = catalog.level(Tier.easy, 1, progress, 1);
      RunSession(plan, progress, today: 1)
        ..combat.score = 77
        ..nextWave();
      final resumed = RunSession(plan, progress, today: 1, resume: progress.checkpoint);
      expect((resumed.waveIndex, resumed.combat.score), (1, 77));
      final other = catalog.level(Tier.medium, 1, progress, 1);
      expect(RunSession(other, progress, today: 1, resume: progress.checkpoint).waveIndex, 0);
    });

    test('daily mission uses the most urgent words and never ends early', () {
      final progress = Progress();
      final weak = catalog.tierWords(Tier.advanced)[5];
      for (var i = 0; i < 3; i++) {
        progress.recordMiss(weak, 1);
      }
      final plan = catalog.daily(progress, 2);
      expect(plan.waves.single.tasks.first.word, weak);
      expect(plan.waves.single.tasks.first.isNemesis, isTrue);
      final session = RunSession(plan, progress, today: 2);
      for (var i = 0; i < 20; i++) {
        final spawn = session.queue.next()!;
        expect(session.landed(spawn, spawn.layers.first).isDead, isFalse);
      }
    });

    test('endless uses only mastered words', () {
      final progress = Progress();
      for (final w in catalog.tierWords(Tier.easy).take(12)) {
        progress.recordCorrect(w, Stage.master, 1);
      }
      progress.recordCorrect(catalog.tierWords(Tier.easy)[20], Stage.recall, 1);
      expect(catalog.canPlayEndless(progress), isTrue);
      expect(catalog.endless(progress).waves.single.tasks, hasLength(12));
    });
  });
}

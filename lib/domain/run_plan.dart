import 'dart:math';

import 'progress.dart';
import 'wave.dart';
import 'word.dart';

enum RunMode { tutorial, level, remix, daily, endless }

/// A complete game, ready to play.
class RunPlan {
  const RunPlan({required this.mode, required this.tier, required this.level, required this.title, required this.waves});

  final RunMode mode;
  final Tier tier;

  /// Level number, or remix number for a remix.
  final int level;
  final String title;
  final List<WaveSpec> waves;

  bool get isLevel => mode == RunMode.level || mode == RunMode.remix;
  String get key => mode == RunMode.remix ? 'remix:${tier.name}:$level' : levelKey(tier, level);
}

/// Turns ordered word lists into levels. Level count comes only from list length.
class LevelCatalog {
  LevelCatalog(this._words);

  static const wordsPerLevel = 18;
  static const wordsPerWave = 9;
  static const reviewWords = 8;
  static const bossEvery = 10;
  static const bossWords = 6;
  static const endlessMinimum = 10;
  static const dailySeconds = 120;

  final Map<Tier, List<Word>> _words;

  List<Word> tierWords(Tier tier) => _words[tier] ?? const [];
  Iterable<Word> get allWords => Tier.values.expand(tierWords);
  int levelCount(Tier tier) => tierWords(tier).length ~/ wordsPerLevel;
  bool isBossLevel(int level) => level % bossEvery == 0;

  List<Word> levelWords(Tier tier, int level) =>
      tierWords(tier).sublist((level - 1) * wordsPerLevel, level * wordsPerLevel);

  RunPlan level(Tier tier, int level, Progress progress, int today) => _build(
        mode: RunMode.level,
        tier: tier,
        level: level,
        title: '${tier.label} · Level $level',
        words: levelWords(tier, level),
        start: Stage.learn,
        progress: progress,
        today: today,
      );

  /// Extra levels after the last written one, made from the weakest words.
  RunPlan remix(Tier tier, int number, Progress progress, int today) => _build(
        mode: RunMode.remix,
        tier: tier,
        level: number,
        title: '${tier.label} · Remix $number',
        words: _mostUrgent(tierWords(tier), progress, today).take(wordsPerLevel).toList(),
        start: Stage.recall,
        progress: progress,
        today: today,
      );

  /// What comes after a finished level: the next one, or a remix. Never null.
  RunPlan next(RunPlan done, Progress progress, int today) {
    if (done.mode == RunMode.level && done.level < levelCount(done.tier)) {
      return level(done.tier, done.level + 1, progress, today);
    }
    final number = done.mode == RunMode.remix ? done.level : progress.remixesCleared[done.tier.name] ?? 0;
    return remix(done.tier, number + 1, progress, today);
  }

  /// The same game from the start.
  RunPlan again(RunPlan plan, Progress progress, int today) => switch (plan.mode) {
        RunMode.level => level(plan.tier, plan.level, progress, today),
        RunMode.remix => remix(plan.tier, plan.level, progress, today),
        RunMode.daily => daily(progress, today),
        RunMode.endless => endless(progress),
        RunMode.tutorial => tutorial(),
      };

  RunPlan _build({
    required RunMode mode,
    required Tier tier,
    required int level,
    required String title,
    required List<Word> words,
    required Stage start,
    required Progress progress,
    required int today,
  }) {
    final ids = {for (final w in words) w.id};
    final seen = tierWords(tier).where((w) => progress.words.containsKey(w.id) && !ids.contains(w.id));
    // Failed words first, then the ones closest to being forgotten.
    final urgent = _mostUrgent(seen, progress, today);
    final review = [
      ...urgent.where((w) => progress.toReview.contains(w.id)),
      ...urgent.where((w) => !progress.toReview.contains(w.id)),
    ].take(reviewWords).toList();
    final nemesis = review.where((w) => progress.words[w.id]!.isNemesis).firstOrNull;
    final waves = <WaveSpec>[
      for (var i = 0; i < words.length; i += wordsPerWave)
        WaveSpec(WaveKind.learn, 'Wave ${i ~/ wordsPerWave + 1}', [
          for (final w in words.sublist(i, min(i + wordsPerWave, words.length)))
            WaveTask(w, start: start, end: start),
        ]),
      WaveSpec(WaveKind.finalMix, 'Final wave', [
        for (final w in words) WaveTask(w, start: Stage.master, end: Stage.master),
        for (final w in review) WaveTask(w, start: Stage.master, end: Stage.master, isNemesis: w == nemesis),
      ]),
      if (mode == RunMode.level && isBossLevel(level))
        WaveSpec(WaveKind.boss, 'Boss', [
          for (final w in _mostMissed(tier, level, progress).take(bossWords))
            WaveTask(w, start: Stage.master, end: Stage.master),
        ]),
    ];
    return RunPlan(mode: mode, tier: tier, level: level, title: title, waves: waves);
  }

  List<Word> _mostMissed(Tier tier, int level, Progress progress) {
    final pool = tierWords(tier).sublist((max(1, level - bossEvery + 1) - 1) * wordsPerLevel, level * wordsPerLevel);
    int misses(Word w) => progress.words[w.id]?.misses ?? 0;
    return _sorted(pool, (w) => misses(w).toDouble());
  }

  List<Word> _mostUrgent(Iterable<Word> pool, Progress progress, int today) => _sorted(pool, (w) {
        final stat = progress.words[w.id];
        if (stat == null) return 0;
        return stat.urgency(today) + (stat.isNemesis ? 1000 : 0);
      });

  /// Highest first, keeping list order for ties.
  List<Word> _sorted(Iterable<Word> pool, double Function(Word) score) {
    final ranked = pool.indexed.toList()
      ..sort((a, b) {
        final byScore = score(b.$2).compareTo(score(a.$2));
        return byScore != 0 ? byScore : a.$1.compareTo(b.$1);
      });
    return [for (final (_, w) in ranked) w];
  }

  RunPlan tutorial() => RunPlan(
        mode: RunMode.tutorial,
        tier: Tier.easy,
        level: 0,
        title: 'Training',
        waves: [
          WaveSpec(WaveKind.tutorial, 'Training', [
            for (final (i, w) in tierWords(Tier.easy).take(3).indexed)
              WaveTask(w, start: i == 2 ? Stage.recall : Stage.learn, end: i == 2 ? Stage.recall : Stage.learn),
          ]),
        ],
      );

  /// Two minutes of the words closest to being forgotten.
  RunPlan daily(Progress progress, int today) {
    final seen = allWords.where((w) => progress.words.containsKey(w.id));
    final picks = _mostUrgent(seen, progress, today).take(24).toList();
    for (final w in tierWords(Tier.easy)) {
      if (picks.length >= 12) break;
      if (!picks.contains(w)) picks.add(w);
    }
    return RunPlan(
      mode: RunMode.daily,
      tier: Tier.easy,
      level: 0,
      title: 'Daily mission',
      waves: [
        WaveSpec(WaveKind.daily, 'Daily mission', [
          for (final (i, w) in picks.indexed)
            WaveTask(
              w,
              start: switch (progress.words[w.id]) {
                null => Stage.learn,
                WordStat(mastered: true) => Stage.master,
                _ => Stage.recall,
              },
              end: Stage.master,
              isNemesis: i == 0 && (progress.words[w.id]?.isNemesis ?? false),
            ),
        ]),
      ],
    );
  }

  bool canPlayEndless(Progress progress) => progress.masteredCount >= endlessMinimum;

  RunPlan endless(Progress progress) => RunPlan(
        mode: RunMode.endless,
        tier: Tier.easy,
        level: 0,
        title: 'Endless',
        waves: [
          WaveSpec(WaveKind.endless, 'Endless', [
            for (final w in allWords)
              if (progress.words[w.id]?.mastered ?? false) WaveTask(w, start: Stage.master, end: Stage.master),
          ]),
        ],
      );
}

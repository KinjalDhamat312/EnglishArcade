import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';

import 'data/dictation_voice.dart';
import 'data/feedback_service.dart';
import 'data/progress_store.dart';
import 'data/word_repository.dart';
import 'domain/cosmetics.dart';
import 'domain/dictation/dictation_session.dart';
import 'domain/dictation/echo_record.dart';
import 'domain/dictation/passage.dart';
import 'domain/dictation/text_check.dart';
import 'domain/progress.dart';
import 'domain/run_plan.dart';
import 'domain/run_session.dart';
import 'domain/streaks.dart';

/// What the results screen should celebrate besides the score.
class RunRewards {
  const RunRewards({
    required this.dailyGrew,
    required this.dailyStreak,
    required this.perfectStreak,
    required this.newBest,
    required this.unlocked,
  });

  final bool dailyGrew;
  final int dailyStreak;
  final int perfectStreak;
  final bool newBest;
  final List<Cosmetic> unlocked;
}

/// What the Echo result screen should celebrate.
class EchoRewards {
  const EchoRewards({required this.dailyGrew, required this.dailyStreak, required this.newBest, required this.opened});

  final bool dailyGrew;
  final int dailyStreak;
  final bool newBest;

  /// A mode that this round unlocked.
  final EchoMode? opened;
}

class AppState extends ChangeNotifier {
  AppState({
    required this.catalog,
    required this.progress,
    required this.store,
    required this.words,
    DateTime Function()? clock,
    FeedbackService? feedback,
    this.passages = const [],
    Speaker? speaker,
  })  : _clock = clock ?? DateTime.now,
        speaker = speaker ?? DictationVoice(() => progress.settings.voiceId) {
    this.feedback = feedback ?? FeedbackService(() => progress.settings);
  }

  LevelCatalog catalog;
  final WordRepository words;
  final Progress progress;
  final ProgressStore store;
  final DateTime Function() _clock;
  late final FeedbackService feedback;
  final List<Passage> passages;
  /// Shared by every Echo screen: the platform reports speech events to one listener.
  final Speaker speaker;

  int get today => dayNumber(_clock());
  int get dailyStreak => progress.daily.visible(today);
  bool get missionDone => progress.missionDay == today;

  Future<void> save() => store.save(progress);

  /// Swaps the meanings. Progress is kept, because it is saved per English word.
  Future<void> setLanguage(String code) async {
    if (code == progress.settings.language) return;
    catalog = LevelCatalog(await words.load(code));
    update((p) => p.settings.language = code);
  }

  void update(void Function(Progress) change) {
    change(progress);
    feedback.syncMusic();
    unawaited(save());
    notifyListeners();
  }

  /// Applies a finished Echo round to saved progress. An empty page records nothing.
  EchoRewards finishDictation(EchoResult result) {
    if (result.isEmpty) {
      return EchoRewards(dailyGrew: false, dailyStreak: dailyStreak, newBest: false, opened: null);
    }
    final open = EchoMode.values.where(progress.isModeOpen).toSet();
    final best = progress.echoBest(result.passage.id, result.mode) ?? const EchoBest();
    final newBest = result.score > best.score;
    progress.echoBests[Progress.echoKey(result.passage.id, result.mode)] = EchoBest(
      stars: max(best.stars, result.stars),
      accuracy: max(best.accuracy, result.accuracyPercent),
      score: max(best.score, result.score),
    );
    progress.echoAttempts.add(EchoAttempt(
      passageId: result.passage.id,
      mode: result.mode.name,
      day: today,
      accuracy: result.accuracyPercent,
      score: result.score,
      wpm: result.wordsPerMinute,
      speed: result.speed,
    ));
    if (progress.echoAttempts.length > EchoAttempt.kept) progress.echoAttempts.removeAt(0);
    _reviewInShooter(result.check);
    final dailyGrew = progress.daily.record(today);
    unawaited(save());
    notifyListeners();
    return EchoRewards(
      dailyGrew: dailyGrew,
      dailyStreak: progress.daily.current,
      newBest: newBest,
      opened: EchoMode.values.where((m) => progress.isModeOpen(m) && !open.contains(m)).firstOrNull,
    );
  }

  /// Word Shooter words that were written wrongly, or skipped on their own, come back for review.
  void _reviewInShooter(TextCheck check) {
    final slipped = {
      for (final piece in check.pieces)
        if (piece.kind == MistakeKind.spelling ||
            piece.kind == MistakeKind.wrongWord ||
            piece.kind == MistakeKind.missed && piece.isolated)
          ...piece.expected.map((t) => t.key),
    };
    for (final word in catalog.allWords) {
      if (slipped.contains(word.en)) progress.recordHelp(word, today);
    }
  }

  /// Applies a finished game to saved progress.
  RunRewards finish(RunResult result) {
    final before = unlockedIds(progress);
    final plan = result.plan;
    var dailyGrew = false;
    var newBest = false;

    switch (plan.mode) {
      case RunMode.tutorial:
        progress.tutorialDone = true;
      case RunMode.level:
        final previous = progress.starsFor(plan.tier, plan.level);
        progress.perfect.record(stars: result.stars, previousStars: previous);
        if (result.stars > previous) progress.stars[plan.key] = result.stars;
        dailyGrew = progress.daily.record(today);
      case RunMode.remix:
        progress.remixesCleared[plan.tier.name] = plan.level;
        dailyGrew = progress.daily.record(today);
      case RunMode.daily:
        progress.missionDay = today;
        dailyGrew = progress.daily.record(today);
      case RunMode.endless:
        newBest = result.score > progress.endlessBest;
        if (newBest) progress.endlessBest = result.score;
    }
    if (progress.checkpoint?.levelKey == plan.key) progress.checkpoint = null;
    unawaited(save());
    notifyListeners();
    return RunRewards(
      dailyGrew: dailyGrew,
      dailyStreak: progress.daily.current,
      perfectStreak: progress.perfect.current,
      newBest: newBest,
      unlocked: [
        for (final c in cosmetics)
          if (c.isUnlocked(progress) && !before.contains(c.id)) c,
      ],
    );
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({required AppState state, required super.child, super.key}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

import 'dart:math';

import 'combat.dart';
import 'progress.dart';
import 'run_plan.dart';
import 'wave.dart';
import 'word.dart';

class RunResult {
  const RunResult({
    required this.plan,
    required this.score,
    required this.stars,
    required this.misses,
    required this.accuracy,
    required this.bestCombo,
    required this.cleared,
    required this.mastered,
    required this.missedWords,
  });

  final RunPlan plan;
  final int score;
  final int stars;
  final int misses;
  final double accuracy;
  final int bestCombo;
  final int cleared;
  final List<Word> mastered;
  final List<Word> missedWords;
}

/// Rules of one game from first wave to last. Knows nothing about graphics.
class RunSession {
  RunSession(this.plan, this.progress, {required this.today, Checkpoint? resume, Random? random}) : _random = random {
    if (resume != null && resume.levelKey == plan.key && resume.wave < plan.waves.length) {
      waveIndex = resume.wave;
      misses = resume.misses;
      restarts = resume.restarts;
      combat.score = resume.score;
    }
    _startWave();
  }

  final RunPlan plan;
  final Progress progress;
  final int today;
  final Random? _random;
  final Combat combat = Combat();
  late WaveQueue queue;

  int waveIndex = 0;
  int misses = 0;
  int restarts = 0;
  int cleared = 0;
  int goodLetters = 0;
  int badLetters = 0;
  final Set<Word> _mastered = {};
  final Set<Word> _missed = {};
  final Map<Word, int> _fails = {};

  /// Failing the same word this many times in a level ends the game.
  static const maxTries = 4;

  /// The word that ran out of tries, if any.
  Word? lostTo;

  int failsOf(Word word) => _fails[word] ?? 0;
  List<Word> get missedWords => _missed.toList();

  WaveSpec get wave => plan.waves[waveIndex];
  bool get isLastWave => waveIndex == plan.waves.length - 1;

  /// Whether this level is the one teaching [word], rather than reviewing it.
  bool _isNewHere(Word word) =>
      plan.mode == RunMode.level &&
      plan.waves.any((w) => w.kind == WaveKind.learn && w.tasks.any((t) => t.word == word));

  void _startWave() => queue = WaveQueue(wave, random: _random);

  void hitLetter({bool helped = false}) {
    goodLetters++;
    if (!helped) combat.hitLetter();
  }

  void wrongLetter() => badLetters++;

  void _failed(Word word) {
    _missed.add(word);
    if (!plan.isLevel) return;
    final fails = _fails[word] = failsOf(word) + 1;
    if (fails < maxTries) return;
    lostTo = word;
    progress.checkpoint = null;
  }

  /// The top layer of a meteor was fully typed.
  Power? answered(ActiveWord active) {
    cleared++;
    progress.recordCorrect(active.word, active.stage, today);
    if (active.stage == Stage.master) _mastered.add(active.word);
    if (plan.isLevel && !_isNewHere(active.word) && !_missed.contains(active.word)) {
      progress.toReview.remove(active.word.id);
    }
    return combat.clearWord(active.answer.length);
  }

  /// Typed after asking for help: no reward, and the word must come back.
  void answeredWithHelp(Spawn spawn, ActiveWord active) {
    progress.recordHelp(active.word, today);
    _failed(active.word);
    if (spawn.kind != SpawnKind.boss) queue.returnLater(spawn);
  }

  void destroyed(Spawn spawn, Word lastWord) {
    if (spawn.kind == SpawnKind.nemesis) progress.recordNemesisBeaten(lastWord);
    queue.destroyed(spawn);
  }

  Landing landed(Spawn spawn, ActiveWord active) {
    // Nobody can know a brand-new word: the first miss teaches it almost for free.
    final isNew = !progress.words.containsKey(active.word.id);
    if (!isNew) misses++;
    progress.recordMiss(active.word, today);
    if (spawn.kind != SpawnKind.boss) queue.returnLater(spawn);
    final landing = combat.land(isNew ? min(1, active.lettersLeft) : active.lettersLeft);
    // A shield also saves the try.
    landing.shielded ? _missed.add(active.word) : _failed(active.word);
    // A daily mission always runs its full two minutes.
    if (landing.isDead && plan.mode == RunMode.daily) {
      combat.refill();
      return Landing(damage: landing.damage, shielded: false, isDead: false);
    }
    return landing;
  }

  void nextWave() {
    waveIndex++;
    _startWave();
    if (plan.isLevel) {
      progress.checkpoint =
          Checkpoint(levelKey: plan.key, wave: waveIndex, score: combat.score, misses: misses, restarts: restarts);
    }
  }

  void restartWave() {
    restarts++;
    combat.refill();
    _fails.clear();
    _startWave();
  }

  int get stars {
    if (misses <= 2 && restarts == 0) return 3;
    if (misses <= 8 && restarts <= 1) return 2;
    return 1;
  }

  RunResult result() {
    final letters = goodLetters + badLetters;
    return RunResult(
      plan: plan,
      score: combat.score,
      stars: stars,
      misses: misses,
      accuracy: letters == 0 ? 1 : goodLetters / letters,
      bestCombo: combat.bestCombo,
      cleared: cleared,
      mastered: _mastered.toList(),
      missedWords: missedWords,
    );
  }
}

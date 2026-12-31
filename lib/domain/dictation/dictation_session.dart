import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'passage.dart';
import 'text_check.dart';
import 'voice_option.dart';

/// All the timing lives here, so it is easy to tune.
enum EchoMode {
  follow('Follow', 'Long pauses, relaxed timer', pauseSeconds: 8, typingWpm: 15),
  flow('Flow', 'Shorter pauses, normal timer', pauseSeconds: 4, typingWpm: 22),
  focus('Focus', 'One reading, tight timer', pauseSeconds: 2, typingWpm: 30, fixedReadings: 1);

  const EchoMode(this.label, this.hint, {required this.pauseSeconds, required this.typingWpm, this.fixedReadings});

  final String label;
  final String hint;
  final int pauseSeconds;
  final int typingWpm;
  final int? fixedReadings;

  static const spareSeconds = 15;

  /// Paragraphs with at least [unlockStars] needed in the previous mode.
  static const unlockPassages = 3;
  static const unlockStars = 2;

  int readings(int chosen) => fixedReadings ?? chosen;

  /// Time to finish after the voice stops.
  int writingSeconds(int words) => spareSeconds + (words * 60 / typingWpm).ceil();

  EchoMode? get previous => index == 0 ? null : values[index - 1];
}

const speechSpeeds = [0.5, 0.75, 1.0, 1.25, 1.5];

String speedLabel(double speed) => '${speed.toString().replaceFirst(RegExp(r'\.0$'), '')}x';

/// Reads text aloud. [speak] completes when the voice finishes and throws if it cannot speak.
abstract class Speaker {
  Future<void> speak(String text, double speed);
  Future<void> stop();
  Future<List<VoiceOption>> voices() async => const [];

  /// Must be called from a tap, so browsers allow speech later.
  void prime() {}

  /// Puts the shared voice back as it was.
  void release() {}
}

class EchoResult {
  EchoResult({
    required this.passage,
    required this.mode,
    required this.speed,
    required this.typed,
    required this.seconds,
  }) : check = TextCheck(passage.text, typed);

  final Passage passage;
  final EchoMode mode;
  final double speed;
  final String typed;

  /// From the first word spoken until the round ended.
  final int seconds;
  final TextCheck check;

  bool get isEmpty => check.typedWords == 0;
  int get accuracyPercent => (check.accuracy * 100).floor();

  int get stars {
    final correct = check.correctWords * 100, total = check.accuracyTotal;
    if (total == 0) return 0;
    if (correct >= 95 * total) return 3;
    if (correct >= 85 * total) return 2;
    return correct >= 70 * total ? 1 : 0;
  }

  /// Standard typing speed: five characters make a word.
  int get wordsPerMinute => seconds == 0 ? 0 : (typed.trim().length / 5 * 60 / seconds).round();

  int get longestChain {
    var run = 0, longest = 0;
    for (final piece in check.pieces) {
      run = piece.isCorrect ? run + 1 : 0;
      longest = max(longest, run);
    }
    return longest;
  }

  /// Each correct word scores 10, doubled, tripled then x4 as the chain grows by ten.
  int get score {
    var run = 0, total = 0;
    for (final piece in check.pieces) {
      run = piece.isCorrect ? run + 1 : 0;
      if (run > 0) total += 10 * min(4, run ~/ 10 + 1);
    }
    return total;
  }
}

enum EchoPhase { ready, countdown, listening, writing, done, interrupted, failed }

/// One round: countdown, the paragraph read aloud, then time to finish writing.
class DictationSession extends ChangeNotifier {
  DictationSession({
    required this.passage,
    required this.mode,
    required this.speed,
    required int chosenReadings,
    required this.speaker,
  }) : readings = mode.readings(chosenReadings);

  static const countdownSeconds = 3;

  final Passage passage;
  final EchoMode mode;
  final double speed;
  final int readings;
  final Speaker speaker;

  /// Kept up to date by the screen.
  String typed = '';

  EchoPhase phase = EchoPhase.ready;
  int countdown = countdownSeconds;

  /// Both counted from 0.
  int reading = 0;
  int sentence = 0;
  int secondsLeft = 0;
  int elapsed = 0;
  EchoResult? result;

  /// Changes whenever a round starts or stops, so stale waits and speech are ignored.
  int _run = 0;
  Timer? _ticker;
  Timer? _delay;
  Completer<void>? _delayDone;

  bool get isActive => phase == EchoPhase.countdown || phase == EchoPhase.listening || phase == EchoPhase.writing;

  /// The paragraph has been heard at least once.
  bool get canFinish => phase == EchoPhase.writing || phase == EchoPhase.listening && reading > 0;

  Future<void> start() async {
    _cancel();
    final run = _run;
    typed = '';
    elapsed = 0;
    reading = 0;
    sentence = 0;
    result = null;
    speaker.prime();
    phase = EchoPhase.countdown;
    for (countdown = countdownSeconds; countdown > 0; countdown--) {
      notifyListeners();
      await _wait(const Duration(seconds: 1));
      if (run != _run) return;
    }
    phase = EchoPhase.listening;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    try {
      final last = readings * passage.sentences.length - 1;
      for (var i = 0; i <= last; i++) {
        reading = i ~/ passage.sentences.length;
        sentence = i % passage.sentences.length;
        notifyListeners();
        await speaker.speak(passage.sentences[sentence], speed);
        if (run != _run) return;
        if (i < last) await _wait(Duration(seconds: mode.pauseSeconds));
        if (run != _run) return;
      }
    } catch (error) {
      if (run != _run) return;
      debugPrint('Speech failed: $error');
      _end(EchoPhase.failed);
      return;
    }
    phase = EchoPhase.writing;
    secondsLeft = mode.writingSeconds(passage.wordCount);
    notifyListeners();
  }

  void finish() {
    if (!canFinish) return;
    result = EchoResult(passage: passage, mode: mode, speed: speed, typed: typed, seconds: elapsed);
    _end(EchoPhase.done);
  }

  /// The player left the app, so the round no longer tests attention.
  void interrupt() {
    if (isActive) _end(EchoPhase.interrupted);
  }

  void _tick() {
    elapsed++;
    if (phase != EchoPhase.writing) return;
    secondsLeft--;
    if (secondsLeft <= 0) {
      finish();
    } else {
      notifyListeners();
    }
  }

  void _end(EchoPhase next) {
    _cancel();
    phase = next;
    notifyListeners();
  }

  void _cancel() {
    _run++;
    _ticker?.cancel();
    _delay?.cancel();
    if (_delayDone case final done? when !done.isCompleted) done.complete();
    unawaited(speaker.stop());
  }

  Future<void> _wait(Duration duration) {
    final done = Completer<void>();
    _delayDone = done;
    _delay = Timer(duration, done.complete);
    return done.future;
  }

  @override
  void dispose() {
    _cancel();
    speaker.release();
    super.dispose();
  }
}

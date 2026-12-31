import 'dart:math';

import 'dictation/dictation_session.dart';
import 'dictation/echo_record.dart';
import 'streaks.dart';
import 'word.dart';

/// Everything remembered about one word.
class WordStat {
  WordStat({
    this.correct = 0,
    this.misses = 0,
    this.grudge = 0,
    this.strength = 0,
    this.lastDay = 0,
    this.mastered = false,
  });

  int correct;
  int misses;

  /// Misses since this word was last beaten. At [nemesisAt] it becomes a nemesis.
  int grudge;
  int strength;
  int lastDay;
  bool mastered;

  static const nemesisAt = 3;

  bool get isNemesis => grudge >= nemesisAt;

  /// Higher means the player is closer to forgetting it.
  double urgency(int today) => (today - lastDay + 1) / pow(2, strength) + grudge * 2 + misses * 0.2;

  List<int> toJson() => [correct, misses, grudge, strength, lastDay, mastered ? 1 : 0];

  factory WordStat.fromJson(List<dynamic> json) => WordStat(
    correct: json[0] as int,
    misses: json[1] as int,
    grudge: json[2] as int,
    strength: json[3] as int,
    lastDay: json[4] as int,
    mastered: json[5] == 1,
  );
}

/// Where to resume a level that was left part-way.
class Checkpoint {
  const Checkpoint({
    required this.levelKey,
    required this.wave,
    required this.score,
    required this.misses,
    required this.restarts,
  });

  final String levelKey;
  final int wave;
  final int score;
  final int misses;
  final int restarts;

  Map<String, dynamic> toJson() => {
    'level': levelKey,
    'wave': wave,
    'score': score,
    'misses': misses,
    'restarts': restarts,
  };

  factory Checkpoint.fromJson(Map<String, dynamic> json) => Checkpoint(
    levelKey: json['level'] as String,
    wave: json['wave'] as int,
    score: json['score'] as int,
    misses: json['misses'] as int,
    restarts: json['restarts'] as int,
  );
}

class Settings {
  Settings({
    this.sound = true,
    this.music = true,
    this.voice = true,
    this.vibration = true,
    this.reducedMotion = false,
    this.language = 'hi',
    this.echoReadings = 2,
    this.speechSpeed = 1.0,
    this.voiceId,
    this.lightTheme = false,
    this.accent = 'plain',
  });

  /// A white background instead of black.
  bool lightTheme;

  /// The name of the highlight colour.
  String accent;

  /// How many times Echo reads a paragraph, 1 to 3.
  int echoReadings;
  double speechSpeed;

  /// The chosen voice on this device, or null for automatic.
  String? voiceId;
  bool sound;
  bool music;
  bool voice;
  bool vibration;
  bool reducedMotion;
  String language;

  Map<String, dynamic> toJson() => {
    'sound': sound,
    'music': music,
    'voice': voice,
    'vibration': vibration,
    'reducedMotion': reducedMotion,
    'language': language,
    'echoReadings': echoReadings,
    'speechSpeed': speechSpeed,
    'voiceId': voiceId,
    'lightTheme': lightTheme,
    'accent': accent,
  };

  factory Settings.fromJson(Map<String, dynamic> json) => Settings(
    echoReadings: (json['echoReadings'] as int? ?? 2).clamp(1, 3),
    speechSpeed: switch ((json['speechSpeed'] as num?)?.toDouble()) {
      final speed? when speechSpeeds.contains(speed) => speed,
      _ => 1.0,
    },
    voiceId: json['voiceId'] as String?,
    lightTheme: json['lightTheme'] as bool? ?? false,
    accent: json['accent'] as String? ?? 'plain',
    sound: json['sound'] as bool? ?? true,
    music: json['music'] as bool? ?? true,
    voice: json['voice'] as bool? ?? true,
    vibration: json['vibration'] as bool? ?? true,
    reducedMotion: json['reducedMotion'] as bool? ?? false,
    language: json['language'] as String? ?? 'hi',
  );
}

String levelKey(Tier tier, int level) => '${tier.name}:$level';

class Progress {
  Progress();

  final Map<String, WordStat> words = {};
  final Map<String, int> stars = {};
  final Map<String, int> remixesCleared = {};
  final Set<String> trophies = {};

  /// Words failed and not yet passed again in a later level. They are reviewed first.
  final Set<String> toReview = {};
  final Map<String, String> equipped = {};

  /// Echo bests, keyed by [echoKey].
  final Map<String, EchoBest> echoBests = {};

  /// Newest last.
  final List<EchoAttempt> echoAttempts = [];
  DailyStreak daily = DailyStreak();
  PerfectStreak perfect = PerfectStreak();
  Settings settings = Settings();
  Checkpoint? checkpoint;
  int endlessBest = 0;
  int? missionDay;
  bool tutorialDone = false;

  int get totalStars => stars.values.fold(0, (a, b) => a + b);
  int get masteredCount => words.values.where((w) => w.mastered).length;
  int starsFor(Tier tier, int level) => stars[levelKey(tier, level)] ?? 0;
  bool isUnlocked(Tier tier, int level) => level == 1 || starsFor(tier, level - 1) > 0;

  static String echoKey(String passageId, EchoMode mode) => '$passageId:${mode.name}';
  EchoBest? echoBest(String passageId, EchoMode mode) => echoBests[echoKey(passageId, mode)];
  Set<String> get echoCompleted => {for (final key in echoBests.keys) key.split(':').first};
  int get echoBestAccuracy => echoBests.values.fold(0, (a, b) => max(a, b.accuracy));

  /// Paragraphs that count towards unlocking the mode after [mode].
  int echoMastered(EchoMode mode) =>
      echoBests.entries.where((e) => e.key.endsWith(':${mode.name}') && e.value.stars >= EchoMode.unlockStars).length;

  bool isModeOpen(EchoMode mode) {
    final previous = mode.previous;
    return previous == null || echoMastered(previous) >= EchoMode.unlockPassages;
  }

  void recordCorrect(Word word, Stage stage, int today) {
    final stat = words.putIfAbsent(word.id, WordStat.new);
    stat
      ..correct += 1
      ..lastDay = today;
    if (stage == Stage.master) {
      stat
        ..mastered = true
        ..strength = min(6, stat.strength + 1);
    }
  }

  void recordMiss(Word word, int today) {
    toReview.add(word.id);
    final stat = words.putIfAbsent(word.id, WordStat.new);
    stat
      ..misses += 1
      ..grudge += 1
      ..strength = max(0, stat.strength - 1)
      ..lastDay = today;
  }

  /// Seen with help: known a little less well, but not a miss.
  void recordHelp(Word word, int today) {
    toReview.add(word.id);
    final stat = words.putIfAbsent(word.id, WordStat.new);
    stat
      ..strength = max(0, stat.strength - 1)
      ..lastDay = today;
  }

  void recordNemesisBeaten(Word word) {
    words[word.id]?.grudge = 0;
    trophies.add(word.id);
  }

  Map<String, dynamic> toJson() => {
    'version': 1,
    'words': words.map((k, v) => MapEntry(k, v.toJson())),
    'stars': stars,
    'remixes': remixesCleared,
    'trophies': trophies.toList(),
    'toReview': toReview.toList(),
    'equipped': equipped,
    'daily': daily.toJson(),
    'perfect': perfect.toJson(),
    'settings': settings.toJson(),
    'checkpoint': checkpoint?.toJson(),
    'endlessBest': endlessBest,
    'missionDay': missionDay,
    'tutorialDone': tutorialDone,
    'echoBests': echoBests.map((k, v) => MapEntry(k, v.toJson())),
    'echoAttempts': [for (final a in echoAttempts) a.toJson()],
  };

  factory Progress.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic> map(String key) => (json[key] as Map?)?.cast<String, dynamic>() ?? {};
    final progress = Progress()
      ..words.addAll(map('words').map((k, v) => MapEntry(k, WordStat.fromJson(v as List))))
      ..stars.addAll(map('stars').cast<String, int>())
      ..remixesCleared.addAll(map('remixes').cast<String, int>())
      ..trophies.addAll((json['trophies'] as List? ?? []).cast<String>())
      ..toReview.addAll((json['toReview'] as List? ?? []).cast<String>())
      ..equipped.addAll(map('equipped').cast<String, String>())
      ..echoBests.addAll(map('echoBests').map((k, v) => MapEntry(k, EchoBest.fromJson(v as List))))
      ..echoAttempts.addAll([
        for (final a in json['echoAttempts'] as List? ?? []) EchoAttempt.fromJson((a as Map).cast<String, dynamic>()),
      ])
      ..daily = DailyStreak.fromJson(map('daily'))
      ..perfect = PerfectStreak.fromJson(map('perfect'))
      ..settings = Settings.fromJson(map('settings'))
      ..endlessBest = json['endlessBest'] as int? ?? 0
      ..missionDay = json['missionDay'] as int?
      ..tutorialDone = json['tutorialDone'] as bool? ?? false;
    if (json['checkpoint'] != null) progress.checkpoint = Checkpoint.fromJson(map('checkpoint'));
    return progress;
  }
}

/// The best result on one paragraph in one mode.
class EchoBest {
  const EchoBest({this.stars = 0, this.accuracy = 0, this.score = 0});

  factory EchoBest.fromJson(List<dynamic> json) =>
      EchoBest(stars: json[0] as int, accuracy: json[1] as int, score: json[2] as int);

  final int stars;

  /// Whole percent.
  final int accuracy;
  final int score;

  List<int> toJson() => [stars, accuracy, score];
}

/// One finished round.
class EchoAttempt {
  const EchoAttempt({
    required this.passageId,
    required this.mode,
    required this.day,
    required this.accuracy,
    required this.score,
    required this.wpm,
    required this.speed,
  });

  factory EchoAttempt.fromJson(Map<String, dynamic> json) => EchoAttempt(
        passageId: json['passage'] as String,
        mode: json['mode'] as String,
        day: json['day'] as int,
        accuracy: json['accuracy'] as int,
        score: json['score'] as int,
        wpm: json['wpm'] as int,
        speed: (json['speed'] as num).toDouble(),
      );

  static const kept = 100;

  final String passageId;
  final String mode;
  final int day;
  final int accuracy;
  final int score;
  final int wpm;
  final double speed;

  Map<String, dynamic> toJson() => {
        'passage': passageId,
        'mode': mode,
        'day': day,
        'accuracy': accuracy,
        'score': score,
        'wpm': wpm,
        'speed': speed,
      };
}

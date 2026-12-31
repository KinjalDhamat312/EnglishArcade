import 'dart:math';

/// Calendar day as a plain number, so streaks never depend on clock time or DST.
int dayNumber(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;

/// Monday-based week number.
int weekNumber(int day) => (day + 3) ~/ 7;

class DailyStreak {
  DailyStreak({this.current = 0, this.best = 0, this.lastDay, this.skipWeek});

  static const milestones = [3, 7, 14, 30, 60, 100];

  int current;
  int best;
  int? lastDay;

  /// The week in which the free skip was last used.
  int? skipWeek;

  bool playedOn(int today) => lastDay == today;

  bool _canSkip(int today) => lastDay == today - 2 && skipWeek != weekNumber(today - 1);

  /// The streak to display: 0 once it can no longer be saved.
  int visible(int today) {
    final last = lastDay;
    if (last == null) return 0;
    return today - last <= 1 || _canSkip(today) ? current : 0;
  }

  /// Records play on [today]. Returns true when the streak grew.
  bool record(int today) {
    final last = lastDay;
    if (last != null && today <= last) return false;
    if (last == today - 1) {
      current++;
    } else if (_canSkip(today)) {
      skipWeek = weekNumber(today - 1);
      current++;
    } else {
      current = 1;
    }
    lastDay = today;
    best = max(best, current);
    return true;
  }

  Map<String, dynamic> toJson() =>
      {'current': current, 'best': best, 'lastDay': lastDay, 'skipWeek': skipWeek};

  factory DailyStreak.fromJson(Map<String, dynamic> json) => DailyStreak(
        current: json['current'] as int? ?? 0,
        best: json['best'] as int? ?? 0,
        lastDay: json['lastDay'] as int?,
        skipWeek: json['skipWeek'] as int?,
      );
}

/// Consecutive levels finished with 3 stars.
class PerfectStreak {
  PerfectStreak({this.current = 0, this.best = 0});

  static const milestones = [3, 5, 10];

  int current;
  int best;

  /// Replaying a level that already has 3 stars changes nothing.
  void record({required int stars, required int previousStars}) {
    if (previousStars == 3) return;
    current = stars == 3 ? current + 1 : 0;
    best = max(best, current);
  }

  Map<String, dynamic> toJson() => {'current': current, 'best': best};

  factory PerfectStreak.fromJson(Map<String, dynamic> json) =>
      PerfectStreak(current: json['current'] as int? ?? 0, best: json['best'] as int? ?? 0);
}

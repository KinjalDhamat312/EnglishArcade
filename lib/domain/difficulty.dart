import 'dart:math';

import 'word.dart';

class Difficulty {
  const Difficulty({required this.fallSeconds, required this.maxMeteors, required this.spawnSeconds});

  /// Seconds for a meteor to cross the whole screen.
  final double fallSeconds;
  final int maxMeteors;
  final double spawnSeconds;

  /// Speed eases towards a cap, so level 100 is hard but still playable.
  factory Difficulty.forLevel(Tier tier, int level) {
    final (slowest, fastest, spawn, meteors) = switch (tier) {
      Tier.easy => (18.0, 12.0, 4.2, 3),
      Tier.medium => (17.0, 11.5, 4.4, 4),
      Tier.advanced => (16.0, 11.0, 5.0, 5),
    };
    final ease = exp(-(level - 1) / 15);
    return Difficulty(
      fallSeconds: fastest + (slowest - fastest) * ease,
      maxMeteors: min(meteors, meteors - 1 + (level - 1) ~/ 3),
      spawnSeconds: spawn * (0.75 + 0.25 * ease),
    );
  }

  static const tutorial = Difficulty(fallSeconds: 26, maxMeteors: 1, spawnSeconds: 1);
  static const daily = Difficulty(fallSeconds: 16, maxMeteors: 3, spawnSeconds: 4);

  /// Endless mode speeds up with every word cleared.
  factory Difficulty.endless(int cleared) {
    final ease = exp(-cleared / 60);
    return Difficulty(
      fallSeconds: 8.5 + 8.5 * ease,
      maxMeteors: min(6, 3 + cleared ~/ 15),
      spawnSeconds: 2.2 + 2 * ease,
    );
  }
}

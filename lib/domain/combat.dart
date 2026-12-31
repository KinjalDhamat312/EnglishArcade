import 'dart:math';

enum Power { freeze, shield, supernova }

class Landing {
  const Landing({required this.damage, required this.shielded, required this.isDead});

  final int damage;
  final bool shielded;
  final bool isDead;
}

/// HP, score and combo rules.
class Combat {
  static const startHp = 20;
  static const maxHp = 40;
  static const doubleScoreAt = 5;
  static const freezeAt = 10;
  static const shieldAt = 20;
  static const supernovaAt = 30;

  int hp = startHp;
  int score = 0;
  int combo = 0;
  int bestCombo = 0;
  int freezes = 0;
  bool shield = false;

  int get multiplier => combo >= doubleScoreAt ? 2 : 1;

  void hitLetter() => score += multiplier;

  /// Returns the power earned by this word, if any. Powers repeat every 30 words.
  Power? clearWord(int letters) {
    hp = min(maxHp, hp + letters);
    combo++;
    bestCombo = max(bestCombo, combo);
    switch (combo % supernovaAt) {
      case freezeAt:
        freezes++;
        return Power.freeze;
      case shieldAt:
        shield = true;
        return Power.shield;
      case 0:
        return Power.supernova;
    }
    return null;
  }

  Landing land(int lettersLeft) {
    if (shield) {
      shield = false;
      return const Landing(damage: 0, shielded: true, isDead: false);
    }
    combo = 0;
    hp = max(0, hp - lettersLeft);
    return Landing(damage: lettersLeft, shielded: false, isDead: hp == 0);
  }

  bool useFreeze() {
    if (freezes == 0) return false;
    freezes--;
    return true;
  }

  void refill() {
    hp = startHp;
    combo = 0;
  }
}

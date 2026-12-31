import 'progress.dart';

enum CosmeticSlot { cannon, trail, theme }

enum UnlockBy { free, stars, dailyStreak, perfectStreak, trophies }

/// An unlockable look. Colours are ARGB integers so this file stays plain Dart.
class Cosmetic {
  const Cosmetic(this.id, this.slot, this.name, this.colors, [this.by = UnlockBy.free, this.amount = 0]);

  final String id;
  final CosmeticSlot slot;
  final String name;
  final List<int> colors;
  final UnlockBy by;
  final int amount;

  bool isUnlocked(Progress p) => switch (by) {
    UnlockBy.free => true,
    UnlockBy.stars => p.totalStars >= amount,
    UnlockBy.dailyStreak => p.daily.best >= amount,
    UnlockBy.perfectStreak => p.perfect.best >= amount,
    UnlockBy.trophies => p.trophies.length >= amount,
  };

  String get requirement => switch (by) {
    UnlockBy.free => 'Unlocked',
    UnlockBy.stars => 'Earn $amount stars',
    UnlockBy.dailyStreak => '$amount-day streak',
    UnlockBy.perfectStreak => '$amount perfect levels in a row',
    UnlockBy.trophies => 'Beat $amount nemesis words',
  };
}

const cosmetics = [
  Cosmetic('azure', CosmeticSlot.cannon, 'Steel', [0xFFC9CBD1, 0xFF62656E]),
  Cosmetic('ember', CosmeticSlot.cannon, 'Ember', [0xFFF97316, 0xFFB91C1C], UnlockBy.stars, 9),
  Cosmetic('nova', CosmeticSlot.cannon, 'Nova', [0xFFE879F9, 0xFF7E22CE], UnlockBy.dailyStreak, 7),
  Cosmetic('emerald', CosmeticSlot.cannon, 'Emerald', [0xFF34D399, 0xFF047857], UnlockBy.perfectStreak, 5),
  Cosmetic('phoenix', CosmeticSlot.cannon, 'Phoenix', [0xFFFDE047, 0xFFEA580C], UnlockBy.dailyStreak, 30),
  Cosmetic('hunter', CosmeticSlot.cannon, 'Hunter', [0xFFE2E8F0, 0xFF475569], UnlockBy.trophies, 5),
  Cosmetic('gold', CosmeticSlot.trail, 'White', [0xFFEDEDEB]),
  Cosmetic('comet', CosmeticSlot.trail, 'Comet', [0xFF22D3EE], UnlockBy.dailyStreak, 3),
  Cosmetic('spark', CosmeticSlot.trail, 'Spark', [0xFFF472B6], UnlockBy.perfectStreak, 3),
  Cosmetic('plasma', CosmeticSlot.trail, 'Plasma', [0xFFA3E635], UnlockBy.stars, 30),
  Cosmetic('aurora', CosmeticSlot.trail, 'Aurora', [0xFF2DD4BF], UnlockBy.dailyStreak, 60),
  Cosmetic('deepspace', CosmeticSlot.theme, 'Graphite', [0xFF111112, 0xFF1A1A1D, 0xFF4A4A52]),
  Cosmetic('nebula', CosmeticSlot.theme, 'Nebula', [0xFF0D0518, 0xFF2A0F47, 0xFF9D174D], UnlockBy.dailyStreak, 14),
  Cosmetic('jade', CosmeticSlot.theme, 'Jade world', [0xFF02120F, 0xFF06302B, 0xFF0F766E], UnlockBy.stars, 60),
  Cosmetic(
    'violet',
    CosmeticSlot.theme,
    'Deep violet',
    [0xFF0A0620, 0xFF1E1353, 0xFF6D28D9],
    UnlockBy.perfectStreak,
    10,
  ),
  Cosmetic('solar', CosmeticSlot.theme, 'Solar crown', [0xFF140804, 0xFF3B1608, 0xFFC2410C], UnlockBy.dailyStreak, 100),
];

Cosmetic equipped(Progress progress, CosmeticSlot slot) {
  final options = cosmetics.where((c) => c.slot == slot);
  final id = progress.equipped[slot.name];
  return options.firstWhere((c) => c.id == id && c.isUnlocked(progress), orElse: () => options.first);
}

Set<String> unlockedIds(Progress progress) => {
  for (final c in cosmetics)
    if (c.isUnlocked(progress)) c.id,
};

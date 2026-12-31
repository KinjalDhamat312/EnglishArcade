import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../domain/cosmetics.dart';
import '../../domain/streaks.dart';
import '../../domain/wave.dart';
import '../../theme.dart';

/// Streaks, unlockable looks and nemesis trophies.
class HangarScreen extends StatelessWidget {
  const HangarScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final progress = app.progress;
    final trophies = app.catalog.allWords.where((w) => progress.trophies.contains(w.id)).toList();
    return Scaffold(
      appBar: AppBar(title: Text('Hangar', style: appText(20, weight: 800))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            children: [
              _Streak(
                'Daily streak',
                Icons.local_fire_department_rounded,
                app.dailyStreak,
                progress.daily.best,
                DailyStreak.milestones,
              ),
              const SizedBox(height: 10),
              _Streak(
                'Perfect levels in a row',
                Icons.star_rounded,
                progress.perfect.current,
                progress.perfect.best,
                PerfectStreak.milestones,
              ),
              for (final (slot, title) in const [
                (CosmeticSlot.cannon, 'Cannons'),
                (CosmeticSlot.trail, 'Bullet trails'),
                (CosmeticSlot.theme, 'Planet themes'),
              ]) ...[
                _Heading(title),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final item in cosmetics.where((c) => c.slot == slot))
                      _Item(
                        item: item,
                        open: item.isUnlocked(progress),
                        equipped: equipped(progress, slot).id == item.id,
                        onTap: () => app.update((p) => p.equipped[slot.name] = item.id),
                      ),
                  ],
                ),
              ],
              const _Heading('Nemesis trophies'),
              if (trophies.isEmpty)
                Text(
                  'Miss a word 3 times and it returns as a nemesis. Beat it to win a trophy.',
                  style: appText(14, color: Palette.muted),
                )
              else
                for (final word in trophies)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.emoji_events_rounded, color: Palette.amber),
                    title: Text(nemesisName(word), style: appText(16, weight: 800)),
                    subtitle: Text('${word.en} · ${word.meaning}', style: appText(14, color: Palette.muted)),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 24, 0, 10),
    child: Text(text, style: appText(16, weight: 800)),
  );
}

class _Streak extends StatelessWidget {
  const _Streak(this.title, this.icon, this.current, this.best, this.milestones);

  final String title;
  final IconData icon;
  final int current;
  final int best;
  final List<int> milestones;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Palette.panel,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Palette.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: Palette.muted, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(title, style: appText(16, weight: 800))),
            Text('$current', style: appText(22, weight: 900)),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final m in milestones)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                decoration: BoxDecoration(
                  color: best >= m ? Palette.accent : Palette.panelLight,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text('$m', style: appText(13, weight: 800, color: best >= m ? Palette.onAccent : Palette.muted)),
              ),
            Text('Best $best', style: appText(13, color: Palette.muted)),
          ],
        ),
      ],
    ),
  );
}

class _Item extends StatelessWidget {
  const _Item({required this.item, required this.open, required this.equipped, required this.onTap});

  final Cosmetic item;
  final bool open;
  final bool equipped;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = item.colors.map(Color.new).toList();
    return Semantics(
      button: open,
      selected: equipped,
      child: GestureDetector(
        onTap: open ? onTap : null,
        child: Container(
          width: 158,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Palette.panel,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: equipped ? Palette.accent : Palette.line),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Palette.line),
                  gradient: LinearGradient(
                    colors: !open
                        ? [Palette.panelLight, Palette.panelLight]
                        : colors.length == 1
                        ? [colors.first, colors.first]
                        : colors,
                  ),
                ),
                child: open ? null : Icon(Icons.lock_rounded, size: 17, color: Palette.muted),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.name, style: appText(14, weight: 800, color: open ? Palette.text : Palette.muted)),
                    Text(
                      equipped
                          ? 'Equipped'
                          : open
                          ? 'Tap to use'
                          : item.requirement,
                      style: appText(12, color: equipped ? Palette.text : Palette.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../domain/combat.dart';
import '../../domain/run_plan.dart';
import '../../domain/wave.dart';
import '../../game/shooter_game.dart';
import '../../theme.dart';

class TopBar extends StatelessWidget {
  const TopBar({required this.game, required this.onPause, super.key});

  final ShooterGame game;
  final VoidCallback onPause;

  /// Words passed so far. New words count across the waves that introduce them.
  String get _wordCount {
    final session = game.session;
    final queue = session.queue;
    final passed = queue.total - queue.remaining;
    return session.wave.kind == WaveKind.learn
        ? '${session.waveIndex * LevelCatalog.wordsPerWave + passed} of ${LevelCatalog.wordsPerLevel}'
        : '$passed of ${queue.total}';
  }

  @override
  Widget build(BuildContext context) {
    final session = game.session;
    final combat = session.combat;
    final low = combat.hp <= 8;
    final seconds = game.timeLeft.ceil();
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 14, 8),
      child: Row(
        children: [
          IconButton(onPressed: onPause, tooltip: 'Pause', icon: const Icon(Icons.pause_rounded, size: 28)),
          const SizedBox(width: 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.favorite_rounded, size: 15, color: low ? Palette.red : Palette.accent),
                    const SizedBox(width: 5),
                    Text('${combat.hp}', style: appText(14, weight: 800)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        game.isTimed
                            ? '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')} left'
                            : session.plan.isLevel
                            ? '${session.wave.title} · $_wordCount words'
                            : session.plan.title,
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: appText(12, weight: 700, color: Palette.muted),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                _Bar(value: combat.hp / Combat.maxHp, color: low ? Palette.red : Palette.accent, height: 8),
                if (!session.wave.loops) ...[
                  const SizedBox(height: 4),
                  _Bar(value: session.queue.progress, color: Palette.muted, height: 4),
                ],
              ],
            ),
          ),
          const SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${combat.score}', style: appText(20, weight: 900, height: 1.1)),
              Text(
                combat.combo >= Combat.doubleScoreAt ? 'x2  ${combat.combo} combo' : '${combat.combo} combo',
                style: appText(
                  12,
                  weight: 800,
                  color: combat.combo >= Combat.doubleScoreAt ? Palette.amber : Palette.muted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.value, required this.color, required this.height});

  final double value;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: Container(
        height: height,
        color: Palette.panelLight,
        alignment: Alignment.centerLeft,
        child: AnimatedFractionallySizedBox(
          duration: const Duration(milliseconds: 220),
          widthFactor: value.clamp(0.0, 1.0),
          heightFactor: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(height)),
          ),
        ),
      ),
    );
  }
}

/// Repeats the current target large, with a help button for it.
class TargetPanel extends StatelessWidget {
  const TargetPanel({required this.game, super.key});

  final ShooterGame game;

  @override
  Widget build(BuildContext context) {
    final active = game.target?.active;
    final canHelp = active != null && !active.helped;
    return Container(
      height: 58,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.only(left: 4, right: 14),
      decoration: BoxDecoration(
        color: Palette.panel,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Help',
            onPressed: canHelp ? game.help : null,
            icon: Icon(Icons.help_rounded, size: 26, color: canHelp ? Palette.muted : Palette.line),
          ),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(active?.word.meaning ?? '', style: appText(20, weight: 700, height: 1.4)),
            ),
          ),
          const SizedBox(width: 8),
          if (active != null)
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.5),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text.rich(
                  TextSpan(
                    style: appText(21, weight: 900, spacing: 3),
                    children: [
                      TextSpan(
                        text: active.typed.toUpperCase(),
                        style: TextStyle(color: Palette.accent),
                      ),
                      TextSpan(
                        text: active.hint.toUpperCase(),
                        style: TextStyle(color: active.helped ? Palette.cyan : Palette.muted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Banners, training tips, and the freeze button, drawn over the sky.
class SkyOverlay extends StatelessWidget {
  const SkyOverlay({required this.game, super.key});

  final ShooterGame game;

  @override
  Widget build(BuildContext context) {
    final session = game.session;
    final combat = session.combat;
    return Stack(
      children: [
        if (combat.freezes > 0 || game.isFrozen)
          Positioned(
            right: 10,
            bottom: 40,
            child: Semantics(
              button: true,
              label: 'Freeze meteors',
              child: GestureDetector(
                onTap: game.useFreeze,
                child: Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: game.isFrozen ? Palette.cyan : Palette.panel,
                    border: Border.all(color: Palette.cyan, width: 2),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.ac_unit_rounded, size: 24, color: game.isFrozen ? Palette.space : Palette.cyan),
                      Text(
                        '${combat.freezes}',
                        style: appText(
                          12,
                          weight: 900,
                          color: game.isFrozen ? Palette.space : Palette.cyan,
                          height: 1.1,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (session.plan.mode == RunMode.tutorial && game.phase == GamePhase.playing)
          Align(
            alignment: const Alignment(0, 0.42),
            child: IgnorePointer(child: _Tip(_trainingTip)),
          ),
        if (game.phase == GamePhase.intro) _Banner(title: _introTitle, detail: _introDetail),
        if (game.phase == GamePhase.waveClear && !session.isLastWave)
          const _Banner(title: 'Wave clear!', detail: 'Checkpoint saved'),
      ],
    );
  }

  String get _trainingTip {
    final word = game.target?.active.word;
    if (word == null) return 'Every letter fires a bullet.';
    return game.session.cleared < 2
        ? '${word.meaning} means ${word.en.toUpperCase()}.\nType it to shoot!'
        : 'What is ${word.meaning} in English?\nStuck? Tap the ? icon.';
  }

  String get _introTitle => switch (game.session.plan.mode) {
    RunMode.tutorial => 'Defend the planet!',
    _ => game.session.wave.title,
  };

  String get _introDetail {
    final session = game.session;
    return switch (session.plan.mode) {
      RunMode.tutorial => 'Shoot meteors by spelling English words',
      RunMode.daily => '2 minutes of words you might forget',
      RunMode.endless => 'It keeps getting faster',
      _ when session.waveIndex == LevelCatalog.wordsPerLevel ~/ LevelCatalog.wordsPerWave =>
        session.wave.tasks.length > LevelCatalog.wordsPerLevel
            ? 'This level\'s words + ${session.wave.tasks.length - LevelCatalog.wordsPerLevel} from before'
            : 'Every word from this level, mixed',
      _ when session.waveIndex > LevelCatalog.wordsPerLevel ~/ LevelCatalog.wordsPerWave =>
        'Your most-missed words fight back',
      _ when session.plan.mode == RunMode.remix => 'Your weakest words return',
      _ =>
        'New words ${session.waveIndex * LevelCatalog.wordsPerWave + 1}-'
            '${(session.waveIndex + 1) * LevelCatalog.wordsPerWave} of ${LevelCatalog.wordsPerLevel}',
    };
  }
}

class _Tip extends StatelessWidget {
  const _Tip(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: Palette.panel.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Palette.line),
      ),
      child: Text(text, textAlign: TextAlign.center, style: appText(16, weight: 700)),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Center(
        child: TweenAnimationBuilder<double>(
          key: ValueKey(title),
          tween: Tween(begin: 0.6, end: 1),
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutBack,
          builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, textAlign: TextAlign.center, style: appText(38, weight: 900)),
              const SizedBox(height: 4),
              Text(detail, textAlign: TextAlign.center, style: appText(16, weight: 700)),
            ],
          ),
        ),
      ),
    );
  }
}

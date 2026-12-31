import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../domain/run_plan.dart';
import '../../domain/run_session.dart';
import '../../domain/word.dart';
import '../../theme.dart';
import '../game/game_screen.dart';

class ResultsScreen extends StatelessWidget {
  const ResultsScreen({required this.result, required this.rewards, required this.next, super.key});

  final RunResult result;
  final RunRewards rewards;
  final RunPlan? next;

  RunPlan get _plan => result.plan;

  String get _title => switch (_plan.mode) {
    RunMode.tutorial => 'You are ready!',
    RunMode.daily => 'Mission complete',
    RunMode.endless => rewards.newBest ? 'New best!' : 'Good run!',
    _ => result.stars == 3 ? 'Perfect!' : 'Level clear!',
  };

  @override
  Widget build(BuildContext context) {
    final reviewed = result.missedWords;
    final mastered = result.mastered.where((w) => !reviewed.contains(w)).toList();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 28, 20, 12),
                    children: [
                      Text(_plan.title, style: appText(13, color: Palette.muted)),
                      const SizedBox(height: 4),
                      Text(_title, style: appText(30, weight: 800)),
                      const SizedBox(height: 8),
                      if (_plan.isLevel) _Stars(count: result.stars),
                      const SizedBox(height: 14),
                      if (_plan.mode == RunMode.tutorial) ...const [
                        _Rule(
                          Icons.visibility_rounded,
                          'Read the meaning, type English',
                          'The dots show how many letters the English word has.',
                        ),
                        _Rule(
                          Icons.favorite_rounded,
                          'Watch your HP',
                          'Clear a word to heal. A meteor that lands costs its missing letters.',
                        ),
                        _Rule(
                          Icons.help_rounded,
                          'Stuck? Tap the ? icon',
                          'It shows the answer, but the word comes back until you know it.',
                        ),
                        _Rule(
                          Icons.replay_rounded,
                          '4 tries per word',
                          'A miss or help uses one try. Fail the same word 4 times in a level and it is game over.',
                        ),
                        _Rule(
                          Icons.bolt_rounded,
                          'Keep the combo going',
                          '5 words: double score. 10: freeze. 20: shield. 30: supernova.',
                        ),
                      ] else
                        Surface(
                          child: Row(
                            children: [
                              _Stat('Score', '${result.score}'),
                              _Stat('Accuracy', '${(result.accuracy * 100).round()}%'),
                              _Stat('Best combo', '${result.bestCombo}'),
                            ],
                          ),
                        ),
                      if (rewards.dailyGrew)
                        _Note(Icons.local_fire_department_rounded, Palette.amber, '${rewards.dailyStreak}-day streak'),
                      if (_plan.mode == RunMode.level && rewards.perfectStreak > 1)
                        _Note(Icons.star_rounded, Palette.cyan, '${rewards.perfectStreak} perfect levels in a row'),
                      for (final item in rewards.unlocked)
                        _Note(Icons.lock_open_rounded, Palette.green, 'New ${item.slot.name}: ${item.name}'),
                      if (mastered.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Surface(
                            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                            child: WordList('Mastered', mastered, Palette.muted),
                          ),
                        ),
                      if (reviewed.isNotEmpty) WordList('Practise these', reviewed, Palette.red),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                  child: Column(
                    children: [
                      if (next case final next?)
                        PushButton(
                          label: switch (next.mode) {
                            RunMode.remix => 'Play ${next.title}',
                            _ => _plan.mode == RunMode.tutorial ? 'Start level 1' : 'Next level',
                          },
                          expand: true,
                          onTap: () => _open(context, next),
                        ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          if (_plan.mode != RunMode.tutorial) ...[
                            Expanded(
                              child: PushButton(
                                label: 'Play again',
                                secondary: true,
                                expand: true,
                                onTap: () => _open(context, _again(context)),
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: PushButton(
                              label: 'All levels',
                              secondary: true,
                              expand: true,
                              onTap: () => Navigator.of(context).pop(),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _open(BuildContext context, RunPlan plan) => Navigator.of(context).pushReplacement(GameScreen.route(plan));

  RunPlan _again(BuildContext context) {
    final app = AppScope.read(context);
    return app.catalog.again(_plan, app.progress, app.today);
  }
}

class _Stars extends StatelessWidget {
  const _Stars({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$count of 3 stars',
      child: Row(
        children: [
          for (var i = 0; i < 3; i++)
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: Duration(milliseconds: 450 + i * 280),
              curve: Interval(i * 0.25, 1, curve: Curves.elasticOut),
              builder: (_, t, child) => Transform.scale(scale: t, child: child),
              child: Icon(
                i < count ? Icons.star_rounded : Icons.star_outline_rounded,
                size: 28,
                color: i < count ? Palette.accent : Palette.line,
              ),
            ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value, style: appText(22, weight: 800)),
        Text(label, style: appText(13, color: Palette.muted)),
      ],
    ),
  );
}

class _Rule extends StatelessWidget {
  const _Rule(this.icon, this.title, this.detail);

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Palette.panel,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Palette.line),
    ),
    child: Row(
      children: [
        Icon(icon, color: Palette.muted, size: 22),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: appText(16, weight: 800)),
              Text(detail, style: appText(14, color: Palette.muted)),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.icon, this.color, this.text);

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Row(
      children: [
        Icon(icon, color: Palette.muted, size: 18),
        const SizedBox(width: 8),
        Flexible(child: Text(text, style: appText(14, weight: 700))),
      ],
    ),
  );
}

class WordList extends StatelessWidget {
  const WordList(this.title, this.words, this.color, {super.key});

  final String title;
  final List<Word> words;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$title (${words.length})', style: appText(15, weight: 800, color: color)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final w in words)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: Palette.panelLight, borderRadius: BorderRadius.circular(10)),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: '${w.en}  ', style: appText(15, weight: 800)),
                      TextSpan(
                        text: w.meaning,
                        style: appText(15, color: Palette.muted),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

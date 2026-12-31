import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../domain/dictation/dictation_session.dart';
import '../../theme.dart';
import 'echo_play_screen.dart';
import 'echo_widgets.dart';
import 'sentence_compare.dart';

class EchoResultScreen extends StatelessWidget {
  const EchoResultScreen({required this.result, required this.rewards, super.key});

  final EchoResult result;
  final EchoRewards rewards;

  static Route<void> route(EchoResult result, EchoRewards rewards) => MaterialPageRoute(
    builder: (_) => EchoResultScreen(result: result, rewards: rewards),
  );

  String get _title => result.isEmpty
      ? 'Nothing written'
      : switch (result.stars) {
          3 => 'Excellent',
          2 => 'Great listening',
          1 => 'Good start',
          _ => 'Keep practising',
        };

  String get _nextGoal => switch (result.stars) {
    3 => 'All three stars',
    2 => '95% for three stars',
    1 => '85% for two stars',
    _ => '70% for your first star',
  };

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final check = result.check;
    final next = app.passages[(app.passages.indexWhere((p) => p.id == result.passage.id) + 1) % app.passages.length];
    final compared = check.bySentence(result.passage.sentences);
    final gaps = check.pieces.where((p) => p.isGap).length;
    final wrong = check.pieces.where((p) => !p.isCorrect && !p.isGap).length;
    final news = [
      if (rewards.newBest) 'New best score',
      if (rewards.dailyGrew) '${rewards.dailyStreak}-day streak',
      if (rewards.opened case final mode?) '${mode.label} mode is open',
    ].join('  ·  ');

    return Scaffold(
      appBar: AppBar(
        title: Text(result.passage.title, style: appText(17, weight: 800)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 20),
            child: Text(
              '${result.mode.label}  ·  ${speedLabel(result.speed)}',
              style: appText(13, color: Palette.muted),
            ),
          ),
        ],
      ),
      body: Centered(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Accuracy', style: appText(13, color: Palette.muted)),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${result.accuracyPercent}%',
                          style: appText(60, weight: 700, spacing: -2.5, height: 1.15),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 11),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(_title, textAlign: TextAlign.right, style: appText(15, weight: 800)),
                                Text(
                                  _nextGoal,
                                  textAlign: TextAlign.right,
                                  style: appText(13, color: Palette.muted),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: check.accuracy,
                        minHeight: 3,
                        color: Palette.accent,
                        backgroundColor: Palette.line,
                      ),
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        _Stat('Score', '${result.score}'),
                        _Stat('Words per minute', '${result.wordsPerMinute}'),
                        _Stat('Longest run', '${result.longestChain}'),
                      ],
                    ),
                    if (news.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Text(news, style: appText(13, weight: 700)),
                      ),
                    const SizedBox(height: 28),
                    Text('Your answer', style: appText(17, weight: 800)),
                    const SizedBox(height: 3),
                    Text('What was said, with what you wrote underneath', style: appText(13, color: Palette.muted)),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 16,
                      children: [
                        Text('$wrong wrong', style: appText(13, weight: 700, color: Palette.red)),
                        Text('$gaps missed or extra', style: appText(13, weight: 700, color: Palette.amber)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    for (final (i, sentence) in result.passage.sentences.indexed)
                      SentenceCompare(
                        sentence: sentence,
                        pieces: compared[i],
                        onTap: () => _hear(context, app, sentence),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
              child: Column(
                children: [
                  PushButton(
                    label: 'Next paragraph',
                    expand: true,
                    onTap: () => _open(context, EchoPlayScreen.route(next, mode: result.mode)),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: PushButton(
                          label: 'Try again',
                          secondary: true,
                          expand: true,
                          onTap: () => _open(context, EchoPlayScreen.route(result.passage, mode: result.mode)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: PushButton(
                          label: 'All paragraphs',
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
    );
  }

  void _open(BuildContext context, Route<void> route) => Navigator.of(context).pushReplacement(route);

  Future<void> _hear(BuildContext context, AppState app, String sentence) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await app.speaker.stop();
      await app.speaker.speak(sentence, result.speed);
    } catch (error) {
      debugPrint('Speech failed: $error');
      messenger.showSnackBar(const SnackBar(content: Text('The voice could not speak on this device.')));
    }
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
        Text(value, style: appText(19, weight: 800)),
        Text(label, style: appText(12, color: Palette.muted)),
      ],
    ),
  );
}

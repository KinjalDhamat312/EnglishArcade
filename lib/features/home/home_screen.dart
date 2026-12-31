import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../theme.dart';
import '../dictation/echo_screen.dart';
import '../map/map_screen.dart';
import '../settings/settings_sheet.dart';

class _Game {
  const _Game(this.name, this.tagline, this.icon, this.status, this.screen);

  final String name;
  final String tagline;
  final IconData icon;
  final String Function(AppState) status;
  final Widget Function() screen;
}

final _games = [
  _Game(
    'Word Shooter',
    'Type the word before it lands',
    Icons.rocket_launch_rounded,
    (app) => '${app.progress.totalStars} stars earned',
    () => const MapScreen(),
  ),
  _Game('Echo', 'Listen, write, stay present', Icons.graphic_eq_rounded, (app) {
    final done = app.progress.echoCompleted.length;
    return done == 0
        ? '${app.passages.length} paragraphs to try'
        : '$done of ${app.passages.length} paragraphs · best ${app.progress.echoBestAccuracy}%';
  }, () => const EchoScreen()),
];

/// Where the player picks a game.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 16, 16, 16),
              children: [
                Row(
                  children: [
                    const Spacer(),
                    IconButton(
                      tooltip: 'Settings',
                      icon: const Icon(Icons.tune_rounded),
                      onPressed: () => showSettings(context),
                    ),
                  ],
                ),
                const SizedBox(height: 40),
                Text('English Arcade', style: appText(32, weight: 800)),
                const SizedBox(height: 6),
                Text('Practise a little every day', style: appText(15, color: Palette.muted)),
                const SizedBox(height: 6),
                Text('${app.dailyStreak}-day streak', style: appText(14, weight: 700)),
                const SizedBox(height: 24),
                for (final game in _games)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _GameCard(game: game, status: game.status(app)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GameCard extends StatelessWidget {
  const _GameCard({required this.game, required this.status});

  final _Game game;
  final String status;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Material(
      color: Palette.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Palette.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => game.screen())),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(game.icon, color: Palette.text, size: 24),
              const SizedBox(height: 28),
              Row(
                children: [
                  Expanded(child: Text(game.name, style: appText(20, weight: 800))),
                  Icon(Icons.arrow_forward_rounded, color: Palette.muted, size: 20),
                ],
              ),
              const SizedBox(height: 4),
              Text(game.tagline, style: appText(14, color: Palette.muted)),
              Divider(height: 28, color: Palette.line),
              Text(status, style: appText(13, color: Palette.muted)),
            ],
          ),
        ),
      ),
    ),
  );
}

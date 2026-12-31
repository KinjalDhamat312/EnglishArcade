import 'dart:async';
import 'dart:math';

import 'package:flame/game.dart' show GameWidget;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_state.dart';
import '../../data/feedback_service.dart';
import '../../domain/cosmetics.dart';
import '../../domain/run_plan.dart';
import '../../domain/run_session.dart';
import '../../domain/word.dart';
import '../../game/shooter_game.dart';
import '../../theme.dart';
import '../results/results_screen.dart';
import '../settings/settings_sheet.dart';
import 'game_hud.dart';
import 'letter_keyboard.dart';

class GameScreen extends StatefulWidget {
  const GameScreen({required this.plan, super.key});

  final RunPlan plan;

  static Route<void> route(RunPlan plan) => PageRouteBuilder(
    pageBuilder: (_, __, ___) => GameScreen(plan: plan),
    transitionsBuilder: (_, animation, __, child) => FadeTransition(opacity: animation, child: child),
  );

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with WidgetsBindingObserver {
  late final AppState _app;
  late final ShooterGame _game;
  bool _paused = false;
  bool _usedKeys = false;
  bool _touched = false;

  @override
  void initState() {
    super.initState();
    _app = AppScope.read(context);
    final progress = _app.progress;
    _game = ShooterGame(
      session: RunSession(widget.plan, progress, today: _app.today, resume: progress.checkpoint),
      feedback: _app.feedback,
      look: GameLook(
        cannon: equipped(progress, CosmeticSlot.cannon),
        trail: equipped(progress, CosmeticSlot.trail),
        theme: equipped(progress, CosmeticSlot.theme),
      ),
      reducedMotion: progress.settings.reducedMotion,
      onFinished: _finished,
      onSave: _waveSaved,
    );
    HardwareKeyboard.instance.addHandler(_onKey);
    WidgetsBinding.instance.addObserver(this);
    _app.feedback.startMusic();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    WidgetsBinding.instance.removeObserver(this);
    _game.hud.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    unawaited(_app.save());
    _setPaused(true);
    _app.feedback.stopMusic();
  }

  void _waveSaved() => unawaited(_app.save());

  void _finished(RunResult result) {
    final rewards = _app.finish(result);
    _app.feedback
      ..stopMusic()
      ..play(Sfx.win);
    final next = widget.plan.isLevel
        ? _app.catalog.next(widget.plan, _app.progress, _app.today)
        : widget.plan.mode == RunMode.tutorial
        ? _app.catalog.level(Tier.easy, 1, _app.progress, _app.today)
        : null;
    // Let the last explosion finish before leaving.
    Future.delayed(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => ResultsScreen(result: result, rewards: rewards, next: next),
        ),
      );
    });
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent || !(ModalRoute.of(context)?.isCurrent ?? false)) return false;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _setPaused(!_paused);
      return true;
    }
    if (_paused) return false;
    if (key == LogicalKeyboardKey.space) {
      _game.switchTarget();
      return true;
    }
    if (key == LogicalKeyboardKey.slash || key == LogicalKeyboardKey.question) {
      _game.help();
      return true;
    }
    final keys = HardwareKeyboard.instance;
    if (keys.isMetaPressed || keys.isControlPressed) return false;
    final label = key.keyLabel.toLowerCase();
    if (!RegExp(r'^[a-z]$').hasMatch(label)) return false;
    if (!_usedKeys) setState(() => _usedKeys = true);
    _type(label);
    return true;
  }

  void _type(String letter) {
    if (!_touched) {
      _touched = true;
      // Browsers only allow audio after the first key or tap.
      if (kIsWeb) _app.feedback.syncMusic();
    }
    _game.typeLetter(letter);
  }

  void _setPaused(bool value) {
    if (_paused == value || _game.phase == GamePhase.finished) return;
    if (value && _game.phase == GamePhase.dead) return;
    setState(() => _paused = value);
    if (value) {
      _game.pauseEngine();
      _app.feedback.stopMusic();
    } else {
      _game.resumeEngine();
      _app.feedback.startMusic();
    }
  }

  void _leave() {
    unawaited(_app.save());
    if (widget.plan.mode == RunMode.tutorial) _app.update((p) => p.tutorialDone = true);
    _app.feedback.stopMusic();
    Navigator.of(context).pop();
  }

  bool _showKeyboard(BuildContext context) {
    if (_usedKeys && kIsWeb) return false;
    final platform = defaultTargetPlatform;
    return platform == TargetPlatform.android ||
        platform == TargetPlatform.iOS ||
        MediaQuery.sizeOf(context).width < 700;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _setPaused(!_paused);
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: ListenableBuilder(
                listenable: _game.hud,
                builder: (context, sky) => Column(
                  children: [
                    TopBar(game: _game, onPause: () => _setPaused(true)),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            sky!,
                            SkyOverlay(game: _game),
                            if (_paused) _pauseMenu(),
                            if (_game.phase == GamePhase.dead) _deadMenu(),
                          ],
                        ),
                      ),
                    ),
                    if (_game.phase == GamePhase.dead) const SizedBox(height: 8) else TargetPanel(game: _game),
                    if (_game.phase == GamePhase.dead)
                      const SizedBox.shrink()
                    else if (_showKeyboard(context))
                      LetterKeyboard(
                        onLetter: _type,
                        onSwitch: _game.switchTarget,
                        highlight: widget.plan.mode == RunMode.tutorial && _game.session.cleared < 2
                            ? _game.target?.active.nextLetter ?? ''
                            : '',
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
                        child: Text(
                          'Type to shoot · Space: switch · ?: help · Esc: pause',
                          textAlign: TextAlign.center,
                          style: appText(13, color: Palette.muted),
                        ),
                      ),
                  ],
                ),
                child: Listener(
                  onPointerDown: (e) => _game.tapAt(e.localPosition),
                  child: GameWidget(game: _game, autofocus: false),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _pauseMenu() => _Menu(
    title: 'Paused',
    children: [
      PushButton(label: 'Resume', icon: Icons.play_arrow_rounded, expand: true, onTap: () => _setPaused(false)),
      PushButton(
        label: 'Settings',
        icon: Icons.tune_rounded,
        secondary: true,
        expand: true,
        onTap: () => showSettings(context, appearance: false),
      ),
      PushButton(
        label: widget.plan.mode == RunMode.tutorial ? 'Skip training' : 'Leave game',
        icon: Icons.logout_rounded,
        secondary: true,
        expand: true,
        onTap: _leave,
      ),
    ],
  );

  void _restartLevel() {
    unawaited(_app.save());
    Navigator.of(context).pushReplacement(GameScreen.route(_app.catalog.again(widget.plan, _app.progress, _app.today)));
  }

  Widget _deadMenu() {
    final session = _game.session;
    final leave = PushButton(label: 'Leave game', secondary: true, expand: true, onTap: _leave);
    if (widget.plan.mode == RunMode.endless) {
      return _Menu(
        title: 'Great run!',
        detail: 'You cleared ${session.cleared} words',
        children: [
          PushButton(
            label: 'See results',
            expand: true,
            onTap: () {
              _game.phase = GamePhase.finished;
              _finished(session.result());
              _game.hud.changed();
            },
          ),
        ],
      );
    }
    final words = WordList('Words to learn', session.missedWords, Palette.amber);
    if (session.lostTo case final word?) {
      return _Menu(
        title: 'Game over',
        detail:
            '${word.meaning} means ${word.en.toUpperCase()}.\nThat was try ${RunSession.maxTries} of ${RunSession.maxTries}.',
        words: words,
        children: [
          PushButton(label: 'Restart level', icon: Icons.replay_rounded, expand: true, onTap: _restartLevel),
          leave,
        ],
      );
    }
    return _Menu(
      title: 'Shields down',
      detail: 'Only this wave restarts. Your learned words are safe.',
      words: words,
      children: [
        PushButton(
          label: 'Retry wave',
          icon: Icons.replay_rounded,
          expand: true,
          onTap: () {
            _app.feedback.startMusic();
            _game.retryWave();
          },
        ),
        leave,
      ],
    );
  }
}

class _Menu extends StatelessWidget {
  const _Menu({required this.title, required this.children, this.detail, this.words});

  final String title;
  final String? detail;

  /// Scrolls on its own, so a long list never pushes the buttons off screen.
  final WordList? words;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Palette.space.withValues(alpha: 0.72),
      child: LayoutBuilder(
        builder: (context, box) => Center(
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Surface(
                padding: const EdgeInsets.fromLTRB(20, 26, 20, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, textAlign: TextAlign.center, style: appText(26, weight: 800)),
                    if (detail case final detail?)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(detail, textAlign: TextAlign.center, style: appText(16, weight: 700)),
                      ),
                    if (words case final words?)
                      ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: max(100, box.maxHeight - 330)),
                        child: SingleChildScrollView(child: words),
                      ),
                    const SizedBox(height: 18),
                    for (final child in children) Padding(padding: const EdgeInsets.only(bottom: 10), child: child),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

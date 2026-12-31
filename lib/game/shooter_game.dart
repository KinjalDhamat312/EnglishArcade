import 'dart:math';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../data/feedback_service.dart';
import '../domain/combat.dart';
import '../domain/cosmetics.dart';
import '../domain/difficulty.dart';
import '../domain/run_plan.dart';
import '../domain/run_session.dart';
import '../domain/wave.dart';
import '../domain/word.dart';
import '../theme.dart';
import 'backdrop.dart';
import 'cannon.dart';
import 'effects.dart';
import 'meteor.dart';

enum GamePhase { intro, playing, waveClear, dead, finished }

class GameLook {
  const GameLook({required this.cannon, required this.trail, required this.theme});

  final Cosmetic cannon;
  final Cosmetic trail;
  final Cosmetic theme;
}

/// Notifies the Flutter HUD that something it shows has changed.
class HudSignal extends ChangeNotifier {
  void changed() => notifyListeners();
}

class ShooterGame extends FlameGame {
  ShooterGame({
    required this.session,
    required this.feedback,
    required this.look,
    required this.reducedMotion,
    required this.onFinished,
    required this.onSave,
  });

  final RunSession session;
  final FeedbackService feedback;
  final GameLook look;
  final bool reducedMotion;
  final void Function(RunResult) onFinished;
  final VoidCallback onSave;

  static const freezeSeconds = 5.0;
  static const _dangerFrom = 0.82;

  final hud = HudSignal();
  final random = Random();
  final List<Meteor> meteors = [];
  late final Effects effects;
  late final Cannon cannon;

  GamePhase phase = GamePhase.intro;
  Meteor? target;
  double freezeLeft = 0;
  double danger = 0;
  double timeLeft = LevelCatalog.dailySeconds.toDouble();

  double _phaseTime = 0;
  double _spawnIn = 0;
  double _slowFor = 0;
  double _shake = 0;
  int _shownSecond = -1;
  bool _ready = false;

  double get groundY => size.y - 24;
  bool get isFrozen => freezeLeft > 0;
  bool get isTimed => session.plan.mode == RunMode.daily;

  Difficulty get difficulty => switch (session.plan.mode) {
    RunMode.tutorial => Difficulty.tutorial,
    RunMode.daily => Difficulty.daily,
    RunMode.endless => Difficulty.endless(session.cleared),
    RunMode.level => Difficulty.forLevel(session.plan.tier, session.plan.level),
    RunMode.remix => Difficulty.forLevel(session.plan.tier, 10 + session.plan.level),
  };

  @override
  Color backgroundColor() => Color(look.theme.colors.first);

  @override
  Future<void> onLoad() async {
    effects = Effects()..priority = 30;
    cannon = Cannon()..priority = 20;
    await addAll([Backdrop()..priority = 0, cannon, effects]);
    _ready = true;
  }

  // ---- Input -------------------------------------------------------------

  void typeLetter(String letter) {
    if (paused || phase != GamePhase.playing) return;
    var aim = target;
    if (aim == null) return;
    if (aim.active.typed.isEmpty && !aim.active.accepts(letter)) {
      final better = _lowest((m) => m.active.accepts(letter));
      if (better != null) aim = target = better;
    }
    if (!aim.active.type(letter)) {
      session.wrongLetter();
      aim.wobble();
      feedback
        ..play(Sfx.wrong, volume: 0.4)
        ..buzz(Buzz.light);
      hud.changed();
      return;
    }
    session.hitLetter(helped: aim.active.helped);
    feedback
      ..play(Sfx.shoot, volume: 0.45)
      ..buzz(Buzz.light);
    aim.textChanged();
    final done = aim.active.isComplete;
    if (done) _answered(aim);
    final hit = aim;
    cannon.fire(hit, () => hit.isDying ? _explode(hit) : hit.hit());
    hud.changed();
  }

  void switchTarget() {
    if (paused || phase != GamePhase.playing || meteors.length < 2) return;
    final ordered = [...meteors]..sort((a, b) => b.progress.compareTo(a.progress));
    aimAt(ordered[(ordered.indexOf(target ?? ordered.last) + 1) % ordered.length]);
  }

  void aimAt(Meteor meteor) {
    if (paused || phase != GamePhase.playing || !meteors.contains(meteor)) return;
    target = meteor;
    hud.changed();
  }

  /// Shows the answer on [meteor], or on the current target.
  void help([Meteor? meteor]) {
    final chosen = meteor ?? target;
    if (paused || phase != GamePhase.playing || chosen == null || chosen.active.helped) return;
    chosen.active.helped = true;
    chosen.showHelp();
    target = chosen;
    hud.changed();
  }

  void tapAt(Offset point) {
    for (final m in meteors.reversed) {
      if (!m.active.helped && (m.helpSpot - point).distance < 24) return help(m);
    }
    for (final m in meteors.reversed) {
      if (m.toRect().inflate(12).contains(point)) return aimAt(m);
    }
  }

  void useFreeze() {
    if (paused || phase != GamePhase.playing || isFrozen || !session.combat.useFreeze()) return;
    freezeLeft = freezeSeconds;
    effects.flash(Palette.cyan);
    feedback.play(Sfx.power);
    hud.changed();
  }

  void retryWave() {
    if (phase != GamePhase.dead || session.lostTo != null) return;
    _clearMeteors();
    session.restartWave();
    _enter(GamePhase.intro);
  }

  // ---- Loop --------------------------------------------------------------

  @override
  void update(double dt) {
    final step = min(dt, 0.05);
    if (_ready) _tick(step);
    super.update(_slowFor > 0 && !reducedMotion ? step * 0.4 : step);
  }

  void _tick(double dt) {
    _phaseTime += dt;
    _shake = max(0, _shake - dt * 3);
    _slowFor = max(0, _slowFor - dt);

    var near = 0.0;
    for (final m in meteors) {
      if (m.progress <= _dangerFrom) continue;
      near = max(near, (m.progress - _dangerFrom) / (1 - _dangerFrom));
      if (!m.warned && phase == GamePhase.playing) {
        m.warned = true;
        _slowFor = 0.45;
      }
    }
    danger += (near - danger) * min(1, dt * 8);

    switch (phase) {
      case GamePhase.intro:
        if (_phaseTime > 1.3) _enter(GamePhase.playing);
      case GamePhase.playing:
        _play(dt);
      case GamePhase.waveClear:
        if (_phaseTime > 1.0) _advance();
      case GamePhase.dead || GamePhase.finished:
        break;
    }
  }

  void _play(double dt) {
    if (isTimed) {
      timeLeft = max(0, timeLeft - dt);
      if (timeLeft.ceil() != _shownSecond) {
        _shownSecond = timeLeft.ceil();
        hud.changed();
      }
      if (timeLeft == 0) return _finish();
    }
    if (isFrozen) {
      freezeLeft = max(0, freezeLeft - dt);
      if (!isFrozen) hud.changed();
      return;
    }
    if (session.queue.isComplete) return _enter(GamePhase.waveClear);

    _spawnIn -= dt;
    if (meteors.isEmpty) _spawnIn = min(_spawnIn, 0.25);
    if (_spawnIn <= 0 && meteors.length < difficulty.maxMeteors) {
      final spawn = session.queue.next();
      if (spawn != null) _launch(spawn);
      _spawnIn = difficulty.spawnSeconds;
    }
  }

  void _enter(GamePhase next) {
    phase = next;
    _phaseTime = 0;
    if (next == GamePhase.playing) _spawnIn = 0;
    if (next == GamePhase.waveClear) {
      feedback.play(Sfx.power);
      if (!session.isLastWave) effects.confetti(Offset(size.x / 2, size.y * 0.4), 26);
    }
    hud.changed();
  }

  void _advance() {
    if (session.isLastWave) return _finish();
    session.nextWave();
    onSave();
    _enter(GamePhase.intro);
  }

  void _finish() {
    _clearMeteors();
    phase = GamePhase.finished;
    hud.changed();
    onFinished(session.result());
  }

  // ---- Meteors -----------------------------------------------------------

  void _launch(Spawn spawn) {
    // Try a few lanes and keep the one furthest from other recent meteors.
    var lane = 0.5;
    var bestGap = -1.0;
    for (var i = 0; i < 8; i++) {
      final candidate = random.nextDouble();
      final gap = meteors.fold(1.0, (g, m) => min(g, (m.lane - candidate).abs() + m.progress * 0.5));
      if (gap > bestGap) {
        bestGap = gap;
        lane = candidate;
      }
    }
    final slower = switch (spawn.kind) {
      SpawnKind.normal => 1.0,
      SpawnKind.nemesis => 1.3,
      SpawnKind.boss => 1.6,
    };
    final meteor = Meteor(
      spawn,
      lane: spawn.kind == SpawnKind.boss ? 0.5 : lane,
      fallSeconds: difficulty.fallSeconds * slower,
    )..priority = 10;
    meteors.add(meteor);
    add(meteor);
    target ??= meteor;
    if (spawn.kind != SpawnKind.normal) feedback.buzz(Buzz.heavy);
    hud.changed();
  }

  Meteor? _lowest(bool Function(Meteor) test) {
    Meteor? found;
    for (final m in meteors) {
      if (test(m) && (found == null || m.progress > found.progress)) found = m;
    }
    return found;
  }

  void _answered(Meteor meteor) {
    final answered = meteor.active;
    feedback.say(answered.answer);
    if (answered.helped) return _answeredWithHelp(meteor, answered);
    final power = session.answered(answered);
    meteor.spawn.layers.removeAt(0);
    if (meteor.spawn.layers.isEmpty) {
      session.destroyed(meteor.spawn, answered.word);
      meteor.isDying = true;
      meteors.remove(meteor);
      target = _lowest((_) => true);
    } else {
      meteor.nextLayer(pushBack: meteor.spawn.kind == SpawnKind.boss ? 0.4 : 0.25);
    }
    effects.label('+${answered.answer.length} HP', meteor.spot - const Offset(0, 52), Palette.green);
    if (power != null) _grant(power);
  }

  void _answeredWithHelp(Meteor meteor, ActiveWord answered) {
    session.answeredWithHelp(meteor.spawn, answered);
    if (meteor.spawn.kind == SpawnKind.boss) {
      meteor.spawn.layers
        ..removeAt(0)
        ..add(ActiveWord(answered.word, answered.stage));
      meteor.nextLayer(pushBack: 0.4);
    } else {
      meteor.isDying = true;
      meteors.remove(meteor);
      target = _lowest((_) => true);
    }
    effects.label('COMES BACK', meteor.spot - const Offset(0, 52), Palette.cyan);
    if (session.lostTo != null) _lose();
  }

  void _grant(Power power) {
    feedback
      ..play(Sfx.power)
      ..buzz(Buzz.medium);
    final (text, color) = switch (power) {
      Power.freeze => ('FREEZE READY', Palette.cyan),
      Power.shield => ('SHIELD UP', Palette.accent),
      Power.supernova => ('SUPERNOVA!', Palette.amber),
    };
    effects.label(text, Offset(size.x / 2, size.y * 0.35), color, size: 30, life: 1.4);
    if (power == Power.supernova) _supernova();
  }

  void _supernova() {
    effects.flash(Palette.amber);
    _shakeBy(1);
    for (final m in [...meteors]) {
      if (m.spawn.kind == SpawnKind.boss) {
        m.progress = 0;
        continue;
      }
      session.queue.returnLater(m.spawn);
      _explode(m);
      meteors.remove(m);
    }
    target = _lowest((_) => true);
  }

  void _explode(Meteor meteor) {
    final big = meteor.spawn.kind != SpawnKind.normal;
    effects.explosion(meteor.spot, big ? 2 : 1);
    _shakeBy(big ? 1 : 0.35);
    feedback
      ..play(Sfx.explode)
      ..buzz(big ? Buzz.heavy : Buzz.medium);
    meteor.removeFromParent();
  }

  void landed(Meteor meteor) {
    if (phase != GamePhase.playing) return;
    final active = meteor.active;
    final landing = session.landed(meteor.spawn, active);
    final at = Offset(meteor.spot.dx, groundY - 34);
    effects
      ..impact(Offset(at.dx, groundY), landing.shielded ? Palette.cyan : Palette.red)
      ..label(
        landing.shielded ? 'BLOCKED' : '-${landing.damage} HP',
        at,
        landing.shielded ? Palette.cyan : Palette.red,
      );
    feedback
      ..play(Sfx.miss)
      ..buzz(Buzz.heavy);
    _shakeBy(0.8);

    if (meteor.spawn.kind == SpawnKind.boss) {
      final layers = meteor.spawn.layers..removeAt(0);
      layers.add(ActiveWord(active.word, Stage.recall));
      meteor
        ..nextLayer(pushBack: 1)
        ..warned = false;
    } else {
      meteors.remove(meteor);
      meteor.removeFromParent();
      if (target == meteor) target = _lowest((_) => true);
    }
    if (landing.isDead || session.lostTo != null) _lose();
    hud.changed();
  }

  void _lose() {
    feedback.play(Sfx.lose);
    _enter(GamePhase.dead);
  }

  void _clearMeteors() {
    for (final m in meteors) {
      m.removeFromParent();
    }
    meteors.clear();
    target = null;
    freezeLeft = 0;
  }

  // ---- Screen shake ------------------------------------------------------

  void _shakeBy(double amount) {
    if (!reducedMotion) _shake = max(_shake, amount);
  }

  @override
  void renderTree(Canvas canvas) {
    if (_shake <= 0) return super.renderTree(canvas);
    final reach = _shake * _shake * 9;
    canvas
      ..save()
      ..translate((random.nextDouble() - 0.5) * reach, (random.nextDouble() - 0.5) * reach);
    super.renderTree(canvas);
    canvas.restore();
  }
}

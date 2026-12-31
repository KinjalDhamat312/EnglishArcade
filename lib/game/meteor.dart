import 'dart:math';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import '../domain/run_session.dart';
import '../domain/wave.dart';
import '../domain/word.dart';
import '../theme.dart';
import 'shooter_game.dart';

/// A falling rock carrying a meaning. Position is stored as fractions so the
/// game survives rotation and window resizing.
class Meteor extends PositionComponent with HasGameReference<ShooterGame> {
  Meteor(this.spawn, {required this.lane, required this.fallSeconds})
    : active = spawn.layers.first,
      super(anchor: Anchor.center);

  final Spawn spawn;

  /// Horizontal place, from 0 (left) to 1 (right).
  final double lane;
  final double fallSeconds;

  /// How far it has fallen: 0 at the top, 1 on the ground.
  double progress = 0;
  double _shownProgress = 0;
  bool warned = false;
  bool isDying = false;
  ActiveWord active;

  final _random = Random();
  late Path _body;
  late Paint _fill;
  late Paint _tail;
  late TextPainter _meaning;
  late TextPainter _letters;
  TextPainter? _name;
  late final TextPainter _helpMark = _text('?', appText(15, weight: 900, color: Palette.space));
  final List<Path> _cracks = [];
  double _wobble = 0;
  double _hitGlow = 0;
  double _age = 0;

  Color get _accent => switch (spawn.kind) {
    SpawnKind.normal => Palette.muted.withValues(alpha: 0.55),
    SpawnKind.nemesis => Palette.red,
    SpawnKind.boss => Palette.purple,
  };

  Offset get spot => Offset(position.x, position.y);

  /// Centre of the help icon, on the top right corner.
  Offset get helpSpot => spot + Offset(size.x / 2 - 7, 7 - size.y / 2);

  @override
  Future<void> onLoad() async {
    final fails = game.session.failsOf(active.word);
    if (spawn.name case final name?) {
      _name = _text(name.toUpperCase(), appText(11, weight: 900, color: _accent, spacing: 1.5));
    } else if (fails > 0) {
      final isLast = fails == RunSession.maxTries - 1;
      _name = _text(
        isLast ? 'LAST TRY' : 'TRY ${fails + 1} OF ${RunSession.maxTries}',
        appText(11, weight: 900, color: isLast ? Palette.red : Palette.muted, spacing: 1),
      );
    }
    _layout();
    _place();
  }

  TextPainter _text(String value, TextStyle style) => TextPainter(
    text: TextSpan(text: value, style: style),
    textDirection: TextDirection.ltr,
  )..layout();

  void _layout() {
    final big = spawn.kind != SpawnKind.normal;
    _meaning = _text(active.word.meaning, appText(big ? 24 : 20, weight: 700, height: 1.35));
    textChanged();
    final width = max(max(_meaning.width, _letters.width), _name?.width ?? 0) + (big ? 60 : 44);
    size = Vector2(max(big ? 170 : 96, width), big ? 108 : 78);
    _cracks.clear();
    _buildBody();
  }

  void _buildBody() {
    _body = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & Size(size.x, size.y), const Radius.circular(14)));

    final rock = Color.lerp(Palette.panel, _accent, spawn.kind == SpawnKind.normal ? 0 : 0.3)!;
    _fill = Paint()..shader = ui.Gradient.radial(Offset(size.x * 0.35, size.y * 0.2), size.x * 0.8, [rock, rock]);
    final flame = spawn.kind == SpawnKind.normal ? Palette.muted : _accent;
    _tail = Paint()
      ..shader = ui.Gradient.linear(Offset(0, size.y * 0.5), Offset(0, -size.y * 0.9), [
        flame.withValues(alpha: 0.18),
        flame.withValues(alpha: 0),
      ]);
  }

  void textChanged() {
    final style = appText(spawn.kind == SpawnKind.normal ? 16 : 19, weight: 900, spacing: 2.5);
    _letters = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        style: style,
        children: [
          TextSpan(
            text: active.typed.toUpperCase(),
            style: style.copyWith(color: Palette.accent),
          ),
          TextSpan(
            text: active.hint.toUpperCase(),
            style: style.copyWith(color: Palette.muted),
          ),
        ],
      ),
    )..layout();
  }

  void showHelp() {
    if (isLoaded) _layout();
  }

  void nextLayer({required double pushBack}) {
    active = spawn.layers.first;
    progress = max(0, progress - pushBack);
    if (progress < 0.8) warned = false;
    _layout();
  }

  void wobble() => _wobble = 1;

  void hit() {
    if (!isLoaded || isRemoved) return;
    _hitGlow = 1;
    game.effects.sparks(spot, 6);
    var at = Offset(size.x * (0.2 + _random.nextDouble() * 0.6), _random.nextBool() ? 4 : size.y - 4);
    final crack = Path()..moveTo(at.dx, at.dy);
    final down = at.dy < size.y / 2 ? 1 : -1;
    for (var i = 0; i < 4; i++) {
      at += Offset((_random.nextDouble() - 0.5) * 26, down * (5 + _random.nextDouble() * 9));
      crack.lineTo(at.dx.clamp(8, size.x - 8), at.dy.clamp(6, size.y - 6));
    }
    _cracks.add(crack);
  }

  @override
  void update(double dt) {
    _age += dt;
    _wobble = max(0, _wobble - dt * 4);
    _hitGlow = max(0, _hitGlow - dt * 5);
    if (!isDying && !game.isFrozen && game.phase == GamePhase.playing) {
      progress += dt / fallSeconds;
    }
    // Glide to the real position, so a push back looks like a push.
    _shownProgress += (progress - _shownProgress) * min(1, dt * 14);
    _place();
    if (progress >= 1 && !isDying) game.landed(this);
  }

  void _place() {
    final half = size.x / 2;
    final room = max(0.0, game.size.x - size.x - 16);
    final shake = sin(_wobble * 22) * _wobble * 7;
    position.setValues(8 + half + lane * room + shake, -size.y / 2 + (game.groundY) * min(1, _shownProgress));
    angle = game.reducedMotion ? 0 : sin(_age * 1.3 + lane * 9) * 0.035;
  }

  @override
  void render(Canvas canvas) {
    final isTarget = game.target == this;
    final middle = size.x / 2;

    canvas.drawPath(
      Path()
        ..moveTo(size.x * 0.1, size.y * 0.45)
        ..quadraticBezierTo(middle * 0.8, -size.y * 0.3, middle, -size.y * 0.9)
        ..quadraticBezierTo(middle * 1.2, -size.y * 0.3, size.x * 0.9, size.y * 0.45)
        ..close(),
      _tail,
    );

    final rim = isTarget ? Palette.accent : _accent;
    if (isTarget) {
      canvas.drawPath(
        _body,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10
          ..color = Palette.accent.withValues(alpha: 0.16 + 0.05 * sin(_age * 5)),
      );
    }
    canvas.drawPath(_body, _fill);
    for (final crack in _cracks) {
      canvas.drawPath(
        crack,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..color = Palette.text.withValues(alpha: 0.3),
      );
    }
    if (_hitGlow > 0) {
      canvas.drawPath(_body, Paint()..color = Palette.text.withValues(alpha: _hitGlow * 0.2));
    }
    if (game.isFrozen) canvas.drawPath(_body, Paint()..color = Palette.cyan.withValues(alpha: 0.25));
    canvas.drawPath(
      _body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isTarget ? 2.5 : 1.5
        ..color = rim,
    );

    var y = (size.y - _meaning.height - _letters.height - (_name?.height ?? 0)) / 2;
    if (_name case final name?) {
      name.paint(canvas, Offset(middle - name.width / 2, y));
      y += name.height;
    }
    _meaning.paint(canvas, Offset(middle - _meaning.width / 2, y));
    _letters.paint(canvas, Offset(middle - _letters.width / 2 + 1, y + _meaning.height));

    if (!active.helped && !isDying) {
      final at = Offset(size.x - 7, 7);
      canvas
        ..drawCircle(at, 12, Paint()..color = Palette.space)
        ..drawCircle(at, 11, Paint()..color = isTarget ? Palette.accent : Palette.muted);
      _helpMark.paint(canvas, at - Offset(_helpMark.width / 2, _helpMark.height / 2));
    }

    if (spawn.kind != SpawnKind.normal) {
      final count = spawn.layers.length;
      for (var i = 0; i < count; i++) {
        canvas.drawCircle(Offset(middle + (i - (count - 1) / 2) * 13, size.y + 9), 4, Paint()..color = _accent);
      }
    }
  }
}

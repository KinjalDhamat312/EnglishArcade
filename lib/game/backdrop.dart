import 'dart:math';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import '../theme.dart';
import 'shooter_game.dart';

class _Star {
  _Star(Random r)
    : x = r.nextDouble(),
      y = r.nextDouble(),
      depth = 0.2 + r.nextDouble() * 0.8,
      phase = r.nextDouble() * 6;

  final double x;
  double y;
  final double depth;
  final double phase;
}

/// Sky, drifting stars and the planet being defended.
class Backdrop extends Component with HasGameReference<ShooterGame> {
  final List<_Star> _stars = List.generate(36, (i) => _Star(Random(i)));
  double _time = 0;
  Size _builtFor = Size.zero;
  late Paint _sky;
  late Paint _glow;
  late Paint _planet;

  void _build(Size size) {
    _builtFor = size;
    // On the white background the same world is washed out, so dark text stays readable.
    Color tint(Color c, double wash) => Palette.isLight ? Color.lerp(c, Palette.space, wash)! : c;
    final [first, second, third] = game.look.theme.colors.map(Color.new).toList();
    final dark = tint(first, 1), mid = tint(second, 0.9), accent = tint(third, 0.65);
    _sky = Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, size.height), [dark, mid]);
    _glow = Paint()
      ..shader = ui.Gradient.radial(Offset(size.width * 0.75, size.height * 0.25), size.longestSide * 0.55, [
        accent.withValues(alpha: 0.12),
        accent.withValues(alpha: 0),
      ]);
    _planet = Paint()
      ..shader = ui.Gradient.linear(Offset(0, game.groundY), Offset(0, size.height), [
        accent,
        Color.lerp(accent, Colors.black, 0.6)!,
      ]);
  }

  @override
  void update(double dt) {
    _time += dt;
    if (game.reducedMotion) return;
    for (final s in _stars) {
      s.y = (s.y + dt * 0.02 * s.depth) % 1;
    }
  }

  @override
  void render(Canvas canvas) {
    final size = Size(game.size.x, game.size.y);
    if (size != _builtFor) _build(size);
    final area = Offset.zero & size;
    canvas
      ..drawRect(area.inflate(12), _sky)
      ..drawRect(area.inflate(12), _glow);
    final paint = Paint();
    for (final s in _stars) {
      final twinkle = game.reducedMotion ? 0.7 : 0.65 + 0.35 * sin(_time * 2 + s.phase);
      paint.color = Palette.text.withValues(alpha: twinkle * s.depth * 0.35);
      canvas.drawCircle(Offset(s.x * size.width, s.y * size.height), 0.5 + s.depth * 1.1, paint);
    }
    canvas.drawPath(
      Path()
        ..moveTo(-12, size.height + 12)
        ..lineTo(-12, game.groundY + 10)
        ..quadraticBezierTo(size.width / 2, game.groundY - 8, size.width + 12, game.groundY + 10)
        ..lineTo(size.width + 12, size.height + 12)
        ..close(),
      _planet,
    );
  }
}

import 'dart:math';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import '../theme.dart';
import 'shooter_game.dart';

class _Particle {
  _Particle(this.at, this.speed, this.color, this.radius, this.life) : left = life;

  Offset at;
  Offset speed;
  final Color color;
  final double radius;
  final double life;
  double left;
}

class _Ring {
  _Ring(this.at, this.color, this.reach);

  final Offset at;
  final Color color;
  final double reach;
  double t = 0;
}

class _Label {
  _Label(this.painter, this.at, this.life);

  final TextPainter painter;
  final Offset at;
  final double life;
  double age = 0;
}

/// Every short-lived visual, in one component to keep drawing cheap.
class Effects extends Component with HasGameReference<ShooterGame> {
  static const _maxParticles = 320;
  static const _fire = [Color(0xFFFDE047), Color(0xFFFB923C), Color(0xFFEF4444), Color(0xFFCBD5E1)];
  static List<Color> get _party => [Palette.amber, Palette.green, Palette.cyan, Palette.purple, Palette.red];

  final _random = Random();
  final List<_Particle> _particles = [];
  final List<_Ring> _rings = [];
  final List<_Label> _labels = [];
  Color _flashColor = Colors.white;
  double _flash = 0;

  void _burst(Offset at, int count, double speed, List<Color> colors, {double life = 0.7, double radius = 4}) {
    final amount = game.reducedMotion ? count ~/ 3 : count;
    for (var i = 0; i < amount && _particles.length < _maxParticles; i++) {
      final angle = _random.nextDouble() * 2 * pi;
      final pace = speed * (0.25 + _random.nextDouble() * 0.75);
      _particles.add(
        _Particle(
          at,
          Offset(cos(angle), sin(angle)) * pace,
          colors[_random.nextInt(colors.length)],
          radius * (0.4 + _random.nextDouble() * 0.8),
          life * (0.5 + _random.nextDouble() * 0.6),
        ),
      );
    }
  }

  void sparks(Offset at, int count) => _burst(at, count, 190, _fire, life: 0.35, radius: 2.5);

  void explosion(Offset at, double power) {
    _burst(at, (30 * power).round(), 300 * sqrt(power), _fire, life: 0.8, radius: 5);
    _rings.add(_Ring(at, const Color(0xFFFDBA74), 90 * power));
  }

  void impact(Offset at, Color color) {
    _burst(at, 22, 260, [color, Palette.text.withValues(alpha: 0.7)]);
    _rings.add(_Ring(at, color, 120));
  }

  void confetti(Offset at, int count) => _burst(at, count, 380, _party, life: 1.2);

  void flash(Color color) {
    _flashColor = color;
    _flash = game.reducedMotion ? 0.3 : 1;
  }

  void label(String text, Offset at, Color color, {double size = 20, double life = 0.9}) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: appText(size, weight: 900, color: color, spacing: 0.5),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final half = painter.width / 2;
    final x = at.dx.clamp(half + 6, max(half + 6, game.size.x - half - 6)).toDouble();
    _labels.add(_Label(painter, Offset(x, at.dy), life));
  }

  @override
  void update(double dt) {
    _flash = max(0, _flash - dt * 2.2);
    for (final p in _particles) {
      p
        ..left -= dt
        ..at += p.speed * dt
        ..speed = p.speed * (1 - 1.8 * dt) + Offset(0, 170 * dt);
    }
    _particles.removeWhere((p) => p.left <= 0);
    for (final r in _rings) {
      r.t += dt * 2.4;
    }
    _rings.removeWhere((r) => r.t >= 1);
    for (final l in _labels) {
      l.age += dt;
    }
    _labels.removeWhere((l) => l.age >= l.life);
  }

  @override
  void render(Canvas canvas) {
    final paint = Paint();
    for (final p in _particles) {
      final fade = (p.left / p.life).clamp(0.0, 1.0);
      paint.color = p.color.withValues(alpha: fade);
      canvas.drawCircle(p.at, p.radius * (0.4 + 0.6 * fade), paint);
    }
    for (final r in _rings) {
      canvas.drawCircle(
        r.at,
        r.reach * Curves.easeOut.transform(r.t),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5 * (1 - r.t)
          ..color = r.color.withValues(alpha: 0.7 * (1 - r.t)),
      );
    }
    for (final l in _labels) {
      final t = l.age / l.life;
      final size = l.painter.size;
      final pop = 0.7 + 0.3 * Curves.easeOutBack.transform(min(1, t * 5));
      canvas
        ..save()
        ..translate(l.at.dx, l.at.dy - 46 * t)
        ..scale(pop);
      final box = Rect.fromCenter(center: Offset.zero, width: size.width + 8, height: size.height + 8);
      final fading = t > 0.6;
      if (fading) canvas.saveLayer(box, Paint()..color = Colors.white.withValues(alpha: (1 - t) / 0.4));
      l.painter.paint(canvas, Offset(-size.width / 2, -size.height / 2));
      if (fading) canvas.restore();
      canvas.restore();
    }

    final area = Offset.zero & Size(game.size.x, game.size.y);
    if (game.danger > 0.02) {
      canvas.drawRect(
        area,
        Paint()
          ..shader = ui.Gradient.linear(area.bottomCenter, Offset(area.width / 2, area.height * 0.55), [
            Palette.red.withValues(alpha: 0.42 * game.danger),
            Palette.red.withValues(alpha: 0),
          ]),
      );
    }
    if (game.isFrozen) canvas.drawRect(area, Paint()..color = Palette.cyan.withValues(alpha: 0.07));
    if (_flash > 0) canvas.drawRect(area, Paint()..color = _flashColor.withValues(alpha: 0.4 * _flash));
  }
}

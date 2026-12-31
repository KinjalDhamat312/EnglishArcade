import 'dart:math';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import '../theme.dart';
import 'meteor.dart';
import 'shooter_game.dart';

class _Bullet {
  _Bullet(this.from, this.meteor, this.seconds, this.onHit);

  final Offset from;
  final Meteor meteor;
  final double seconds;
  final VoidCallback onHit;
  double t = 0;
}

/// The player's gun, its bullets and its shield dome.
class Cannon extends Component with HasGameReference<ShooterGame> {
  static const _barrel = 46.0;

  final List<_Bullet> _bullets = [];
  double _angle = 0;
  double _recoil = 0;
  double _shield = 0;

  Offset get _pivot => Offset(game.size.x / 2, game.groundY - 14);
  Offset get _muzzle => _pivot + Offset(sin(_angle), -cos(_angle)) * _barrel;

  double _angleTo(Offset point) {
    final d = point - _pivot;
    return atan2(d.dx, max(1, -d.dy)).clamp(-1.35, 1.35);
  }

  void fire(Meteor meteor, VoidCallback onHit) {
    _angle = _angleTo(meteor.spot);
    _recoil = 1;
    final distance = (meteor.spot - _muzzle).distance;
    _bullets.add(_Bullet(_muzzle, meteor, (distance / 2600).clamp(0.06, 0.18), onHit));
  }

  @override
  void update(double dt) {
    _recoil = max(0, _recoil - dt * 7);
    final shielded = game.session.combat.shield ? 1.0 : 0.0;
    _shield += (shielded - _shield) * min(1, dt * 8);
    if (game.target case final target?) {
      _angle += (_angleTo(target.spot) - _angle) * min(1, dt * 12);
    }
    for (final b in _bullets) {
      b.t += dt / b.seconds;
    }
    final arrived = _bullets.where((b) => b.t >= 1).toList();
    _bullets.removeWhere((b) => b.t >= 1);
    for (final b in arrived) {
      b.onHit();
    }
  }

  @override
  void render(Canvas canvas) {
    var trail = Color(game.look.trail.colors.first);
    // A pale trail would vanish on the white background.
    if (Palette.isLight && trail.computeLuminance() > 0.7) trail = Palette.text;
    for (final b in _bullets) {
      final head = Offset.lerp(b.from, b.meteor.spot, b.t)!;
      final back = Offset.lerp(b.from, b.meteor.spot, max(0, b.t - 0.45))!;
      canvas
        ..drawLine(
          back,
          head,
          Paint()
            ..strokeWidth = 6
            ..strokeCap = StrokeCap.round
            ..shader = ui.Gradient.linear(back, head + const Offset(0, 0.1), [trail.withValues(alpha: 0), trail]),
        )
        ..drawCircle(head, 9, Paint()..color = trail.withValues(alpha: 0.35))
        ..drawCircle(head, 4, Paint()..color = Palette.text);
    }

    final [light, dark] = game.look.cannon.colors.map(Color.new).toList();
    canvas
      ..save()
      ..translate(_pivot.dx, _pivot.dy)
      ..rotate(_angle)
      ..translate(0, _recoil * 10);
    final barrel = RRect.fromLTRBR(-8, -_barrel, 8, 0, const Radius.circular(6));
    canvas
      ..drawRRect(
        barrel,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(-8, 0),
            const Offset(8, 0),
            Palette.isLight ? [Palette.muted, Palette.text] : [Colors.white, Palette.muted],
          ),
      )
      ..drawRRect(
        RRect.fromLTRBR(-10, -_barrel - 3, 10, -_barrel + 8, const Radius.circular(4)),
        Paint()..color = light,
      );
    if (_recoil > 0.4) {
      canvas.drawCircle(const Offset(0, -_barrel - 8), 15 * _recoil, Paint()..color = trail.withValues(alpha: 0.7));
    }
    canvas.restore();

    final base = Rect.fromCenter(center: _pivot + const Offset(0, 14), width: 78, height: 62);
    canvas
      // A closed path, because a filled arc renders as thin wedges on Impeller.
      ..drawPath(
        Path()
          ..addArc(base, pi, pi)
          ..close(),
        Paint()..shader = ui.Gradient.linear(base.topCenter, base.center, [light, dark]),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: _pivot + const Offset(0, 17), width: 98, height: 10),
          const Radius.circular(5),
        ),
        Paint()..color = dark,
      )
      ..drawCircle(_pivot, 9, Paint()..color = dark)
      ..drawCircle(_pivot, 4, Paint()..color = light);

    if (_shield > 0.02) {
      final dome = Rect.fromCenter(
        center: Offset(game.size.x / 2, game.groundY),
        width: game.size.x * 0.98,
        height: 210 * _shield,
      );
      canvas
        ..drawPath(
          Path()
            ..addArc(dome, pi, pi)
            ..close(),
          Paint()..color = Palette.cyan.withValues(alpha: 0.07 * _shield),
        )
        ..drawArc(
          dome,
          pi,
          pi,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = Palette.cyan.withValues(alpha: 0.6 * _shield),
        );
    }
  }
}

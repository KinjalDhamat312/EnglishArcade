import 'package:flutter/material.dart';

import '../../domain/dictation/dictation_session.dart';
import '../../theme.dart';

class SpeedPicker extends StatelessWidget {
  const SpeedPicker({required this.value, required this.onChanged, super.key});

  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) =>
      Segments<double>(values: speechSpeeds, selected: value, label: speedLabel, onChanged: onChanged);
}

class Stars extends StatelessWidget {
  const Stars(this.count, {this.size = 18, super.key});

  final int count;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$count of 3 stars',
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++)
          Icon(
            i < count ? Icons.star_rounded : Icons.star_outline_rounded,
            size: size,
            color: i < count ? Palette.accent : Palette.line,
          ),
      ],
    ),
  );
}

/// Keeps content readable on wide screens.
class Centered extends StatelessWidget {
  const Centered({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: child),
    ),
  );
}

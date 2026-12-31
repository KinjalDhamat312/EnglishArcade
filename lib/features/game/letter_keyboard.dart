import 'package:flutter/material.dart';

import '../../theme.dart';

/// Built-in A-Z keys, so autocorrect and suggestions never get in the way.
class LetterKeyboard extends StatelessWidget {
  const LetterKeyboard({required this.onLetter, required this.onSwitch, this.highlight = '', super.key});

  final ValueChanged<String> onLetter;
  final VoidCallback onSwitch;

  /// A letter to point out during training.
  final String highlight;

  static const _rows = ['qwertyuiop', 'asdfghjkl', 'zxcvbnm'];

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Palette.panel,
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
      child: LayoutBuilder(
        builder: (context, box) {
          final width = (box.maxWidth / 10).clamp(24.0, 58.0);
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final row in _rows)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final letter in row.split(''))
                      _Key(
                        width: width,
                        label: letter.toUpperCase(),
                        glow: letter == highlight,
                        onDown: () => onLetter(letter),
                      ),
                    if (row == _rows.last)
                      _Key(width: width * 1.5, label: 'Switch target', icon: Icons.sync_alt_rounded, onDown: onSwitch),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Key extends StatefulWidget {
  const _Key({required this.width, required this.label, required this.onDown, this.icon, this.glow = false});

  final double width;
  final String label;
  final IconData? icon;
  final bool glow;
  final VoidCallback onDown;

  @override
  State<_Key> createState() => _KeyState();
}

class _KeyState extends State<_Key> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final color = _down
        ? Palette.accent
        : widget.glow
        ? Palette.amber
        : Palette.panelLight;
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      onTap: widget.onDown,
      // Pointer down instead of tap: fast typing with two thumbs must not drop keys.
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) {
          setState(() => _down = true);
          widget.onDown();
        },
        onPointerUp: (_) => setState(() => _down = false),
        onPointerCancel: (_) => setState(() => _down = false),
        child: SizedBox(
          width: widget.width,
          height: 50,
          child: Container(
            margin: const EdgeInsets.all(2.5),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: widget.glow ? Palette.amber : Palette.panelLight),
            ),
            child: widget.icon != null
                ? Icon(widget.icon, size: 20, color: Palette.text)
                : Text(
                    widget.label,
                    style: appText(18, weight: 800, color: widget.glow && !_down ? Palette.space : Palette.text),
                  ),
          ),
        ),
      ),
    );
  }
}

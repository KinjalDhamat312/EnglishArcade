import 'package:flutter/material.dart';

/// The one highlight colour, with a shade for each background.
enum AccentColor {
  plain('Plain', Color(0xFFEDEDEB), Color(0xFF131314)),
  lime('Lime', Color(0xFFC9F26B), Color(0xFF4D7C0F)),
  violet('Violet', Color(0xFFB7A4FF), Color(0xFF5B3FD6));

  const AccentColor(this.label, this.onBlack, this.onWhite);

  final String label;
  final Color onBlack;
  final Color onWhite;

  static AccentColor named(String name) => values.firstWhere((a) => a.name == name, orElse: () => plain);
}

/// The colours of the chosen appearance, changed with [use].
abstract final class Palette {
  static bool _light = false;
  static AccentColor _accent = AccentColor.plain;

  static void use({required bool light, required AccentColor accent}) {
    _light = light;
    _accent = accent;
  }

  static bool get isLight => _light;

  static Color _pick(int black, int white) => Color(_light ? white : black);

  static Color get space => _pick(0xFF0A0A0B, 0xFFF3F3F1);
  static Color get panel => _pick(0xFF17171A, 0xFFFFFFFF);
  static Color get panelLight => _pick(0xFF26262A, 0xFFE9E9E6);
  static Color get line => _pick(0xFF2B2B30, 0xFFDADAD6);
  static Color get text => _pick(0xFFEDEDEB, 0xFF131314);
  static Color get muted => _pick(0xFF98989D, 0xFF66666B);

  static Color get accent => _light ? _accent.onWhite : _accent.onBlack;

  /// Text and icons drawn on the accent.
  static Color get onAccent => _pick(0xFF0A0A0B, 0xFFFFFFFF);

  // These carry meaning, so they do not follow the accent.
  static Color get amber => _pick(0xFFE3BC62, 0xFF8A6410);
  static Color get green => _pick(0xFF86BF91, 0xFF2F7D46);
  static Color get red => _pick(0xFFEC8175, 0xFFC23B2E);
  static Color get cyan => _pick(0xFF93C3C9, 0xFF1F7480);
  static Color get purple => _pick(0xFFB3A4CC, 0xFF6B5A8E);
}

/// Text style using the bundled variable fonts, with Hindi and Gujarati as fallbacks.
/// [weight] 800 and up is drawn semibold, 700 medium, and anything lighter regular.
TextStyle appText(double size, {double weight = 600, Color? color, double spacing = 0, double? height}) => TextStyle(
  fontFamily: 'Inter',
  fontFamilyFallback: const ['NotoSansDevanagari', 'NotoSansGujarati'],
  fontSize: size,
  fontVariations: [
    FontVariation(
      'wght',
      weight >= 800
          ? 600
          : weight >= 700
          ? 500
          : 400,
    ),
  ],
  color: color ?? Palette.text,
  letterSpacing: spacing == 0 && size >= 22 ? -0.4 : spacing,
  height: height,
);

ThemeData buildTheme() {
  final brightness = Palette.isLight ? Brightness.light : Brightness.dark;
  return ThemeData(
    brightness: brightness,
    scaffoldBackgroundColor: Palette.space,
    fontFamily: 'Inter',
    fontFamilyFallback: const ['NotoSansDevanagari', 'NotoSansGujarati'],
    colorScheme: ColorScheme(
      brightness: brightness,
      primary: Palette.accent,
      onPrimary: Palette.onAccent,
      secondary: Palette.muted,
      onSecondary: Palette.space,
      secondaryContainer: Palette.panelLight,
      onSecondaryContainer: Palette.text,
      surface: Palette.panel,
      onSurface: Palette.text,
      onSurfaceVariant: Palette.muted,
      outline: Palette.line,
      error: Palette.red,
      onError: Palette.space,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Palette.space,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    // Sheets take their colour from here, so it updates while one is open.
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: Palette.panel, surfaceTintColor: Colors.transparent),
  );
}

/// A small icon with a number, such as the daily streak.
class StatBadge extends StatelessWidget {
  const StatBadge(this.icon, this.value, this.label, {super.key});

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label: $value',
    excludeSemantics: true,
    child: Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: Palette.muted),
          const SizedBox(width: 3),
          Text(value, style: appText(16, weight: 900)),
        ],
      ),
    ),
  );
}

/// A flat button: filled with the accent, or outlined when [secondary].
class PushButton extends StatefulWidget {
  const PushButton({
    required this.label,
    required this.onTap,
    this.icon,
    this.secondary = false,
    this.expand = false,
    super.key,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool secondary;
  final bool expand;

  @override
  State<PushButton> createState() => _PushButtonState();
}

class _PushButtonState extends State<PushButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final secondary = widget.secondary;
    final fill = !enabled
        ? Palette.panel
        : secondary
        ? Colors.transparent
        : Palette.accent;
    final ink = !enabled
        ? Palette.muted
        : secondary
        ? Palette.text
        : Palette.onAccent;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      excludeSemantics: true,
      onTap: widget.onTap,
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapUp: enabled ? (_) => setState(() => _down = false) : null,
        onTapCancel: enabled ? () => setState(() => _down = false) : null,
        onTap: widget.onTap,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 70),
          opacity: _down ? 0.7 : 1,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: secondary || !enabled ? Palette.line : fill),
            ),
            child: Row(
              mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.icon != null) ...[Icon(widget.icon, size: 18, color: ink), const SizedBox(width: 8)],
                Flexible(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: appText(15, weight: 800, color: ink),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A raised panel that groups related things.
class Surface extends StatelessWidget {
  const Surface({required this.child, this.padding = const EdgeInsets.all(18), super.key});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Material(
    color: Palette.panel,
    borderRadius: BorderRadius.circular(20),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: padding, child: child),
  );
}

/// Several choices in one track, with the chosen one raised.
class Segments<T> extends StatelessWidget {
  const Segments({
    required this.values,
    required this.selected,
    required this.label,
    required this.onChanged,
    this.enabled,
    super.key,
  });

  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onChanged;

  /// Choices for which this is false are shown locked.
  final bool Function(T)? enabled;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(color: Palette.space, borderRadius: BorderRadius.circular(12)),
    child: Row(children: [for (final value in values) Expanded(child: _segment(value))]),
  );

  Widget _segment(T value) {
    final open = enabled?.call(value) ?? true;
    final chosen = value == selected;
    final ink = chosen ? Palette.onAccent : Palette.muted;
    return Semantics(
      button: true,
      enabled: open,
      selected: chosen,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: open ? () => onChanged(value) : null,
        child: Container(
          height: 40,
          decoration: BoxDecoration(color: chosen ? Palette.accent : null, borderRadius: BorderRadius.circular(9)),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (!open) ...[Icon(Icons.lock_rounded, size: 13, color: ink), const SizedBox(width: 5)],
              Flexible(
                child: Text(label(value), maxLines: 1, style: appText(13, weight: 700, color: ink)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

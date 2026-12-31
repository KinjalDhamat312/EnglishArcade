import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../data/word_repository.dart';
import '../../domain/progress.dart';
import '../../theme.dart';
import '../dictation/echo_widgets.dart';
import '../dictation/voice_picker.dart';

/// [appearance] is off during a game, which draws its colours once.
Future<void> showSettings(BuildContext context, {bool appearance = true}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  constraints: BoxConstraints(maxWidth: 520, maxHeight: MediaQuery.sizeOf(context).height * 0.85),
  builder: (_) => _SettingsSheet(appearance),
);

class _SettingsSheet extends StatelessWidget {
  const _SettingsSheet(this.appearance);

  final bool appearance;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final settings = app.progress.settings;

    Widget toggle(IconData icon, String title, bool value, void Function(Settings, bool) set, {String? detail}) {
      return SwitchListTile(
        secondary: Icon(icon, color: Palette.muted),
        title: Text(title, style: appText(16, weight: 700)),
        subtitle: detail == null ? null : Text(detail, style: appText(13, color: Palette.muted)),
        value: value,
        onChanged: (v) => app.update((p) => set(p.settings, v)),
      );
    }

    Widget header(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(title, style: appText(12, weight: 800, color: Palette.muted)),
      ),
    );

    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Settings', style: appText(18, weight: 800)),
            const SizedBox(height: 8),
            if (appearance) ...[header('Appearance'), const _Appearance()],
            header('Speaker'),
            const VoiceTile(),
            header('Echo'),
            ListTile(
              leading: Icon(Icons.repeat_rounded, color: Palette.muted),
              title: Text('Readings', style: appText(16, weight: 700)),
              subtitle: Text('Focus mode always reads once.', style: appText(13, color: Palette.muted)),
              trailing: SegmentedButton<int>(
                showSelectedIcon: false,
                segments: [for (var n = 1; n <= 3; n++) ButtonSegment(value: n, label: Text('$n'))],
                selected: {settings.echoReadings},
                onSelectionChanged: (v) => app.update((p) => p.settings.echoReadings = v.single),
              ),
            ),
            ListTile(
              leading: Icon(Icons.speed_rounded, color: Palette.muted),
              title: Text('Speaker speed', style: appText(16, weight: 700)),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: SpeedPicker(
                  value: settings.speechSpeed,
                  onChanged: (v) => app.update((p) => p.settings.speechSpeed = v),
                ),
              ),
            ),
            header('Word Shooter'),
            toggle(Icons.volume_up_rounded, 'Sound effects', settings.sound, (s, v) => s.sound = v),
            toggle(Icons.music_note_rounded, 'Music', settings.music, (s, v) => s.music = v),
            toggle(Icons.record_voice_over_rounded, 'Say each word', settings.voice, (s, v) => s.voice = v),
            toggle(Icons.vibration_rounded, 'Vibration', settings.vibration, (s, v) => s.vibration = v),
            toggle(
              Icons.motion_photos_off_rounded,
              'Reduced motion',
              settings.reducedMotion,
              (s, v) => s.reducedMotion = v,
              detail: 'No screen shake or slow motion. Applies from the next game.',
            ),
            ListTile(
              leading: Icon(Icons.translate_rounded, color: Palette.muted),
              title: Text('Meaning language', style: appText(16, weight: 700)),
              subtitle: Text(
                'Your progress is kept. Applies from the next game.',
                style: appText(13, color: Palette.muted),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  for (final MapEntry(key: code, value: (native, english)) in supportedLanguages.entries)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: ChoiceChip(
                          label: SizedBox(
                            width: double.infinity,
                            child: Text(
                              '$native · $english',
                              textAlign: TextAlign.center,
                              style: appText(
                                14,
                                weight: 700,
                                color: settings.language == code ? Palette.onAccent : Palette.text,
                              ),
                            ),
                          ),
                          showCheckmark: false,
                          selected: settings.language == code,
                          selectedColor: Palette.accent,
                          onSelected: (_) => app.setLanguage(code),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            ListTile(
              leading: Icon(Icons.description_rounded, color: Palette.muted),
              title: Text('Licences', style: appText(16, weight: 700)),
              onTap: () => showLicensePage(context: context, applicationName: 'English Arcade'),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

class _Appearance extends StatelessWidget {
  const _Appearance();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final settings = app.progress.settings;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: Segments<bool>(
              values: const [false, true],
              selected: settings.lightTheme,
              label: (light) => light ? 'White' : 'Black',
              onChanged: (v) => app.update((p) => p.settings.lightTheme = v),
            ),
          ),
          const SizedBox(width: 12),
          for (final accent in AccentColor.values) _swatch(app, accent, AccentColor.named(settings.accent) == accent),
        ],
      ),
    );
  }

  Widget _swatch(AppState app, AccentColor accent, bool selected) => Semantics(
    button: true,
    selected: selected,
    label: '${accent.label} accent',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => app.update((p) => p.settings.accent = accent.name),
      child: Container(
        width: 40,
        height: 40,
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: selected ? Palette.text : Colors.transparent, width: 1.5),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(color: Palette.isLight ? accent.onWhite : accent.onBlack, shape: BoxShape.circle),
        ),
      ),
    ),
  );
}

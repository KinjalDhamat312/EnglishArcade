import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../domain/dictation/voice_option.dart';
import '../../theme.dart';

/// Reads a short sample with the current voice and speed.
Future<void> playSample(BuildContext context) async {
  final app = AppScope.read(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    await app.speaker.stop();
    await app.speaker.speak('This is how I will read to you.', app.progress.settings.speechSpeed);
  } catch (error) {
    debugPrint('Speech failed: $error');
    messenger.showSnackBar(const SnackBar(content: Text('The voice could not speak on this device.')));
  }
}

/// Shows the chosen voice and opens the list.
class VoiceTile extends StatefulWidget {
  const VoiceTile({super.key});

  @override
  State<VoiceTile> createState() => _VoiceTileState();
}

class _VoiceTileState extends State<VoiceTile> {
  late final Future<List<VoiceOption>> _voices = AppScope.read(context).speaker.voices();

  @override
  Widget build(BuildContext context) {
    final id = AppScope.of(context).progress.settings.voiceId;
    return FutureBuilder(
      future: _voices,
      builder: (context, snapshot) {
        final chosen = snapshot.data?.where((v) => v.id == id).firstOrNull;
        return ListTile(
          leading: Icon(Icons.record_voice_over_rounded, color: Palette.muted),
          title: Text('Voice', style: appText(16, weight: 700)),
          subtitle: Text(
            chosen == null ? 'Automatic' : '${chosen.label} · ${chosen.gender.label}',
            style: appText(13, color: Palette.muted),
          ),
          trailing: Icon(Icons.chevron_right_rounded, color: Palette.muted),
          onTap: () => showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            showDragHandle: true,
            constraints: BoxConstraints(maxWidth: 520, maxHeight: MediaQuery.sizeOf(context).height * 0.85),
            builder: (_) => const _VoiceSheet(),
          ),
        );
      },
    );
  }
}

class _VoiceSheet extends StatefulWidget {
  const _VoiceSheet();

  @override
  State<_VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends State<_VoiceSheet> {
  late final AppState _app;
  late final Future<List<VoiceOption>> _voices;

  @override
  void initState() {
    super.initState();
    _app = AppScope.read(context);
    _voices = _app.speaker.voices();
  }

  @override
  void dispose() {
    _app.speaker.stop();
    super.dispose();
  }

  void _choose(String? id) {
    _app.update((p) => p.settings.voiceId = id);
    playSample(context);
  }

  @override
  Widget build(BuildContext context) {
    final id = AppScope.of(context).progress.settings.voiceId;
    return SafeArea(
      child: FutureBuilder(
        future: _voices,
        builder: (context, snapshot) {
          if (!snapshot.hasData && !snapshot.hasError) {
            return const SizedBox(height: 160, child: Center(child: CircularProgressIndicator()));
          }
          final voices = snapshot.data ?? const <VoiceOption>[];
          return ListView(
            shrinkWrap: true,
            children: [
              Text('Choose a voice', textAlign: TextAlign.center, style: appText(18, weight: 800)),
              Text(
                voices.isEmpty ? 'No other English voices were found on this device.' : 'Tap a voice to hear it.',
                textAlign: TextAlign.center,
                style: appText(14, color: Palette.muted),
              ),
              _row('Automatic', null, voices.every((v) => v.id != id)),
              for (final gender in VoiceGender.values)
                if (voices.any((v) => v.gender == gender)) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
                    child: Text(gender.label, style: appText(14, weight: 900, color: Palette.muted)),
                  ),
                  for (final voice in voices.where((v) => v.gender == gender))
                    _row(voice.label, voice.id, voice.id == id),
                ],
              const SizedBox(height: 12),
            ],
          );
        },
      ),
    );
  }

  Widget _row(String label, String? id, bool selected) => ListTile(
    selected: selected,
    title: Text(label, style: appText(16, weight: 700)),
    trailing: Icon(
      selected ? Icons.check_circle_rounded : Icons.volume_up_rounded,
      color: selected ? Palette.accent : Palette.muted,
    ),
    onTap: () => _choose(id),
  );
}

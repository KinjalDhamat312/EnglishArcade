import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_state.dart';
import '../../domain/dictation/dictation_session.dart';
import '../../domain/dictation/passage.dart';
import '../../theme.dart';
import 'echo_result_screen.dart';
import 'echo_widgets.dart';
import 'voice_picker.dart';

/// Gets ready, plays one round, then hands over to the results.
class EchoPlayScreen extends StatefulWidget {
  const EchoPlayScreen({required this.passage, this.mode, super.key});

  final Passage passage;
  final EchoMode? mode;

  static Route<void> route(Passage passage, {EchoMode? mode}) => MaterialPageRoute(
    builder: (_) => EchoPlayScreen(passage: passage, mode: mode),
  );

  @override
  State<EchoPlayScreen> createState() => _EchoPlayScreenState();
}

class _EchoPlayScreenState extends State<EchoPlayScreen> {
  late final AppState _app;
  late final AppLifecycleListener _lifecycle;
  late EchoMode _mode;
  final _text = _FocusText();
  DictationSession? _session;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    // Read now: dispose can no longer look it up.
    _app = AppScope.read(context);
    // The hardest mode that is open, unless the caller chose one.
    _mode = widget.mode ?? EchoMode.values.lastWhere(_app.progress.isModeOpen);
    _lifecycle = AppLifecycleListener(onHide: () => _session?.interrupt());
    _text.addListener(() {
      _session?.typed = _text.text;
      if (_session?.isActive ?? false) setState(() {});
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    final session = _session;
    if (session != null) {
      session.dispose();
    } else {
      unawaited(_app.speaker.stop());
      _app.speaker.release();
    }
    _text.dispose();
    super.dispose();
  }

  void _start() {
    final settings = _app.progress.settings;
    final session = _session ??= DictationSession(
      passage: widget.passage,
      mode: _mode,
      speed: settings.speechSpeed,
      chosenReadings: settings.echoReadings,
      speaker: _app.speaker,
    )..addListener(_onChange);
    _text.clear();
    unawaited(session.start());
  }

  void _onChange() {
    if (!mounted) return;
    final result = _session!.result;
    if (result != null && !_finished) {
      _finished = true;
      final rewards = _app.finishDictation(result);
      Navigator.of(context).pushReplacement(EchoResultScreen.route(result, rewards));
      return;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: _session?.isActive ?? false
          ? Text(widget.passage.title, style: appText(15, weight: 700, color: Palette.muted))
          : null,
    ),
    body: Centered(
      child: switch (_session?.phase) {
        null || EchoPhase.ready => _ready(context),
        EchoPhase.countdown => _countdown(_session!),
        EchoPhase.listening || EchoPhase.writing || EchoPhase.done => _writing(_session!),
        EchoPhase.interrupted => _stopped(
          Icons.visibility_off_rounded,
          'You stepped away',
          'Start again, so the round stays a fair test of your attention.',
          'Start again',
        ),
        EchoPhase.failed => _stopped(
          Icons.volume_off_rounded,
          'The voice could not speak',
          'Turn your volume up, check that an English voice is installed, then try again.',
          'Try again',
        ),
      },
    ),
  );

  Widget _ready(BuildContext context) {
    final app = AppScope.of(context);
    final settings = app.progress.settings;
    final readings = _mode.readings(settings.echoReadings);
    final passage = widget.passage;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${passage.topic.label} · Level ${passage.level}', style: appText(14, color: Palette.muted)),
                    const SizedBox(height: 6),
                    Text(passage.title, style: appText(34, weight: 800, spacing: -1, height: 1.15)),
                    const SizedBox(height: 12),
                    Text(
                      'Write while you listen. When the voice stops, you get time to finish.',
                      style: appText(16, color: Palette.muted, height: 1.45),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  for (final (i, (value, label)) in [
                    ('${passage.sentences.length}', 'sentences'),
                    ('${passage.wordCount}', 'words'),
                    ('$readings', readings == 1 ? 'reading' : 'readings'),
                  ].indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: Surface(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(value, style: appText(22, weight: 800)),
                            Text(label, style: appText(12, color: Palette.muted)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Surface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Mode', style: appText(13, weight: 700, color: Palette.muted)),
                    const SizedBox(height: 12),
                    Segments<EchoMode>(
                      values: EchoMode.values,
                      selected: _mode,
                      label: (mode) => mode.label,
                      enabled: app.progress.isModeOpen,
                      onChanged: (mode) => setState(() => _mode = mode),
                    ),
                    const SizedBox(height: 12),
                    Text(_mode.hint, style: appText(14)),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Surface(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    const VoiceTile(),
                    Divider(height: 1, indent: 18, color: Palette.line),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(child: Text('Speaker speed', style: appText(16, weight: 700))),
                              TextButton(
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                ),
                                onPressed: () => playSample(context),
                                child: Text('Hear a sample', style: appText(13, weight: 700, color: Palette.accent)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          SpeedPicker(
                            value: settings.speechSpeed,
                            onChanged: (v) => app.update((p) => p.settings.speechSpeed = v),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: PushButton(label: 'Start', icon: Icons.play_arrow_rounded, expand: true, onTap: _start),
        ),
      ],
    );
  }

  Widget _countdown(DictationSession session) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('${session.countdown}', style: appText(96, weight: 600)),
        Text('Breathe and focus', style: appText(20, weight: 800)),
      ],
    ),
  );

  /// A page, not a form field: large text, with the controls in one bar at the bottom.
  Widget _writing(DictationSession session) {
    final listening = session.phase == EchoPhase.listening;
    final left = session.secondsLeft;
    final sentences = session.passage.sentences.length;
    final words = _text.text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    final total = session.mode.writingSeconds(session.passage.wordCount);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
          child: listening
              ? Row(
                  children: [
                    for (var i = 0; i < sentences; i++)
                      Expanded(
                        child: Container(
                          height: 3,
                          margin: EdgeInsets.only(left: i == 0 ? 0 : 5),
                          decoration: BoxDecoration(
                            color: i <= session.sentence ? Palette.accent : Palette.line,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                  ],
                )
              : ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: left / total,
                    minHeight: 3,
                    color: Palette.accent,
                    backgroundColor: Palette.line,
                  ),
                ),
        ),
        Expanded(
          child: TextField(
            controller: _text,
            autofocus: true,
            expands: true,
            maxLines: null,
            textAlignVertical: TextAlignVertical.top,
            // No help from the keyboard: the point is to spell it yourself.
            autocorrect: false,
            enableSuggestions: false,
            spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
            smartDashesType: SmartDashesType.disabled,
            smartQuotesType: SmartQuotesType.disabled,
            contextMenuBuilder: null,
            inputFormatters: const [_NoPaste()],
            cursorColor: Palette.accent,
            cursorWidth: 2.5,
            style: appText(24, weight: 700, height: 1.55, spacing: -0.3),
            decoration: InputDecoration(
              hintText: 'Write what you hear',
              hintStyle: appText(24, weight: 700, height: 1.55, spacing: -0.3, color: Palette.line),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Surface(
            padding: const EdgeInsets.fromLTRB(18, 10, 10, 10),
            child: Row(
              children: [
                if (listening) ...[const _Wave(), const SizedBox(width: 14)],
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          listening
                              ? 'Reading ${session.reading + 1} of ${session.readings}'
                              : '${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')} left',
                          style: appText(16, weight: 800),
                        ),
                        Text('$words ${words == 1 ? 'word' : 'words'}', style: appText(13, color: Palette.muted)),
                      ],
                    ),
                  ),
                ),
                if (session.canFinish)
                  PushButton(label: 'Done', icon: Icons.check_rounded, onTap: session.finish)
                else
                  const SizedBox(height: 50),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _stopped(IconData icon, String title, String detail, String action) => Padding(
    padding: const EdgeInsets.all(28),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 40, color: Palette.muted),
        const SizedBox(height: 14),
        Text(title, textAlign: TextAlign.center, style: appText(24, weight: 900)),
        const SizedBox(height: 8),
        Text(
          detail,
          textAlign: TextAlign.center,
          style: appText(16, color: Palette.muted),
        ),
        const SizedBox(height: 22),
        PushButton(label: action, icon: Icons.replay_rounded, onTap: _start),
      ],
    ),
  );
}

/// Rejects large insertions, such as a paste.
class _NoPaste extends TextInputFormatter {
  const _NoPaste();

  static const _largestInsert = 24;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.text.length - oldValue.text.length > _largestInsert ? oldValue : newValue;
}

/// Keeps the sentence being written bright and lets finished ones step back.
class _FocusText extends TextEditingController {
  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final done = text.trimRight().replaceFirst(RegExp(r'[.?!]+$'), '').lastIndexOf(RegExp('[.?!]')) + 1;
    return TextSpan(
      style: style,
      children: [
        TextSpan(
          text: text.substring(0, done),
          style: TextStyle(color: Palette.muted),
        ),
        TextSpan(text: text.substring(done)),
      ],
    );
  }
}

/// Shows that the voice is speaking.
class _Wave extends StatelessWidget {
  const _Wave();

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final h in const [8.0, 18.0, 28.0, 14.0, 24.0, 10.0])
        Container(
          width: 3,
          height: h,
          margin: const EdgeInsets.only(right: 3),
          decoration: BoxDecoration(color: Palette.accent, borderRadius: BorderRadius.circular(2)),
        ),
    ],
  );
}

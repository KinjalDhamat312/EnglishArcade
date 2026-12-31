import 'dart:math';

import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../domain/dictation/dictation_session.dart';
import '../../domain/dictation/passage.dart';
import '../../domain/progress.dart';
import '../../theme.dart';
import 'echo_play_screen.dart';
import 'echo_widgets.dart';

/// The list of paragraphs, filtered by topic.
class EchoScreen extends StatefulWidget {
  const EchoScreen({super.key});

  @override
  State<EchoScreen> createState() => _EchoScreenState();
}

class _EchoScreenState extends State<EchoScreen> {
  Topic? _topic;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final passages = app.passages.where((p) => _topic == null || p.topic == _topic).toList();
    final next = app.passages.firstWhere(
      (p) => !app.progress.echoCompleted.contains(p.id),
      orElse: () => app.passages.first,
    );
    final levels = {for (final p in passages) p.level}.toList()..sort();
    return Scaffold(
      body: Centered(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            const Align(alignment: Alignment.centerLeft, child: BackButton()),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 18),
              child: Text('Echo', style: appText(34, weight: 800, spacing: -1)),
            ),
            Material(
              color: Palette.accent,
              borderRadius: BorderRadius.circular(22),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => Navigator.of(context).push(EchoPlayScreen.route(next)),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Up next', style: appText(13, weight: 700, color: Palette.onAccent.withValues(alpha: 0.6))),
                      const SizedBox(height: 26),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(next.title, style: appText(24, weight: 800, color: Palette.onAccent)),
                                const SizedBox(height: 3),
                                Text(
                                  '${next.topic.label} · ${next.wordCount} words',
                                  style: appText(14, color: Palette.onAccent.withValues(alpha: 0.7)),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(color: Palette.onAccent, shape: BoxShape.circle),
                            child: Icon(Icons.play_arrow_rounded, color: Palette.accent, size: 26),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Surface(child: _goal(app.progress)),
            const SizedBox(height: 26),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final topic in <Topic?>[null, ...Topic.values])
                    Semantics(
                      button: true,
                      selected: _topic == topic,
                      child: GestureDetector(
                        onTap: () => setState(() => _topic = topic),
                        child: Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                          decoration: BoxDecoration(
                            color: _topic == topic ? Palette.panelLight : null,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            topic?.label ?? 'All',
                            style: appText(14, weight: 700, color: _topic == topic ? Palette.text : Palette.muted),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            for (final level in levels) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
                child: Text('Level $level', style: appText(13, weight: 700, color: Palette.muted)),
              ),
              Surface(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final (i, p) in passages.where((p) => p.level == level).indexed) ...[
                      if (i > 0) Divider(height: 1, indent: 18, color: Palette.line),
                      _tile(app.progress, p),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// How close the next mode is to opening.
  Widget _goal(Progress progress) {
    final locked = EchoMode.values.where((m) => !progress.isModeOpen(m)).firstOrNull;
    if (locked == null) return Text('All modes are open', style: appText(15, weight: 700));
    final done = min(EchoMode.unlockPassages, progress.echoMastered(locked.previous!));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('Unlock ${locked.label} mode', style: appText(15, weight: 700))),
            Text('$done of ${EchoMode.unlockPassages}', style: appText(13, color: Palette.muted)),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (var i = 0; i < EchoMode.unlockPassages; i++)
              Expanded(
                child: Container(
                  height: 4,
                  margin: EdgeInsets.only(left: i == 0 ? 0 : 5),
                  decoration: BoxDecoration(
                    color: i < done ? Palette.accent : Palette.line,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Get ${EchoMode.unlockStars} stars in ${locked.previous!.label}',
          style: appText(13, color: Palette.muted),
        ),
      ],
    );
  }

  Widget _tile(Progress progress, Passage passage) {
    final stars = EchoMode.values.fold(0, (best, mode) => max(best, progress.echoBest(passage.id, mode)?.stars ?? 0));
    return InkWell(
      onTap: () => Navigator.of(context).push(EchoPlayScreen.route(passage)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(passage.title, style: appText(16, weight: 700)),
                  const SizedBox(height: 2),
                  Text('${passage.topic.label} · ${passage.wordCount} words', style: appText(13, color: Palette.muted)),
                ],
              ),
            ),
            if (progress.echoCompleted.contains(passage.id)) Stars(stars, size: 15),
          ],
        ),
      ),
    );
  }
}

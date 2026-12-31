import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../domain/progress.dart';
import '../../domain/run_plan.dart';
import '../../domain/word.dart';
import '../../theme.dart';
import '../game/game_screen.dart';
import '../hangar/hangar_screen.dart';
import '../settings/settings_sheet.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  static const _rowHeight = 68.0;

  Tier _tier = Tier.easy;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    final app = AppScope.read(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!app.progress.tutorialDone) {
        _play(app.catalog.tutorial());
      } else {
        _showCurrent();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _play(RunPlan plan) async {
    await Navigator.of(context).push(GameScreen.route(plan));
    if (mounted) _showCurrent();
  }

  /// Scrolls to the first level that is open but not cleared.
  void _showCurrent() {
    if (!_scroll.hasClients) return;
    final app = AppScope.read(context);
    final count = app.catalog.levelCount(_tier);
    var level = 1;
    while (level <= count && app.progress.starsFor(_tier, level) > 0) {
      level++;
    }
    final offset = (level - 1) * _rowHeight - _scroll.position.viewportDimension / 2 + _rowHeight / 2;
    _scroll.jumpTo(offset.clamp(0.0, _scroll.position.maxScrollExtent));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final progress = app.progress;
    final catalog = app.catalog;
    final levels = catalog.levelCount(_tier);
    final endlessOpen = catalog.canPlayEndless(progress);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 6, 4),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Games',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.arrow_back_rounded),
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text('Word Shooter', style: appText(22, weight: 800)),
                        ),
                      ),
                      StatBadge(Icons.local_fire_department_rounded, '${app.dailyStreak}', 'Daily streak'),
                      StatBadge(Icons.star_rounded, '${progress.totalStars}', 'Stars'),
                      IconButton(
                        tooltip: 'Hangar',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.rocket_rounded),
                        onPressed: () =>
                            Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const HangarScreen())),
                      ),
                      IconButton(
                        tooltip: 'Settings',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.tune_rounded),
                        onPressed: () => showSettings(context),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Row(
                    children: [
                      for (final tier in Tier.values)
                        Expanded(
                          child: _TierTab(
                            tier: tier,
                            selected: tier == _tier,
                            onTap: () {
                              setState(() => _tier = tier);
                              WidgetsBinding.instance.addPostFrameCallback((_) => _showCurrent());
                            },
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ListView.builder(
                        controller: _scroll,
                        itemExtent: _rowHeight,
                        itemCount: levels + 1,
                        itemBuilder: (context, i) => i < levels ? _levelRow(app, i + 1) : _remixRow(app),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: PushButton(
                          label: app.missionDone ? 'Mission done' : 'Daily mission',
                          icon: app.missionDone ? Icons.check_circle_rounded : Icons.bolt_rounded,
                          secondary: app.missionDone,
                          expand: true,
                          onTap: () => _play(catalog.daily(progress, app.today)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: PushButton(
                          label: endlessOpen
                              ? progress.endlessBest > 0
                                    ? 'Endless · ${progress.endlessBest}'
                                    : 'Endless'
                              : 'Endless ${progress.masteredCount}/${LevelCatalog.endlessMinimum}',
                          icon: endlessOpen ? Icons.all_inclusive_rounded : Icons.lock_rounded,
                          secondary: true,
                          expand: true,
                          onTap: endlessOpen
                              ? () => _play(catalog.endless(progress))
                              : () => _say('Master ${LevelCatalog.endlessMinimum} words to open endless mode'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: Palette.panelLight,
        content: Text(text, style: appText(15, weight: 700)),
        duration: const Duration(seconds: 2),
      ),
    );

  Widget _levelRow(AppState app, int level) {
    final progress = app.progress;
    final open = progress.isUnlocked(_tier, level);
    final stars = progress.starsFor(_tier, level);
    final boss = app.catalog.isBossLevel(level);
    final checkpoint = progress.checkpoint;
    final words = app.catalog.levelWords(_tier, level);
    final mastered = words.where((w) => progress.words[w.id]?.mastered ?? false).length;
    final detail = !open
        ? ''
        : checkpoint?.levelKey == levelKey(_tier, level)
        ? 'Resume at wave ${checkpoint!.wave + 1}'
        : mastered > 0
        ? '$mastered/${words.length} mastered'
        : '${words.length} new words';
    return _LevelRow(
      label: boss ? 'Boss $level' : 'Level $level',
      detail: detail,
      open: open,
      cleared: stars > 0,
      stars: stars,
      icon: boss ? Icons.whatshot_rounded : null,
      number: '$level',
      onTap: open
          ? () => _play(app.catalog.level(_tier, level, progress, app.today))
          : () => _say('Clear level ${level - 1} to open this level'),
    );
  }

  Widget _remixRow(AppState app) {
    final levels = app.catalog.levelCount(_tier);
    final number = (app.progress.remixesCleared[_tier.name] ?? 0) + 1;
    final open = app.progress.starsFor(_tier, levels) > 0;
    return _LevelRow(
      label: 'Remix $number',
      detail: open ? 'Your weakest words' : '',
      open: open,
      cleared: false,
      stars: 0,
      icon: Icons.shuffle_rounded,
      number: '',
      onTap: open
          ? () => _play(app.catalog.remix(_tier, number, app.progress, app.today))
          : () => _say('Clear level $levels to open remix levels'),
    );
  }
}

class _TierTab extends StatelessWidget {
  const _TierTab({required this.tier, required this.selected, required this.onTap});

  final Tier tier;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? Palette.panelLight : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? Palette.muted : Palette.line),
        ),
        child: Column(
          children: [
            Text(tier.label, style: appText(15, weight: 800)),
            Text(tier.hint, style: appText(11.5, color: Palette.muted)),
          ],
        ),
      ),
    ),
  );
}

class _LevelRow extends StatelessWidget {
  const _LevelRow({
    required this.label,
    required this.detail,
    required this.open,
    required this.cleared,
    required this.stars,
    required this.icon,
    required this.number,
    required this.onTap,
  });

  final String label;
  final String detail;
  final bool open;
  final bool cleared;
  final int stars;
  final IconData? icon;
  final String number;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final current = open && !cleared;
    return Semantics(
      button: true,
      label: '$label. ${open ? detail : 'Locked'}${cleared ? '. $stars of 3 stars' : ''}',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: Palette.line)),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: current ? Palette.accent : Palette.panel,
                ),
                child: !open
                    ? Icon(Icons.lock_outline_rounded, color: Palette.muted, size: 17)
                    : icon != null
                    ? Icon(icon, color: current ? Palette.onAccent : Palette.text, size: 19)
                    : Text(number, style: appText(15, weight: 800, color: current ? Palette.onAccent : Palette.text)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: appText(15, weight: 700, color: open ? Palette.text : Palette.muted)),
                    if (detail.isNotEmpty) Text(detail, style: appText(13, color: Palette.muted)),
                  ],
                ),
              ),
              if (cleared)
                for (var i = 0; i < 3; i++)
                  Icon(
                    i < stars ? Icons.star_rounded : Icons.star_outline_rounded,
                    size: 15,
                    color: i < stars ? Palette.accent : Palette.line,
                  )
              else if (open)
                Icon(Icons.chevron_right_rounded, color: Palette.muted, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

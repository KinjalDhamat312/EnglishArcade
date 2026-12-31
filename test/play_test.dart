import 'package:flame/game.dart' show GameWidget;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_shooter/app_state.dart';
import 'package:word_shooter/data/progress_store.dart';
import 'package:word_shooter/data/word_repository.dart';
import 'package:word_shooter/domain/progress.dart';
import 'package:word_shooter/domain/run_plan.dart';
import 'package:word_shooter/domain/word.dart';
import 'package:word_shooter/features/results/results_screen.dart';
import 'package:word_shooter/game/shooter_game.dart';
import 'package:word_shooter/main.dart';

import 'helpers.dart';

ShooterGame gameOf(WidgetTester tester) =>
    tester.widget<GameWidget<ShooterGame>>(find.byType(GameWidget<ShooterGame>)).game!;

AppState app(WidgetTester tester) => tester.widget<WordShooterApp>(find.byType(WordShooterApp)).state;

Future<AppState> launch(WidgetTester tester, Progress progress) async {
  SharedPreferences.setMockInitialValues({});
  tester.view
    ..physicalSize = const Size(390 * 3, 844 * 3)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final app = AppState(
    catalog: realCatalog(),
    progress: progress,
    store: ProgressStore(await SharedPreferences.getInstance()),
    words: WordRepository(rootBundle),
    feedback: SilentFeedback(),
    clock: () => DateTime(2026, 12, 28),
  );
  await tester.pumpWidget(WordShooterApp(state: app));
  await tester.pump();
  await tester.tap(find.text('Word Shooter'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
  return app;
}

/// Types the right letters until the results screen appears. Returns game seconds.
Future<double> playToEnd(WidgetTester tester, {int framesPerLetter = 6, int maxFrames = 40000}) async {
  const frame = Duration(milliseconds: 50);
  for (var i = 0; i < maxFrames; i++) {
    await tester.pump(frame);
    if (find.byType(ResultsScreen).evaluate().isNotEmpty) {
      await tester.pump(const Duration(seconds: 2));
      return i * 0.05;
    }
    if (i % framesPerLetter != 0 || find.byType(GameWidget<ShooterGame>).evaluate().isEmpty) continue;
    final next = gameOf(tester).target?.active.nextLetter ?? '';
    if (next.isNotEmpty) await tester.sendKeyEvent(LogicalKeyboardKey(next.codeUnitAt(0)));
  }
  fail('The game never finished');
}

void main() {
  testWidgets('first launch opens training, then the map', (tester) async {
    final app = await launch(tester, Progress());
    await playToEnd(tester);
    expect(find.text('You are ready!'), findsOneWidget);
    expect(app.progress.tutorialDone, isTrue);
    await tester.tap(find.text('All levels'));
    await tester.pumpAndSettle();
    expect(find.text('Level 1'), findsOneWidget);
  });

  testWidgets('a full level can be played from the map to 3 stars', (tester) async {
    final app = await launch(tester, Progress()..tutorialDone = true);
    await tester.tap(find.text('Level 1'));
    final seconds = await playToEnd(tester);
    debugPrint('Easy level 1 took ${seconds.round()} game seconds');
    expect(app.progress.starsFor(Tier.easy, 1), 3);
    expect(app.progress.masteredCount, 18);
    expect(app.dailyStreak, 1);
    expect(app.progress.checkpoint, isNull);
    expect(find.text('Next level'), findsOneWidget);
  });

  testWidgets('boss level finishes, then opens the next level', (tester) async {
    final progress = Progress()..tutorialDone = true;
    for (var l = 1; l < 10; l++) {
      progress.stars['advanced:$l'] = 1;
    }
    final app = await launch(tester, progress);
    await tester.tap(find.text('Advanced'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Boss 10'));
    final seconds = await playToEnd(tester);
    debugPrint('Advanced boss level took ${seconds.round()} game seconds');
    expect(app.progress.starsFor(Tier.advanced, 10), greaterThan(0));
    expect(find.text('Next level'), findsOneWidget);
    expect(app.progress.isUnlocked(Tier.advanced, 11), isTrue);
  });

  testWidgets('tapping a planet on a scrolled map opens that planet', (tester) async {
    final progress = Progress()..tutorialDone = true;
    for (var l = 1; l < 10; l++) {
      progress.stars['easy:$l'] = 3;
    }
    await launch(tester, progress);
    await tester.tap(find.byIcon(Icons.whatshot_rounded));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(gameOf(tester).session.plan.level, 10);
  });

  testWidgets('daily mission lasts two minutes', (tester) async {
    final app = await launch(tester, Progress()..tutorialDone = true);
    await tester.tap(find.text('Daily mission'));
    final seconds = await playToEnd(tester);
    expect(seconds, inInclusiveRange(118, 126));
    expect(app.missionDone, isTrue);
  });

  testWidgets('doing nothing loses the wave, and retry restarts it', (tester) async {
    final app = await launch(tester, Progress()..tutorialDone = true);
    await tester.tap(find.text('Level 1'));
    for (var i = 0; i < 3000 && find.text('Retry wave').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.tap(find.text('Retry wave'));
    await tester.pump(const Duration(milliseconds: 50));
    final game = gameOf(tester);
    expect(game.session.combat.hp, 20);
    expect(game.session.waveIndex, 0);
    expect(app.progress.starsFor(Tier.easy, 1), 0);
  });

  testWidgets('on-screen keys type, and pause stops the game', (tester) async {
    await launch(tester, Progress()..tutorialDone = true);
    await tester.tap(find.text('Level 1'));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final game = gameOf(tester);
    final letter = game.target!.active.nextLetter;
    await tester.tap(find.text(letter.toUpperCase()).last);
    expect(game.session.goodLetters, 1);

    await tester.tap(find.byTooltip('Pause'));
    await tester.pump();
    final before = game.meteors.first.progress;
    await tester.pump(const Duration(seconds: 1));
    expect(game.meteors.first.progress, before);
    await tester.tap(find.text('Resume'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(game.meteors.first.progress, greaterThan(before));
  });

  testWidgets('help reveals one word, which then returns; a miss reveals nothing', (tester) async {
    await launch(tester, Progress()..tutorialDone = true);
    await tester.tap(find.text('Level 1'));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final game = gameOf(tester);
    while (game.target!.helpSpot.dy < 12) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final word = game.target!.active.word;
    final remaining = game.session.queue.remaining;
    final english = find.textContaining(word.en.toUpperCase(), findRichText: true);
    expect(english, findsNothing);

    // The icon on the meteor itself.
    final sky = tester.getTopLeft(find.byType(GameWidget<ShooterGame>));
    await tester.tapAt(sky + game.target!.helpSpot);
    await tester.pump();
    expect(english, findsOneWidget);
    for (final letter in word.en.split('')) {
      await tester.sendKeyEvent(LogicalKeyboardKey(letter.codeUnitAt(0)));
    }
    await tester.pump(const Duration(milliseconds: 50));
    expect(game.session.cleared, 0);
    expect(game.session.queue.remaining, remaining);

    // Let one land: no answer appears.
    final hp = game.session.combat.hp;
    while (game.session.combat.hp == hp) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump(const Duration(milliseconds: 50));
    for (final w in app(tester).catalog.levelWords(Tier.easy, 1)) {
      expect(find.text(w.en.toUpperCase(), findRichText: true), findsNothing);
    }

    // The button in the bottom panel.
    await tester.tap(find.byTooltip('Help'));
    await tester.pump();
    expect(game.target!.active.helped, isTrue);
  });

  testWidgets('a word failed 4 times ends the game with its answer, and the level restarts', (tester) async {
    await launch(tester, Progress()..tutorialDone = true);
    await tester.tap(find.text('Level 1'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    final game = gameOf(tester);
    Word? hard;
    for (var i = 0; i < 6000 && find.text('Game over').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      final active = game.target?.active;
      if (active == null || i % 4 != 0) continue;
      hard ??= active.word;
      if (active.word == hard) game.help();
      await tester.sendKeyEvent(LogicalKeyboardKey(active.nextLetter.codeUnitAt(0)));
    }
    expect(find.textContaining('means ${hard!.en.toUpperCase()}'), findsOneWidget);
    expect(find.text('Words to learn (1)'), findsOneWidget);
    await tester.tap(find.text('Restart level'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final fresh = gameOf(tester);
    expect(fresh, isNot(game));
    expect((fresh.session.waveIndex, fresh.session.failsOf(hard)), (0, 0));
  });

  testWidgets('switching to Gujarati changes the meanings and keeps progress', (tester) async {
    final progress = Progress()..tutorialDone = true;
    progress.stars['easy:1'] = 3;
    final app = await launch(tester, progress);
    expect(app.catalog.levelWords(Tier.easy, 1).first.meaning, 'बिल्ली');
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final gujarati = find.text('ગુજરાતી · Gujarati');
    await tester.ensureVisible(gujarati);
    await tester.pumpAndSettle();
    await tester.tap(gujarati);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();
    expect(app.progress.settings.language, 'gu');
    expect(app.catalog.levelWords(Tier.easy, 1).first.meaning, 'બિલાડી');
    expect(app.store.load().settings.language, 'gu');
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Level 2'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(seconds: 1));
    final tasks = gameOf(tester).session.wave.tasks;
    expect(tasks.map((t) => t.word.meaning), everyElement(matches(RegExp(r'[\u0A80-\u0AFF]'))));
  });

  testWidgets('hangar, settings and endless open on a small phone', (tester) async {
    final progress = Progress()..tutorialDone = true;
    for (final w in realCatalog().tierWords(Tier.easy).take(LevelCatalog.endlessMinimum)) {
      progress.recordCorrect(w, Stage.master, 1);
    }
    await launch(tester, progress);
    tester.view.physicalSize = const Size(320 * 3, 568 * 3);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Hangar'));
    await tester.pumpAndSettle();
    expect(find.text('Cannons'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Reduced motion'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Endless'));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(gameOf(tester).meteors, isNotEmpty);
  });
}

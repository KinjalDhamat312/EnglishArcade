import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_shooter/app_state.dart';
import 'package:word_shooter/data/dictation_voice.dart';
import 'package:word_shooter/data/passage_repository.dart';
import 'package:word_shooter/data/progress_store.dart';
import 'package:word_shooter/data/word_repository.dart';
import 'package:word_shooter/domain/dictation/dictation_session.dart';
import 'package:word_shooter/domain/dictation/passage.dart';
import 'package:word_shooter/domain/dictation/text_check.dart';
import 'package:word_shooter/domain/dictation/voice_option.dart';
import 'package:word_shooter/domain/progress.dart';
import 'package:word_shooter/features/dictation/echo_play_screen.dart';
import 'package:word_shooter/features/dictation/echo_result_screen.dart';
import 'package:word_shooter/main.dart';
import 'package:word_shooter/theme.dart';

import 'helpers.dart';

List<Passage> passages() => PassageRepository.parse(readPassages());

/// Speaks instantly enough for tests, and records what was said.
class FakeSpeaker extends Speaker {
  final List<(String, double)> spoken = [];
  bool broken = false;
  Timer? _timer;

  @override
  Future<void> speak(String text, double speed) {
    if (broken) return Future.error(StateError('no voice'));
    spoken.add((text, speed));
    final done = Completer<void>();
    _timer = Timer(const Duration(seconds: 1), done.complete);
    return done.future;
  }

  @override
  Future<void> stop() async => _timer?.cancel();

  @override
  Future<List<VoiceOption>> voices() async => englishVoices([
        {'name': 'Samantha', 'locale': 'en-US'},
        {'name': 'Daniel', 'locale': 'en-GB'},
      ]);
}

/// What was expected, what was written, and the label, for each mistake.
List<(String, String, MistakeKind)> mistakes(String said, String wrote) => [
      for (final p in TextCheck(said, wrote).pieces)
        if (p.kind != null) (p.expectedText, p.typedText, p.kind!),
    ];

Future<(AppState, FakeSpeaker)> launch(WidgetTester tester, {Progress? progress, Size size = const Size(390, 844)}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view
    ..physicalSize = size * 3
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final speaker = FakeSpeaker();
  final app = AppState(
    catalog: realCatalog(),
    progress: progress ?? Progress(),
    store: ProgressStore(await SharedPreferences.getInstance()),
    words: WordRepository(rootBundle),
    feedback: SilentFeedback(),
    clock: () => DateTime(2026, 12, 28),
    passages: passages(),
    speaker: speaker,
  );
  await tester.pumpWidget(WordShooterApp(state: app));
  await tester.pumpAndSettle();
  return (app, speaker);
}

Future<void> openParagraph(WidgetTester tester, String title) async {
  await tester.ensureVisible(find.text('Echo'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Echo'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(title).first);
  await tester.pumpAndSettle();
}

Future<void> seconds(WidgetTester tester, int count) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
}

/// The writing-time clock, such as "2:05 left".
final timeLeft = RegExp(r'\d:\d\d left');

/// Pumps until [finder] matches, returning how many seconds that took.
Future<int> pumpUntil(WidgetTester tester, Finder finder, {int limit = 600}) async {
  for (var i = 0; i < limit; i++) {
    if (finder.evaluate().isNotEmpty) return i;
    await tester.pump(const Duration(seconds: 1));
  }
  fail('Never found $finder');
}

void main() {
  group('passages', () {
    test('are 50 paragraphs spread across topics', () {
      final all = passages();
      expect(all.length, 50);
      expect(all.map((p) => p.id).toSet().length, 50);
      expect(all.map((p) => p.title).toSet().length, 50);
      expect(
        {for (final t in Topic.values) t: all.where((p) => p.topic == t).length},
        {Topic.corporate: 14, Topic.daily: 12, Topic.travel: 8, Topic.story: 8, Topic.ideas: 8},
      );
    });

    test('are short paragraphs with one clear answer', () {
      for (final p in passages()) {
        expect(p.level, inInclusiveRange(1, 3), reason: p.id);
        expect(p.sentences.length, inInclusiveRange(3, 5), reason: p.id);
        expect(p.wordCount, inInclusiveRange(23, 60), reason: '${p.id} has ${p.wordCount} words');
        // No digits, contractions, hyphens or unusual marks.
        expect(p.text, matches(RegExp(r'^[A-Za-z ,.?]+$')), reason: p.id);
        for (final s in p.sentences) {
          expect(s.split(' ').length, inInclusiveRange(4, 14), reason: '${p.id}: $s');
          expect(s, matches(RegExp(r'[.?]$')), reason: p.id);
        }
      }
    });
  });

  group('mistake labels', () {
    test('an exact copy is perfect, for every passage', () {
      for (final p in passages()) {
        final check = TextCheck(p.text, p.text);
        expect(check.accuracy, 1, reason: p.id);
        expect(check.pieces.where((x) => x.kind != null), isEmpty, reason: p.id);
      }
    });

    test('spelling', () {
      for (final (right, wrong) in [
        ('receive', 'recieve'),
        ('separate', 'seperate'),
        ('necessary', 'neccesary'),
        ('tomorrow', 'tommorow'),
        ('running', 'runing'),
        ('the', 'teh'),
        ('until', 'untill'),
        ('beautiful', 'beutiful'),
      ]) {
        expect(mistakes(right, wrong), [(right, wrong, MistakeKind.spelling)], reason: wrong);
      }
    });

    test('grammar', () {
      for (final (right, wrong) in [
        ('works', 'work'),
        ('worked', 'work'),
        ('planning', 'plan'),
        ('went', 'go'),
        ('children', 'child'),
        ('cities', 'city'),
        ('quickly', 'quick'),
        ('their', 'there'),
        ("it's", 'its'),
        ('a', 'the'),
        ('was', 'were'),
        ('on', 'in'),
      ]) {
        expect(mistakes(right, wrong), [(right, wrong, MistakeKind.grammar)], reason: wrong);
      }
    });

    test('a different word is a wrong word', () {
      expect(mistakes('the cat sat', 'the car sat'), [('cat', 'car', MistakeKind.wrongWord)]);
      expect(mistakes('a heavy bag', 'a green bag'), [('heavy', 'green', MistakeKind.wrongWord)]);
    });

    test('missed and extra words', () {
      expect(mistakes('we walk in the big park', 'we walk in the park'), [('big', '', MistakeKind.missed)]);
      expect(mistakes('we walk home', 'we walk slowly home'), [('', 'slowly', MistakeKind.extra)]);
      // One dropped article is grammar.
      expect(mistakes('open the door now', 'open door now'), [('the', '', MistakeKind.grammar)]);
      // A skipped stretch is simply missed, articles included.
      final skipped = TextCheck('one two three. The dog is in the garden.', 'one two three.');
      expect(skipped.count(MistakeKind.missed), 6);
      expect(skipped.count(MistakeKind.grammar), 0);
      expect(skipped.accuracy, closeTo(3 / 9, 0.001));
    });

    test('a split or joined word is one spelling mistake', () {
      expect(mistakes('I like it a lot', 'I like it alot'), [('a lot', 'alot', MistakeKind.spelling)]);
      expect(mistakes('we sometimes go', 'we some times go'), [('sometimes', 'some times', MistakeKind.spelling)]);
    });

    test('punctuation and capitals are shown but still count as correct', () {
      final check = TextCheck('Yes, I do not know.', 'yes i do not know');
      expect(check.count(MistakeKind.punctuation), 3);
      expect(check.accuracy, 1);
      expect(TextCheck("don't stop", 'dont stop').count(MistakeKind.punctuation), 1);
    });

    test('digits and curly apostrophes are accepted', () {
      expect(TextCheck('at ten', 'at 10').accuracy, 1);
      expect(TextCheck("it's here", 'it’s here').pieces.every((p) => p.kind == null), isTrue);
    });

    test('words are grouped under the sentence they belong to', () {
      const sentences = ['We meet at ten.', 'Then we talk.', 'Bye now.'];
      final groups = TextCheck(sentences.join(' '), 'we meet at ten today then we').bySentence(sentences);
      List<String> join(String Function(Piece) of) => [for (final g in groups) g.map(of).join(' ').trim()];
      expect(join((p) => p.expectedText), ['We meet at ten', 'Then we talk', 'Bye now']);
      expect(join((p) => p.typedText), ['we meet at ten today', 'then we', '']);
    });

    test('nothing written scores nothing', () {
      final check = TextCheck('Water is good.', '');
      expect(check.accuracy, 0);
      expect(check.count(MistakeKind.missed), 3);
      expect(check.count(MistakeKind.grammar), 0);
    });
  });

  group('rules', () {
    EchoResult result(String typed, {Passage? passage, int seconds = 60}) => EchoResult(
          passage: passage ?? passages().first,
          mode: EchoMode.follow,
          speed: 1,
          typed: typed,
          seconds: seconds,
        );

    test('stars follow accuracy at 70, 85 and 95 percent', () {
      final words = [for (var i = 0; i < 20; i++) 'word${String.fromCharCode(97 + i)}'];
      final passage = Passage(id: 'x', topic: Topic.daily, level: 1, title: 'x', sentences: [words.join(' ')]);
      int stars(int right) => result(words.take(right).join(' '), passage: passage).stars;
      expect([stars(13), stars(14), stars(16), stars(17), stars(18), stars(19), stars(20)], [0, 1, 1, 2, 2, 3, 3]);
    });

    test('a longer chain of correct words scores more', () {
      final text = passages().first.text;
      final whole = result(text);
      final count = passages().first.wordCount;
      expect(whole.longestChain, count);
      var expected = 0;
      for (var i = 1; i <= count; i++) {
        expected += 10 * (i ~/ 10 + 1).clamp(1, 4);
      }
      expect(whole.score, expected);
      expect(result(text.replaceFirst('meets', 'eats')).score, lessThan(expected));
    });

    test('writing time and readings depend on the mode', () {
      expect(EchoMode.follow.writingSeconds(30), 135);
      expect(EchoMode.focus.writingSeconds(30), 75);
      expect(EchoMode.follow.readings(3), 3);
      expect(EchoMode.focus.readings(3), 1);
    });

    test('Flow opens after 3 paragraphs with 2 stars in Follow', () async {
      SharedPreferences.setMockInitialValues({});
      final app = AppState(
        catalog: realCatalog(),
        progress: Progress(),
        store: ProgressStore(await SharedPreferences.getInstance()),
        words: WordRepository(rootBundle),
        feedback: SilentFeedback(),
        passages: passages(),
        speaker: FakeSpeaker(),
      );
      final opened = [
        for (final p in passages().take(3)) app.finishDictation(result(p.text, passage: p)).opened,
      ];
      expect(opened, [null, null, EchoMode.flow]);
      expect(app.progress.isModeOpen(EchoMode.focus), isFalse);
      expect(app.progress.echoCompleted.length, 3);
      expect(app.progress.echoBestAccuracy, 100);
      expect(app.dailyStreak, 1);
      expect(app.store.load().echoAttempts.length, 3);
    });

    test('an empty page records nothing and keeps the streak as it was', () async {
      SharedPreferences.setMockInitialValues({});
      final app = AppState(
        catalog: realCatalog(),
        progress: Progress(),
        store: ProgressStore(await SharedPreferences.getInstance()),
        words: WordRepository(rootBundle),
        feedback: SilentFeedback(),
        speaker: FakeSpeaker(),
      );
      app.finishDictation(result(''));
      expect(app.progress.echoBests, isEmpty);
      expect(app.progress.echoAttempts, isEmpty);
      expect(app.dailyStreak, 0);
    });

    test('a misspelled Word Shooter word comes back for review', () async {
      SharedPreferences.setMockInitialValues({});
      final app = AppState(
        catalog: realCatalog(),
        progress: Progress(),
        store: ProgressStore(await SharedPreferences.getInstance()),
        words: WordRepository(rootBundle),
        feedback: SilentFeedback(),
        speaker: FakeSpeaker(),
      );
      final word = app.catalog.allWords.firstWhere((w) => w.en.length >= 6);
      final passage = Passage(id: 'x', topic: Topic.daily, level: 1, title: 'x', sentences: ['my ${word.en} here']);
      app.finishDictation(result('my ${word.en}x here', passage: passage));
      expect(app.progress.toReview, contains(word.id));
      expect(app.progress.words[word.id]!.grudge, 0);
    });

    test('progress saved before Echo still loads, and new fields round trip', () {
      final old = Progress().toJson()
        ..remove('echoBests')
        ..remove('echoAttempts');
      (old['settings'] as Map)
        ..remove('echoReadings')
        ..remove('speechSpeed');
      old['stars'] = {'easy:1': 3};
      final loaded = Progress.fromJson(jsonDecode(jsonEncode(old)) as Map<String, dynamic>);
      expect(loaded.totalStars, 3);
      expect((loaded.settings.echoReadings, loaded.settings.speechSpeed), (2, 1.0));
      loaded.settings
        ..echoReadings = 3
        ..speechSpeed = 0.75;
      final again = Progress.fromJson(jsonDecode(jsonEncode(loaded.toJson())) as Map<String, dynamic>);
      expect((again.settings.echoReadings, again.settings.speechSpeed), (3, 0.75));
    });

    test('voices are grouped by gender, clearest first, without novelty or online ones', () {
      Map<String, String> voice(String name, [String locale = 'en-US', Map<String, String> more = const {}]) =>
          {'name': name, 'locale': locale, ...more};
      final found = englishVoices([
        voice('Albert'),
        voice('Daniel', 'fr-FR'),
        voice('Rishi', 'en-IN'),
        voice('Google UK English Male', 'en-GB'),
        voice('Google UK English Female', 'en-GB'),
        voice('Samantha'),
        voice('Nora', 'en-US', {'gender': 'female', 'identifier': 'com.nora'}),
        voice('en-us-x-tpd-local'),
        voice('en-us-x-tpf-network', 'en-US', {'network_required': '1'}),
        voice('en-us-x-zzz-local'),
      ]);
      expect(found.first.name, 'Samantha');
      expect({for (final v in found) v.platform['name']: v.gender}, {
        'Samantha': VoiceGender.female,
        'Rishi': VoiceGender.male,
        'Google UK English Female': VoiceGender.female,
        'Google UK English Male': VoiceGender.male,
        'Nora': VoiceGender.female,
        'en-us-x-tpd-local': VoiceGender.male,
        'en-us-x-zzz-local': VoiceGender.unknown,
      });
      expect(found.firstWhere((v) => v.name == 'Nora').id, 'com.nora');
    });

    test('speed is converted for each platform, with 1x as normal', () {
      expect(DictationVoice.rateFor(1, web: true, platform: TargetPlatform.android), 1);
      expect(DictationVoice.rateFor(1, web: false, platform: TargetPlatform.android), 0.5);
      expect(DictationVoice.rateFor(1, web: false, platform: TargetPlatform.iOS), 0.5);
      for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
        final rates = [for (final s in speechSpeeds) DictationVoice.rateFor(s, web: false, platform: platform)];
        expect(rates, orderedEquals([...rates]..sort()));
      }
    });
  });

  group('screens', () {
    testWidgets('a full round: whole paragraph read twice, typed, then highlighted', (tester) async {
      final (app, speaker) = await launch(tester);
      await openParagraph(tester, 'Morning meeting');
      final passage = app.passages.first;
      await tester.tap(find.text('1.25x'));
      await tester.pump();
      await tester.tap(find.text('Start'));
      await tester.pump();
      expect(find.text('Breathe and focus'), findsOneWidget);
      expect(speaker.spoken, isEmpty);
      await seconds(tester, 3);
      expect(find.textContaining('Reading 1 of 2'), findsOneWidget);
      // The paragraph itself stays hidden.
      expect(find.textContaining('Our team meets'), findsNothing);
      // Done is not offered until the paragraph has been heard once.
      expect(find.text('Done'), findsNothing);

      await tester.enterText(find.byType(TextField), passage.sentences.first);
      await pumpUntil(tester, find.textContaining('Reading 2 of 2'));
      expect(find.text('Done'), findsOneWidget);
      await pumpUntil(tester, find.textContaining(timeLeft));
      expect(speaker.spoken, [for (var i = 0; i < 2; i++) for (final s in passage.sentences) (s, 1.25)]);

      var typed = '';
      for (final word in passage.text.replaceFirst('every', 'evry').replaceFirst('meets', 'meet').split(' ')) {
        typed = typed.isEmpty ? word : '$typed $word';
        await tester.enterText(find.byType(TextField), typed);
      }
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(find.byType(EchoResultScreen), findsOneWidget);
      expect(find.text('2 wrong'), findsOneWidget);
      expect(find.text('0 missed or extra'), findsOneWidget);
      // Each written word sits directly under the word that was said.
      for (final (said, wrote) in [('every', 'evry'), ('meets', 'meet')]) {
        final above = tester.getCenter(find.text(said)), below = tester.getCenter(find.text(wrote));
        expect(below.dx, moreOrLessEquals(above.dx, epsilon: 1));
        expect(below.dy, greaterThan(above.dy));
      }
      expect(tester.widget<Text>(find.text('evry')).style!.color, Palette.red);
      expect(find.text('You did not write this sentence.'), findsNothing);
      expect(find.text('1.25x', findRichText: true), findsNothing);
      expect(find.textContaining('Follow  ·  1.25x'), findsOneWidget);
      expect(app.progress.echoBests, hasLength(1));
      expect(app.dailyStreak, 1);

      // Tapping a sentence reads it again.
      await tester.ensureVisible(find.byIcon(Icons.volume_up_outlined).first);
      await tester.pumpAndSettle();
      speaker.spoken.clear();
      await tester.tap(find.byIcon(Icons.volume_up_outlined).first);
      await seconds(tester, 2);
      expect(speaker.spoken, [(passage.sentences.first, 1.25)]);

      await tester.tap(find.text('Next paragraph'));
      await tester.pumpAndSettle();
      expect(find.text('Running late'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Practise a little every day'), findsOneWidget);
      expect(find.textContaining('1 of 50 paragraphs'), findsOneWidget);
    });

    testWidgets('time running out shows the result with what was written', (tester) async {
      final (app, speaker) = await launch(tester);
      await openParagraph(tester, 'Morning meeting');
      await tester.tap(find.text('Start'));
      await seconds(tester, 3);
      await tester.enterText(find.byType(TextField), 'Our team meets');
      await pumpUntil(tester, find.textContaining(timeLeft));
      final left = EchoMode.follow.writingSeconds(app.passages.first.wordCount);
      final took = await pumpUntil(tester, find.byType(EchoResultScreen));
      expect(took, inInclusiveRange(left - 1, left + 1));
      expect(find.text('Keep practising'), findsOneWidget);
      expect(app.progress.echoAttempts.single.accuracy, lessThan(20));
    });

    testWidgets('leaving the app stops the voice and restarts the round', (tester) async {
      final (_, speaker) = await launch(tester);
      await openParagraph(tester, 'Morning meeting');
      await tester.tap(find.text('Start'));
      await seconds(tester, 4);
      await tester.enterText(find.byType(TextField), 'Our team');
      for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      for (final state in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      expect(find.text('You stepped away'), findsOneWidget);
      final said = speaker.spoken.length;
      await seconds(tester, 30);
      expect(speaker.spoken.length, said);

      await tester.tap(find.text('Start again'));
      await seconds(tester, 3);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
      expect(speaker.spoken.length, said + 1);
    });

    testWidgets('a voice failure is explained and can be retried', (tester) async {
      final (_, speaker) = await launch(tester);
      await openParagraph(tester, 'Morning meeting');
      speaker.broken = true;
      await tester.tap(find.text('Start'));
      await seconds(tester, 4);
      expect(find.text('The voice could not speak'), findsOneWidget);
      speaker.broken = false;
      await tester.tap(find.text('Try again'));
      await seconds(tester, 4);
      expect(find.textContaining('Reading 1 of 2'), findsOneWidget);
    });

    testWidgets('a voice can be chosen, is sampled, and is saved', (tester) async {
      final (app, speaker) = await launch(tester);
      await openParagraph(tester, 'Morning meeting');
      expect(find.text('Automatic'), findsOneWidget);
      await tester.tap(find.text('Voice'));
      await tester.pumpAndSettle();
      expect(find.text('Female'), findsOneWidget);
      expect(find.text('Male'), findsOneWidget);
      await tester.tap(find.text('Daniel · British'));
      await seconds(tester, 2);
      expect(speaker.spoken, hasLength(1));
      expect(app.store.load().settings.voiceId, 'Daniel|en-GB');
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('Daniel · British · Male'), findsOneWidget);
    });

    testWidgets('the background and accent can be changed, and are saved', (tester) async {
      final (app, _) = await launch(tester);
      Color? titleColor() => tester.widget<Text>(find.text('English Arcade')).style!.color;
      final onBlack = titleColor();
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('White'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Lime accent'));
      await tester.pumpAndSettle();
      final saved = app.store.load().settings;
      expect((saved.lightTheme, saved.accent), (true, 'lime'));
      expect(Palette.accent, AccentColor.lime.onWhite);
      // The screen behind the sheet is redrawn too.
      expect(titleColor(), isNot(onBlack));
      expect(titleColor(), Palette.text);
      expect(Theme.of(tester.element(find.text('English Arcade'))).scaffoldBackgroundColor, Palette.space);

      await tester.tap(find.text('Black'));
      await tester.tap(find.bySemanticsLabel('Plain accent'));
      await tester.pumpAndSettle();
      expect(titleColor(), onBlack);
    });

    testWidgets('a large paste is rejected', (tester) async {
      await launch(tester);
      await openParagraph(tester, 'Morning meeting');
      await tester.tap(find.text('Start'));
      await seconds(tester, 3);
      await tester.enterText(find.byType(TextField), passages().first.text);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(EchoPlayScreen), findsNothing);
    });

    testWidgets('settings change readings and speed, and screens fit a small phone', (tester) async {
      final (app, _) = await launch(tester, size: const Size(320, 568));
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('3'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('3'));
      await tester.ensureVisible(find.text('0.75x'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('0.75x'));
      await tester.pumpAndSettle();
      expect((app.progress.settings.echoReadings, app.progress.settings.speechSpeed), (3, 0.75));
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await openParagraph(tester, 'Morning meeting');
      expect(find.text('readings'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      await tester.tap(find.text('Start'));
      await seconds(tester, 3);
      // With the keyboard up there is still room to type.
      tester.view.viewInsets = const FakeViewPadding(bottom: 260 * 3);
      await tester.pump();
      expect(tester.getSize(find.byType(TextField)).height, greaterThan(80));
      await pumpUntil(tester, find.textContaining(timeLeft));
      await tester.tap(find.text('Done'));
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(find.text('Nothing written'), findsOneWidget);
    });
  });
}

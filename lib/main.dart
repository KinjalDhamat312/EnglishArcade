import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'data/passage_repository.dart';
import 'data/progress_store.dart';
import 'data/word_repository.dart';
import 'domain/run_plan.dart';
import 'features/home/home_screen.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final font in ['Inter', 'NotoSansDevanagari', 'NotoSansGujarati']) {
      yield LicenseEntryWithLineBreaks([font], await rootBundle.loadString('assets/fonts/OFL-$font.txt'));
    }
  });
  if (!kIsWeb) await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  final store = ProgressStore(await SharedPreferences.getInstance());
  final progress = store.load();
  final words = WordRepository(rootBundle);
  final app = AppState(
    catalog: LevelCatalog(await words.load(progress.settings.language)),
    progress: progress,
    store: store,
    words: words,
    passages: await PassageRepository(rootBundle).load(),
  );
  unawaited(app.feedback.init());
  runApp(WordShooterApp(state: app));
}

class WordShooterApp extends StatefulWidget {
  const WordShooterApp({required this.state, super.key});

  final AppState state;

  @override
  State<WordShooterApp> createState() => _WordShooterAppState();
}

class _WordShooterAppState extends State<WordShooterApp> {
  late (bool, String) _look;

  (bool, String) get _saved => (widget.state.progress.settings.lightTheme, widget.state.progress.settings.accent);

  @override
  void initState() {
    super.initState();
    _apply();
    widget.state.addListener(_onChange);
  }

  @override
  void dispose() {
    widget.state.removeListener(_onChange);
    super.dispose();
  }

  void _apply() {
    _look = _saved;
    final (light, accent) = _look;
    Palette.use(light: light, accent: AccentColor.named(accent));
  }

  void _onChange() {
    if (_look == _saved) return;
    setState(_apply);
    // Widgets read Palette directly, so those Flutter would otherwise skip must rebuild too.
    void rebuild(Element element) {
      element
        ..markNeedsBuild()
        ..visitChildren(rebuild);
    }

    (context as Element).visitChildren(rebuild);
  }

  @override
  Widget build(BuildContext context) => AppScope(
    state: widget.state,
    child: MaterialApp(
      title: 'English Arcade',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: Palette.isLight ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
        child: child!,
      ),
      home: const HomeScreen(),
    ),
  );
}

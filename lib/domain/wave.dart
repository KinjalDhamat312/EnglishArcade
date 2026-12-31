import 'dart:math';

import 'word.dart';

enum WaveKind { learn, finalMix, boss, tutorial, daily, endless }

enum SpawnKind { normal, nemesis, boss }

/// A word to be answered in a wave, from its first [start] step to [end].
class WaveTask {
  const WaveTask(this.word, {required this.start, required this.end, this.isNemesis = false});

  final Word word;
  final Stage start;
  final Stage end;
  final bool isNemesis;
}

class WaveSpec {
  const WaveSpec(this.kind, this.title, this.tasks);

  final WaveKind kind;
  final String title;
  final List<WaveTask> tasks;

  bool get loops => kind == WaveKind.daily || kind == WaveKind.endless;
}

/// One falling meteor. A nemesis or boss carries several words, one per layer.
class Spawn {
  Spawn(this.kind, this.layers, {this.name});

  final SpawnKind kind;
  final List<ActiveWord> layers;
  final String? name;
}

class _Entry {
  _Entry(this.task) : stage = task.start;

  final WaveTask task;
  Stage stage;
}

/// Decides which word falls next and when a missed word comes back.
class WaveQueue {
  WaveQueue(this.spec, {Random? random}) : _random = random ?? Random() {
    final entries = spec.tasks.map(_Entry.new).toList();
    if (spec.kind != WaveKind.tutorial) entries.shuffle(_random);
    _pending.addAll(entries);
    total = spec.kind == WaveKind.boss
        ? entries.length
        : entries.fold(0, (sum, e) => sum + e.task.end.index - e.task.start.index + 1);
  }

  final WaveSpec spec;
  final Random _random;
  final List<_Entry> _pending = [];
  final Map<Spawn, _Entry> _inFlight = {};
  bool _bossSent = false;
  Spawn? _boss;

  /// Correct answers needed to finish, for the progress bar.
  late final int total;

  int get remaining {
    if (spec.kind == WaveKind.boss) {
      return _bossSent ? (_boss?.layers.length ?? 0) : total;
    }
    int left(_Entry e) => e.task.end.index - e.stage.index + 1;
    return _pending.fold(0, (s, e) => s + left(e)) + _inFlight.values.fold(0, (s, e) => s + left(e));
  }

  double get progress => total == 0 ? 1 : (1 - remaining / total).clamp(0.0, 1.0);
  bool get isComplete => !spec.loops && remaining == 0;

  Spawn? next() {
    if (spec.kind == WaveKind.boss) {
      if (_bossSent) return null;
      _bossSent = true;
      return _boss = Spawn(
        SpawnKind.boss,
        [for (final e in _pending) ActiveWord(e.task.word, e.stage)],
        name: 'BOSS',
      );
    }
    if (_pending.isEmpty) return null;
    final entry = _pending.removeAt(0);
    final word = entry.task.word;
    final spawn = entry.task.isNemesis
        ? Spawn(
            SpawnKind.nemesis,
            [ActiveWord(word, Stage.recall), ActiveWord(word, Stage.master)],
            name: nemesisName(word),
          )
        : Spawn(SpawnKind.normal, [ActiveWord(word, entry.stage)]);
    _inFlight[spawn] = entry;
    return spawn;
  }

  /// Every layer of [spawn] was answered.
  void destroyed(Spawn spawn) {
    if (spawn == _boss) {
      _boss = null;
      return;
    }
    final entry = _inFlight.remove(spawn);
    if (entry == null || entry.task.isNemesis) return;
    if (entry.stage.index < entry.task.end.index) {
      entry.stage = Stage.values[entry.stage.index + 1];
      // To the back, so every new word is seen before any word repeats.
      _pending.add(entry);
    } else if (spec.loops) {
      entry.stage = Stage.master;
      _pending.add(entry);
    }
  }

  /// [spawn] was not passed. It comes back after 4-6 other words, if that many are left.
  void returnLater(Spawn spawn) {
    final entry = _inFlight.remove(spawn);
    if (entry != null) _pending.insert(min(_pending.length, 4 + _random.nextInt(3)), entry);
  }
}

String nemesisName(Word word) {
  const first = ['Iron', 'Shadow', 'Crimson', 'Frozen', 'Silent', 'Savage', 'Cosmic', 'Phantom'];
  const last = ['Fang', 'Comet', 'Titan', 'Raider', 'Serpent', 'Golem', 'Reaper', 'Vortex'];
  final seed = word.id.codeUnits.fold(7, (h, c) => (h * 31 + c) & 0xffff);
  return '${first[seed % first.length]} ${last[(seed ~/ 8) % last.length]}';
}

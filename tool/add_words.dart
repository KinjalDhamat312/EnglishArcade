// Appends a word pack to a tier. Every 18 words become one new level.
//
//   dart run tool/add_words.dart <easy|medium|advanced> <pack.txt>
//
// Pack format, one word per line: English|Hindi|Gujarati|synonyms (optional)
//   happy|खुश|ખુશ|glad,joyful
//
// Words are only ever appended, so existing levels and saved progress never move.
import 'dart:convert';
import 'dart:io';

const wordsPerLevel = 18;

/// Meaning columns, in pack order.
const languages = ['hi', 'gu'];
const lengths = {
  'easy': (3, 5),
  'medium': (5, 7),
  'advanced': (7, 10),
};

void main(List<String> args) {
  if (args.length < 2 || !lengths.containsKey(args[0])) {
    fail(['Usage: dart run tool/add_words.dart <easy|medium|advanced> <pack.txt>']);
  }
  final tier = args[0];
  final (minLength, maxLength) = lengths[tier]!;
  final tiers = {for (final t in lengths.keys) t: readList('assets/words/$t.json')};
  final meanings = {
    for (final code in languages)
      code: (jsonDecode(File('assets/words/$code.json').readAsStringSync()) as Map).cast<String, String>(),
  };

  final known = {for (final list in tiers.values) for (final w in list) w['id'] as String};
  final errors = <String>[];
  var added = 0;

  for (final raw in File(args[1]).readAsLinesSync()) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final parts = line.split('|').map((p) => p.trim()).toList();
    final word = parts[0].toLowerCase();
    if (parts.length <= languages.length || parts.sublist(1, languages.length + 1).any((p) => p.isEmpty)) {
      errors.add('$word: needs a meaning in ${languages.join(' and ')}');
      continue;
    }
    if (!RegExp(r'^[a-z]+$').hasMatch(word)) errors.add('$word: letters a-z only');
    if (word.length < minLength || word.length > maxLength) {
      errors.add('$word: $tier words need $minLength-$maxLength letters, got ${word.length}');
    }
    if (!known.add(word)) errors.add('$word: already exists');
    final also = parts.length > languages.length + 1
        ? parts[languages.length + 1].split(',').map((s) => s.trim().toLowerCase()).where((s) => s.isNotEmpty).toList()
        : <String>[];
    tiers[tier]!.add({'id': word, 'en': word, if (also.isNotEmpty) 'also': also});
    for (final (i, code) in languages.indexed) {
      meanings[code]![word] = parts[i + 1];
    }
    added++;
  }

  final total = tiers[tier]!.length;
  if (total % wordsPerLevel != 0) {
    errors.add('$tier would have $total words, which is not a multiple of $wordsPerLevel');
  }
  if (errors.isNotEmpty) fail(errors);

  File('assets/words/$tier.json')
    ..createSync(recursive: true)
    ..writeAsStringSync('[\n${tiers[tier]!.map((w) => '  ${jsonEncode(w)}').join(',\n')}\n]\n');
  for (final MapEntry(key: code, value: words) in meanings.entries) {
    File('assets/words/$code.json').writeAsStringSync(
      '{\n${words.entries.map((e) => '  ${jsonEncode(e.key)}: ${jsonEncode(e.value)}').join(',\n')}\n}\n',
    );
  }
  stdout.writeln('Added $added words. $tier now has ${total ~/ wordsPerLevel} levels.');
}

List<Map<String, dynamic>> readList(String path) {
  final file = File(path);
  if (!file.existsSync()) return [];
  return (jsonDecode(file.readAsStringSync()) as List).cast<Map<String, dynamic>>();
}

Never fail(List<String> errors) {
  errors.forEach(stderr.writeln);
  exit(1);
}

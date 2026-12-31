/// Compares what was written with what was said, word by word, and names each difference.
library;

import 'dart:math';

enum MistakeKind {
  spelling('Spelling'),
  grammar('Grammar'),
  wrongWord('Wrong word'),
  missed('Missed'),
  extra('Extra'),
  punctuation('Punctuation and capitals');

  const MistakeKind(this.label);

  final String label;
}

/// A word and where it sits in its source text.
class Token {
  Token(this.text, this.start, this.end, this.marks);

  final String text;
  final int start;
  final int end;

  /// Punctuation that follows the word.
  final String marks;

  /// The form used for comparing: lower case, straight apostrophes, no hyphens.
  String get key {
    final lower = text.toLowerCase().replaceAll('’', "'").replaceAll('-', '');
    return _digits[lower] ?? lower;
  }

  bool get isCapitalised {
    final first = text[0];
    return first != first.toLowerCase();
  }
}

/// Words that line up with each other. Usually one of each; two when a word was split or joined.
class Piece {
  Piece(this.expected, this.typed, this.kind);

  final List<Token> expected;
  final List<Token> typed;

  /// Null when correct.
  MistakeKind? kind;

  /// A missed or extra word whose neighbours were written.
  bool isolated = false;

  /// Punctuation and capitals cannot always be heard, so they still count as correct.
  bool get isCorrect => kind == null || kind == MistakeKind.punctuation;

  /// A word that was missed or added, so it has nothing to pair with.
  bool get isGap => expected.isEmpty || typed.isEmpty;

  String get expectedText => expected.map((t) => t.text).join(' ');
  String get typedText => typed.map((t) => t.text).join(' ');
}

class TextCheck {
  TextCheck._(this.pieces);

  factory TextCheck(String expected, String typed) {
    final pieces = _align(tokenize(expected), tokenize(typed));
    _markIsolated(pieces);
    return TextCheck._(pieces);
  }

  final List<Piece> pieces;

  int get expectedWords => pieces.fold(0, (n, p) => n + p.expected.length);
  int get typedWords => pieces.fold(0, (n, p) => n + p.typed.length);
  int get correctWords => pieces.where((p) => p.isCorrect).length;
  int get extraWords => pieces.where((p) => p.expected.isEmpty).length;

  /// Correct words out of every word that was said or added.
  int get accuracyTotal => expectedWords + extraWords;
  double get accuracy => accuracyTotal == 0 ? 0 : correctWords / accuracyTotal;

  int count(MistakeKind kind) => pieces.where((p) => p.kind == kind).length;

  /// The pieces belonging to each of [sentences], which were compared joined by spaces.
  /// An extra word belongs with the word before it.
  List<List<Piece>> bySentence(List<String> sentences) {
    final groups = [for (final _ in sentences) <Piece>[]];
    var at = 0;
    var end = sentences.first.length;
    for (final piece in pieces) {
      while (piece.expected.isNotEmpty && piece.expected.first.start > end) {
        end += sentences[++at].length + 1;
      }
      groups[at].add(piece);
    }
    return groups;
  }

  static final _word = RegExp(r"[\p{L}\p{N}]+(?:['’\-][\p{L}\p{N}]+)*", unicode: true);
  static final _notMark = RegExp(r'[^.,?!;:]');

  static List<Token> tokenize(String source) {
    final matches = _word.allMatches(source).toList();
    return [
      for (var i = 0; i < matches.length; i++)
        Token(
          matches[i][0]!,
          matches[i].start,
          matches[i].end,
          source.substring(matches[i].end, i + 1 < matches.length ? matches[i + 1].start : source.length).replaceAll(_notMark, ''),
        ),
    ];
  }

  /// Lowest-cost alignment of the two word lists.
  static List<Piece> _align(List<Token> said, List<Token> wrote) {
    final n = said.length, m = wrote.length;
    final cost = List.generate(n + 1, (_) => List<double>.filled(m + 1, double.infinity));
    final step = List.generate(n + 1, (_) => List<(int, int, MistakeKind?)?>.filled(m + 1, null));
    cost[0][0] = 0;

    void offer(int i, int j, int di, int dj, double price, MistakeKind? kind) {
      final total = cost[i - di][j - dj] + price;
      if (total < cost[i][j]) {
        cost[i][j] = total;
        step[i][j] = (di, dj, kind);
      }
    }

    for (var i = 0; i <= n; i++) {
      for (var j = 0; j <= m; j++) {
        if (i > 0 && j > 0) {
          final kind = _compare(said[i - 1], wrote[j - 1]);
          offer(i, j, 1, 1, _price(kind), kind);
        }
        // "a lot" written as "alot", or "sometimes" written as "some times".
        if (i > 1 && j > 0 && said[i - 2].key + said[i - 1].key == wrote[j - 1].key) {
          offer(i, j, 2, 1, 0.6, MistakeKind.spelling);
        }
        if (i > 0 && j > 1 && wrote[j - 2].key + wrote[j - 1].key == said[i - 1].key) {
          offer(i, j, 1, 2, 0.6, MistakeKind.spelling);
        }
        if (i > 0) offer(i, j, 1, 0, 1, MistakeKind.missed);
        if (j > 0) offer(i, j, 0, 1, 1, MistakeKind.extra);
      }
    }

    final pieces = <Piece>[];
    var i = n, j = m;
    while (i > 0 || j > 0) {
      final (di, dj, kind) = step[i][j]!;
      pieces.add(Piece(said.sublist(i - di, i), wrote.sublist(j - dj, j), kind));
      i -= di;
      j -= dj;
    }
    return pieces.reversed.toList();
  }

  static double _price(MistakeKind? kind) => switch (kind) {
        null => 0,
        MistakeKind.punctuation => 0.01,
        MistakeKind.grammar => 0.5,
        MistakeKind.spelling => 0.6,
        // Less than a miss plus an extra word.
        _ => 1.5,
      };

  static MistakeKind? _compare(Token said, Token wrote) {
    final a = said.key, b = wrote.key;
    if (a == b) {
      final sameStyle = said.isCapitalised == wrote.isCapitalised && said.marks == wrote.marks;
      return sameStyle ? null : MistakeKind.punctuation;
    }
    final bareA = a.replaceAll("'", ''), bareB = b.replaceAll("'", '');
    if (bareA == bareB) {
      final changesMeaning = _sameGroup(_confusables, a, b) || a.endsWith("'s") || b.endsWith("'s");
      return changesMeaning ? MistakeKind.grammar : MistakeKind.punctuation;
    }
    if (_sameGroup(_confusables, a, b) || _sameGroup(_functionGroups, a, b) || _isInflection(a, b)) {
      return MistakeKind.grammar;
    }
    return _isMisspelling(a, b) ? MistakeKind.spelling : MistakeKind.wrongWord;
  }

  static bool _sameGroup(List<Set<String>> groups, String a, String b) =>
      groups.any((group) => group.contains(a) && group.contains(b));

  /// A dropped or added "the", "to", "is" and so on is a grammar slip, unless the
  /// words around it are missing too.
  static void _markIsolated(List<Piece> pieces) {
    bool written(int i) => pieces[i].expected.isNotEmpty && pieces[i].typed.isNotEmpty;
    for (var i = 0; i < pieces.length; i++) {
      final piece = pieces[i];
      if (piece.kind != MistakeKind.missed && piece.kind != MistakeKind.extra) continue;
      final before = i == 0 || written(i - 1);
      final after = i == pieces.length - 1 || written(i + 1);
      piece.isolated = before && after && pieces.length > 1;
      final word = (piece.expected + piece.typed).single.key;
      if (piece.isolated && _functionGroups.take(_omittableGroups).any((g) => g.contains(word))) {
        piece.kind = MistakeKind.grammar;
      }
    }
  }

  /// Both words are forms of one base word, such as "work" and "worked".
  static bool _isInflection(String a, String b) {
    if (_sameGroup(_irregular, a, b)) return true;
    final bases = <String>{};
    for (final word in [a, b]) {
      bases.add(word);
      for (final suffix in const ['s', 'es', 'd', 'ed', 'ing', 'er', 'r', 'est', 'st', 'ly']) {
        if (!word.endsWith(suffix) || word.length - suffix.length < 2) continue;
        final stem = word.substring(0, word.length - suffix.length);
        bases.addAll([stem, '${stem}e']);
        if (stem.length > 2 && stem[stem.length - 1] == stem[stem.length - 2]) bases.add(stem.substring(0, stem.length - 1));
        if (stem.endsWith('i')) bases.add('${stem.substring(0, stem.length - 1)}y');
      }
    }
    return bases.any((base) {
      final forms = _forms(base);
      return forms.contains(a) && forms.contains(b);
    });
  }

  static final _vowel = RegExp('[aeiou]');
  static final _doubles = RegExp(r'^[^aeiou]*[aeiou][^aeiouwxy]$');
  static final _consonantY = RegExp(r'[^aeiou]y$');
  static final _hissing = RegExp(r'(s|x|z|ch|sh|o)$');

  /// The regular forms of [base], spelled correctly.
  static Set<String> _forms(String base) {
    if (base.length < 2 || !base.contains(_vowel) && !base.contains('y')) return {base};
    final stem = base.substring(0, base.length - 1);
    if (_consonantY.hasMatch(base)) {
      return {base, '${stem}ies', '${stem}ied', '${base}ing', '${stem}ier', '${stem}iest', '${stem}ily'};
    }
    if (base.endsWith('e')) {
      return {base, '${base}s', '${base}d', base.endsWith('ee') ? '${base}ing' : '${stem}ing', '${base}r', '${base}st', '${base}ly'};
    }
    // "plan" becomes "planned", but "open" stays "opened".
    final root = _doubles.hasMatch(base) ? base + base[base.length - 1] : base;
    return {
      base,
      _hissing.hasMatch(base) ? '${base}es' : '${base}s',
      '${root}ed',
      '${root}ing',
      '${root}er',
      '${root}est',
      '${base}ly',
    };
  }

  /// Close enough in letters to be the intended word, misspelled.
  static bool _isMisspelling(String a, String b) {
    final longest = max(a.length, b.length);
    final distance = _distance(a, b);
    if (longest <= 3) {
      // Only swapped letters ("teh"). "cat" and "car" are different words.
      return distance == 1 && a.length == b.length && (a.split('')..sort()).join() == (b.split('')..sort()).join();
    }
    return distance <= (longest <= 5 ? 1 : 2);
  }

  /// Edits needed to turn one word into the other; a swap of neighbours counts once.
  static int _distance(String a, String b) {
    final d = List.generate(a.length + 1, (i) => List<int>.filled(b.length + 1, 0)..[0] = i);
    for (var j = 0; j <= b.length; j++) {
      d[0][j] = j;
    }
    for (var i = 1; i <= a.length; i++) {
      for (var j = 1; j <= b.length; j++) {
        final same = a[i - 1] == b[j - 1] ? 0 : 1;
        d[i][j] = min(min(d[i - 1][j] + 1, d[i][j - 1] + 1), d[i - 1][j - 1] + same);
        if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) {
          d[i][j] = min(d[i][j], d[i - 2][j - 2] + 1);
        }
      }
    }
    return d[a.length][b.length];
  }
}

const _digits = {
  '1': 'one', '2': 'two', '3': 'three', '4': 'four', '5': 'five', '6': 'six', //
  '7': 'seven', '8': 'eight', '9': 'nine', '10': 'ten', '11': 'eleven', '12': 'twelve',
};

const _confusables = [
  {'their', 'there', "they're", 'theyre'},
  {'your', "you're", 'youre'},
  {'its', "it's"},
  {'to', 'too', 'two'},
  {'then', 'than'},
  {'affect', 'effect'},
  {'lose', 'loose'},
  {'of', 'off'},
  {'were', "we're", 'where'},
  {'well', "we'll"},
  {'whose', "who's"},
  {'weather', 'whether'},
  {'hear', 'here'},
  {'accept', 'except'},
  {'advice', 'advise'},
  {'quiet', 'quite'},
];

/// The first [_omittableGroups] are articles, prepositions and helper verbs.
const _functionGroups = [
  {'a', 'an', 'the'},
  {'in', 'on', 'at', 'to', 'for', 'of', 'from', 'with', 'by', 'about', 'into', 'onto'},
  {'am', 'is', 'are', 'was', 'were', 'be', 'been', 'being'},
  {'have', 'has', 'had', 'having'},
  {'do', 'does', 'did', 'done'},
  {'will', 'would', 'shall', 'should', 'can', 'could', 'may', 'might', 'must'},
  {'i', 'me', 'my', 'mine'},
  {'we', 'us', 'our', 'ours'},
  {'he', 'him', 'his'},
  {'she', 'her', 'hers'},
  {'they', 'them', 'their', 'theirs'},
  {'this', 'these'},
  {'that', 'those'},
];

const _omittableGroups = 6;

const _irregular = [
  {'go', 'goes', 'went', 'gone', 'going'},
  {'see', 'sees', 'saw', 'seen', 'seeing'},
  {'take', 'takes', 'took', 'taken', 'taking'},
  {'give', 'gives', 'gave', 'given', 'giving'},
  {'get', 'gets', 'got', 'gotten', 'getting'},
  {'make', 'makes', 'made', 'making'},
  {'come', 'comes', 'came', 'coming'},
  {'know', 'knows', 'knew', 'known', 'knowing'},
  {'think', 'thinks', 'thought', 'thinking'},
  {'find', 'finds', 'found', 'finding'},
  {'tell', 'tells', 'told', 'telling'},
  {'say', 'says', 'said', 'saying'},
  {'leave', 'leaves', 'left', 'leaving'},
  {'keep', 'keeps', 'kept', 'keeping'},
  {'sleep', 'sleeps', 'slept', 'sleeping'},
  {'meet', 'meets', 'met', 'meeting'},
  {'sit', 'sits', 'sat', 'sitting'},
  {'run', 'runs', 'ran', 'running'},
  {'begin', 'begins', 'began', 'begun', 'beginning'},
  {'write', 'writes', 'wrote', 'written', 'writing'},
  {'speak', 'speaks', 'spoke', 'spoken', 'speaking'},
  {'eat', 'eats', 'ate', 'eaten', 'eating'},
  {'drink', 'drinks', 'drank', 'drunk', 'drinking'},
  {'buy', 'buys', 'bought', 'buying'},
  {'bring', 'brings', 'brought', 'bringing'},
  {'grow', 'grows', 'grew', 'grown', 'growing'},
  {'fly', 'flies', 'flew', 'flown', 'flying'},
  {'forget', 'forgets', 'forgot', 'forgotten', 'forgetting'},
  {'hold', 'holds', 'held', 'holding'},
  {'become', 'becomes', 'became', 'becoming'},
  {'feel', 'feels', 'felt', 'feeling'},
  {'spend', 'spends', 'spent', 'spending'},
  {'send', 'sends', 'sent', 'sending'},
  {'man', 'men'},
  {'woman', 'women'},
  {'child', 'children'},
  {'person', 'people'},
  {'good', 'better', 'best', 'well'},
];

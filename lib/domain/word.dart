enum Tier {
  easy('Easy', '3-5 letters', 3, 5),
  medium('Medium', '5-7 letters', 5, 7),
  advanced('Advanced', '7-10 letters', 7, 10);

  const Tier(this.label, this.hint, this.minLetters, this.maxLetters);

  final String label;
  final String hint;
  final int minLetters;
  final int maxLetters;
}

class Word {
  const Word({
    required this.id,
    required this.en,
    required this.meaning,
    required this.tier,
    this.accepted = const [],
  });

  final String id;
  final String en;
  final String meaning;
  final Tier tier;

  /// Other English words that also count as a correct answer.
  final List<String> accepted;
}

/// How well a word is known. Each correct answer moves it one step on.
enum Stage { learn, recall, master }

/// The word currently shown on a meteor, plus what the player has typed so far.
class ActiveWord {
  ActiveWord(this.word, this.stage) : _answer = word.en;

  final Word word;
  final Stage stage;
  String _answer;
  String typed = '';

  /// The player asked to see the answer, so this attempt cannot count as a pass.
  bool helped = false;

  /// The answer being typed. Switches to a synonym when the letters match one.
  String get answer => _answer;
  bool get isComplete => typed.length == _answer.length;
  int get lettersLeft => _answer.length - typed.length;
  String get nextLetter => isComplete ? '' : _answer[typed.length];

  bool accepts(String letter) => _match(typed + letter.toLowerCase()) != null;

  bool type(String letter) {
    final attempt = typed + letter.toLowerCase();
    final match = _match(attempt);
    if (match == null) return false;
    _answer = match;
    typed = attempt;
    return true;
  }

  String? _match(String attempt) {
    if (_answer.startsWith(attempt)) return _answer;
    if (word.en.startsWith(attempt)) return word.en;
    for (final other in word.accepted) {
      if (other.startsWith(attempt)) return other;
    }
    return null;
  }

  /// Dots for the missing letters. Shows the English only after asking for help.
  String get hint => helped ? _answer.substring(typed.length) : '·' * lettersLeft;
}

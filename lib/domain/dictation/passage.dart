enum Topic {
  corporate('Corporate'),
  daily('Daily life'),
  travel('Travel and services'),
  story('Short stories'),
  ideas('Ideas');

  const Topic(this.label);

  final String label;
}

/// One paragraph to listen to and write.
class Passage {
  const Passage({
    required this.id,
    required this.topic,
    required this.level,
    required this.title,
    required this.sentences,
  });

  factory Passage.fromJson(Map<String, dynamic> json) => Passage(
        id: json['id'] as String,
        topic: Topic.values.byName(json['topic'] as String),
        level: json['level'] as int,
        title: json['title'] as String,
        sentences: (json['sentences'] as List).cast<String>(),
      );

  final String id;
  final Topic topic;

  /// Difficulty, 1 to 3.
  final int level;
  final String title;
  final List<String> sentences;

  String get text => sentences.join(' ');
  int get wordCount => text.split(' ').length;
}

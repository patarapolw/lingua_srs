/// What passes between a lesson and a dictionary when the dictionary fills
/// in the words a lesson lists without a meaning: the word as the lesson has
/// it ([WordToFill]), and an entry for it ([WordFill]). Plain data, as
/// lessons are parsed in another isolate.
library;

/// A word a lesson gives no meaning: `- 食べる` in its `## Vocabulary`
/// section, or `target: 食べる` alone in its frontmatter.
class WordToFill {
  final String word;

  /// The reading the lesson gives, or empty: `行 (háng)` is then not the 行
  /// read *xíng*.
  final String reading;

  /// The other written forms the lesson gives, by frontmatter key (`hanja`,
  /// `kanji`, `simplified`, `traditional`).
  final Map<String, String> forms;

  /// Whether it is listed as a kanji, in a `kanji` section: a dictionary of
  /// words is not asked for it, as 食 the character is not 食 the word.
  final bool isKanji;

  const WordToFill(
    this.word, {
    this.reading = '',
    this.forms = const {},
    this.isKanji = false,
  });

  /// The same for the same word written with the same reading and forms.
  String get key => [
    word,
    reading,
    if (isKanji) 'kanji',
    for (final MapEntry(:key, :value) in forms.entries) '$key=$value',
  ].join('\u0000');
}

/// One meaning of a dictionary's word, to fill a [WordToFill] in with.
class WordFill {
  /// As lesson YAML writes an entry, without `target`: `id`, `meaning`,
  /// `notes`, `examples`, and the reading and forms the lesson's way of
  /// writing the word doesn't show.
  final Map<String, Object> entry;

  /// The lesson section of its part of speech: `verbs`.
  final String section;

  const WordFill({required this.entry, required this.section});

  /// The same as in lessons made from the dictionary's tags, so that a word
  /// in both is one word.
  String get id => entry['id']! as String;
  String get meaning => entry['meaning']! as String;

  /// The reading and other forms, to tell alike words apart in a list.
  List<String> get forms => [
    for (final key in const [
      'reading',
      'pinyin',
      'kanji',
      'hanja',
      'simplified',
      'traditional',
    ])
      if (entry[key] case final String form when form.isNotEmpty) form,
  ];
}

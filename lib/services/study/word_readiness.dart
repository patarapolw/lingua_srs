/// How ready a new word is to learn, from what the learner knows: the share
/// of its pieces (Chinese characters) that are known, whether one of its
/// sentences has no other unknown piece, and whether it is in a sentence
/// already seen on a review card (#584). Orders new cards (`pickNewCards`)
/// and the lessons of *Regroup words* (`LessonRegroup`).
library;

/// The share of [pieces] in [known], from 0 to 1; 0 without pieces.
double knownShare(Set<String> pieces, Set<String> known) =>
    pieces.isEmpty ? 0 : pieces.where(known.contains).length / pieces.length;

/// Whether one of [sentences], a word's sentences as the pieces of each, has
/// every piece in [known], apart from the word's own [pieces]. A sentence
/// without pieces says nothing about the word, so it doesn't count.
bool hasKnownSentence(
  Set<String> pieces,
  Iterable<Set<String>> sentences,
  Set<String> known,
) => sentences.any(
  (sentence) =>
      sentence.isNotEmpty &&
      sentence.every(
        (piece) => known.contains(piece) || pieces.contains(piece),
      ),
);

/// Finds words in a set of sentences by their plain text, as fits a language
/// written without spaces or inflection, such as Chinese.
///
/// Sentences are looked up by a word's rarest character, so that checking
/// each new word of a lesson doesn't go over every sentence.
class SentenceWords {
  SentenceWords([Iterable<String> sentences = const []]) {
    sentences.forEach(add);
  }

  void add(String sentence) {
    for (final character in sentence.runes.toSet()) {
      _byCharacter.putIfAbsent(character, () => []).add(sentence);
    }
  }

  final Map<int, List<String>> _byCharacter = {};

  /// Whether a sentence has one of [forms], a word's written forms. Forms of
  /// one character are never found: most of the time the character is only
  /// part of another word there, as 人 is in 人民.
  bool hasAny(Iterable<String> forms) => forms.any(_has);

  bool _has(String form) {
    final characters = form.trim().runes.toList();
    if (characters.length < 2) return false;
    var fewest = _byCharacter[characters.first] ?? const <String>[];
    for (final character in characters.skip(1)) {
      final sentences = _byCharacter[character] ?? const <String>[];
      if (sentences.length < fewest.length) fewest = sentences;
    }
    final word = form.trim();
    return fewest.any((sentence) => sentence.contains(word));
  }
}

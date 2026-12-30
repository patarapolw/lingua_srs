/// How ready a new word is to learn, from what the learner knows: the share
/// of its pieces (Chinese characters, Hanja) that are known, whether one of
/// its sentences has no other unknown piece, and whether it is in a sentence
/// already seen on a review card (#584). Orders new cards (`pickNewCards`)
/// and the lessons of *Regroup words* (`LessonRegroup`).
library;

import '../../languages/word_in_sentence.dart';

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

/// A set of sentences to look for words in, as each language finds them
/// (`LanguageSupport.findInSentences`).
///
/// Sentences are looked up by a word's rarest character, so that checking
/// each new word of a lesson doesn't go over every sentence.
class SentenceWords {
  SentenceWords([Iterable<String> sentences = const []]) {
    sentences.forEach(add);
  }

  void add(String sentence) {
    final entry = (
      at: _count++,
      text: sentence,
      lowercase: sentence.toLowerCase(),
    );
    for (final character in entry.lowercase.runes.toSet()) {
      _byCharacter.putIfAbsent(character, () => []).add(entry);
    }
  }

  var _count = 0;

  /// By lowercase character, whether or not a word is looked for by case.
  final Map<int, List<_Sentence>> _byCharacter = {};

  /// Whether a sentence has a word, which any of [ways] finds.
  bool hasAny(Iterable<WordInSentence> ways) =>
      ways.any((way) => _having(way).isNotEmpty);

  /// The sentences that have a word, which any of [ways] finds, each by its
  /// place in the order they were added.
  Set<int> find(Iterable<WordInSentence> ways) => {
    for (final way in ways)
      for (final sentence in _having(way)) sentence.at,
  };

  Iterable<_Sentence> _having(WordInSentence way) {
    List<_Sentence>? fewest;
    for (final character in way.characters.toLowerCase().runes) {
      final sentences = _byCharacter[character];
      if (sentences == null) return const [];
      if (fewest == null || sentences.length < fewest.length) {
        fewest = sentences;
      }
    }
    return (fewest ?? const []).where(
      (sentence) =>
          way.isIn(way.ignoresCase ? sentence.lowercase : sentence.text),
    );
  }
}

typedef _Sentence = ({int at, String text, String lowercase});

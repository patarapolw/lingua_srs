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
    final entry = (text: sentence, lowercase: sentence.toLowerCase());
    for (final character in entry.lowercase.runes.toSet()) {
      _byCharacter.putIfAbsent(character, () => []).add(entry);
    }
  }

  /// By lowercase character, whether or not a word is looked for by case.
  final Map<int, List<({String text, String lowercase})>> _byCharacter = {};

  /// Whether a sentence has a word, which any of [ways] finds.
  bool hasAny(Iterable<WordInSentence> ways) => ways.any(_has);

  bool _has(WordInSentence way) {
    List<({String text, String lowercase})>? fewest;
    for (final character in way.characters.toLowerCase().runes) {
      final sentences = _byCharacter[character];
      if (sentences == null) return false;
      if (fewest == null || sentences.length < fewest.length) {
        fewest = sentences;
      }
    }
    return fewest?.any(
          (sentence) =>
              way.isIn(way.ignoresCase ? sentence.lowercase : sentence.text),
        ) ??
        false;
  }
}

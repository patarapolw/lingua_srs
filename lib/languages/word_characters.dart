/// The Han characters a word is written with, each to be made a card of its
/// own from the word's editor (*Add kanji card…*).
library;

import 'language_support.dart';

/// One Han character of a word, with what the word itself says of it: no
/// dictionary and no AI is asked. What the word doesn't say for sure is
/// empty, for the learner to fill in.
class WordCharacter {
  final String character;

  /// How the word reads it, when the reading has a syllable for each of the
  /// word's characters: 学 in 学校 (xuéxiào) is xué.
  final String reading;

  /// The kun'yomi a Japanese verb or adjective shows: た.べる of 食べる.
  final String kunyomi;

  /// The character's other form, when the word gives both of its own.
  final String simplified, traditional;

  const WordCharacter(
    this.character, {
    this.reading = '',
    this.kunyomi = '',
    this.simplified = '',
    this.traditional = '',
  });

  /// The Han characters of [text] in order, repeated ones included. The
  /// iteration mark 々 is no character to learn.
  static List<String> hanOf(String text) => [
    for (final match in Scripts.han.allMatches(text))
      if (!const {'々', '〻'}.contains(match[0])) match[0]!,
  ];

  /// [characters], each once: the first with a reading, or else the first.
  static List<WordCharacter> distinct(Iterable<WordCharacter> characters) {
    final found = <String, WordCharacter>{};
    for (final character in characters) {
      final before = found[character.character];
      if (before == null ||
          (before.reading.isEmpty && character.reading.isNotEmpty)) {
        found[character.character] = character;
      }
    }
    return found.values.toList();
  }
}

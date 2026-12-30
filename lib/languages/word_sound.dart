/// How a word sounds, read from its notes.
library;

import '../models/vocab_item.dart';

/// Reads how a word sounds from the line of its notes that says it in IPA:
/// `IPA: /mɛ.zɔ̃/`. A word made from Wiktionary can have that line, and a
/// learner can write one.
///
/// Like a noun's gender (`NounGender`), it is not a field of its own, and is
/// never guessed from the spelling. Korean's IPA is: its spelling says how it
/// sounds (`KoreanPronunciationService`).
abstract final class WordSound {
  static final _line = RegExp(
    r'^\s*IPA:\s*(/[^/]+/|\[[^\[\]]+\])\s*$',
    multiLine: true,
    caseSensitive: false,
  );

  /// The line of the notes that says [ipa], with its slashes or brackets.
  static String line(String ipa) => 'IPA: $ipa';

  /// How [vocab] sounds as a card shows it, `/mɛ.zɔ̃/`, or null when its
  /// notes don't say. A word merged from two can have two: `/fis/, /fil/`.
  static String? of(VocabItem vocab) {
    final sounds = {
      for (final match in _line.allMatches(vocab.notes)) match[1]!,
    };
    return sounds.isEmpty ? null : sounds.join(', ');
  }
}

/// What lessons made from a dictionary have in common, whatever the
/// dictionary (a Pleco export is one) and the language, so that they all
/// import alike: how many words a lesson holds, how long a meaning gets, and
/// the section of a word with no known part of speech.
///
/// The import treats lessons as a dictionary's when their file says so
/// (`PickedMarkdownSource.fromDictionary`).
abstract final class DictionaryLessons {
  /// How many words a lesson holds at most. More are split into parts.
  static const partSize = 100;

  /// About how long a meaning gets, in characters ([shortMeaning]).
  static const meaningLength = 80;

  /// The section of a word whose part of speech the dictionary doesn't say.
  static const fallbackSection = 'words';

  /// [glosses] joined by `; `, as many as fit in [meaningLength], and at
  /// least the first: a meaning short enough for a card's front. The word's
  /// notes are to keep the whole definition, since the rest is left out here.
  static String shortMeaning(Iterable<String> glosses) {
    final kept = <String>[];
    var length = 0;
    for (final gloss in glosses) {
      if (kept.isNotEmpty && length + 2 + gloss.length > meaningLength) break;
      kept.add(gloss);
      length += (kept.length > 1 ? 2 : 0) + gloss.length;
    }
    return kept.join('; ');
  }
}

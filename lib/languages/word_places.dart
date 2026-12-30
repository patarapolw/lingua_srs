/// Where a word is written in a sentence, for marking it in `**` and
/// blanking it on a card.
library;

/// Finds a word as written, without taking a part of another word for it.
///
/// In a script that puts spaces between words ([_spaced]), a word is only
/// found where it stands on its own: French `an` in `dans un an` is the last
/// one. Korean, whose particles follow the word (`사과를`), and scripts
/// without spaces, such as Japanese's, have no such edges, so there a word is
/// found anywhere.
abstract final class WordPlaces {
  static const _spaced =
      r'\p{Script=Latin}\p{Script=Cyrillic}\p{Script=Greek}\p{N}';

  static final _startsSpaced = RegExp('^[$_spaced]', unicode: true);
  static final _endsSpaced = RegExp('[$_spaced]\\p{M}*\$', unicode: true);

  /// The rest of a word after the one looked for: an accent written as a
  /// character of its own, a letter, or an apostrophe and a letter (`n't`),
  /// except the `'s` of a possessive.
  static const _rest =
      "\\p{M}|[$_spaced]|['’](?!s(?![\\p{L}\\p{M}\\p{N}]))[$_spaced]";

  /// The fewest letters a word has for [startsOf] to look for it.
  static const _fewestLetters = 3;

  /// Everywhere [word] stands as a whole word in [text], ignoring case.
  static List<Match> wholeIn(String text, String word) =>
      _find(text, word, whole: true);

  /// Everywhere a word of [text] starts with [word], ignoring case, as `cats`
  /// does with `cat`: a last resort for its inflected forms, when [word]
  /// isn't there whole. Empty for a very short word, which starts too many
  /// others (`an`, `année`).
  static List<Match> startsOf(String text, String word) =>
      word.trim().runes.length < _fewestLetters
      ? const []
      : _find(text, word, whole: false);

  /// A pattern for any of [words], each as a whole word as [wholeIn] finds
  /// it, ignoring case.
  static RegExp wholePattern(Iterable<String> words) => RegExp(
    words.map((word) => _pattern(word, whole: true)).join('|'),
    caseSensitive: false,
    unicode: true,
  );

  static List<Match> _find(String text, String word, {required bool whole}) {
    final wanted = word.trim();
    if (wanted.isEmpty) return const [];
    return RegExp(
      _pattern(wanted, whole: whole),
      caseSensitive: false,
      unicode: true,
    ).allMatches(text).toList();
  }

  static String _pattern(String wanted, {required bool whole}) {
    final before = _startsSpaced.hasMatch(wanted)
        ? '(?<![$_spaced]\\p{M}*)'
        : '';
    final after = !_endsSpaced.hasMatch(wanted)
        ? ''
        : whole
        ? '(?!$_rest)'
        : '(?=[$_spaced])';
    return '$before${RegExp.escape(wanted)}$after';
  }
}

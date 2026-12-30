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
    words.map((word) => _pattern(word)).join('|'),
    caseSensitive: false,
    unicode: true,
  );

  /// The edges of [_pattern], compiled once: whole scripts make a pattern so
  /// large that compiling one for each word took nearly all the time of a
  /// large import (#686).
  static final _before = _edge(_beforePattern);
  static final _afterWhole = _edge(_afterWholePattern);
  static final _afterStart = _edge(_afterStartPattern);

  static RegExp _edge(String pattern) =>
      RegExp(pattern, caseSensitive: false, unicode: true);

  /// Everywhere [word] is in [text] with the edges asked for.
  static List<Match> _find(String text, String word, {required bool whole}) {
    final wanted = word.trim();
    if (wanted.isEmpty) return const [];
    final written = RegExp(
      RegExp.escape(wanted),
      caseSensitive: false,
      unicode: true,
    );
    if (!written.hasMatch(text)) return const [];
    final before = _startsSpaced.hasMatch(wanted) ? _before : null;
    final after = !_endsSpaced.hasMatch(wanted)
        ? null
        : whole
        ? _afterWhole
        : _afterStart;
    final found = <Match>[];
    for (var from = 0; from <= text.length;) {
      final match = written.allMatches(text, from).firstOrNull;
      if (match == null) break;
      if ((before == null || before.matchAsPrefix(text, match.start) != null) &&
          (after == null || after.matchAsPrefix(text, match.end) != null)) {
        found.add(match);
        from = match.end;
      } else {
        // The next place can overlap this one: `a a` in `ba a a`.
        from = match.start + (_startsPair(text, match.start) ? 2 : 1);
      }
    }
    return found;
  }

  /// Whether the character at [at] in [text] is two UTF-16 units.
  static bool _startsPair(String text, int at) =>
      at + 1 < text.length &&
      (text.codeUnitAt(at) & 0xFC00) == 0xD800 &&
      (text.codeUnitAt(at + 1) & 0xFC00) == 0xDC00;

  static const _beforePattern = '(?<![$_spaced]\\p{M}*)';
  static const _afterWholePattern = '(?!$_rest)';
  static const _afterStartPattern = '(?=[$_spaced])';

  static String _pattern(String wanted) {
    final before = _startsSpaced.hasMatch(wanted) ? _beforePattern : '';
    final after = !_endsSpaced.hasMatch(wanted) ? '' : _afterWholePattern;
    return '$before${RegExp.escape(wanted)}$after';
  }
}

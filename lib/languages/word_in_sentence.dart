import 'dart:math' as math;

/// One way to find a word in a sentence, as its language gives them
/// (`LanguageSupport.findInSentences`): as written, whole, or in some of its
/// inflected forms.
class WordInSentence {
  WordInSentence._(this.characters, this._isIn, {this.ignoresCase = false});

  /// [text] anywhere in the sentence, even inside a longer word.
  factory WordInSentence.text(String text) {
    final word = text.trim();
    return WordInSentence._(word, (sentence) => sentence.contains(word));
  }

  /// [text] with no letter, digit or accent right before or after it,
  /// ignoring case: `cat` in `The Cat's`, not in `concatenate` or, for
  /// `don`, in `don't`. With [after], only where that is true of the text
  /// before it, in lowercase.
  factory WordInSentence.wholeWord(
    String text, {
    bool Function(String before)? after,
  }) {
    final word = text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    return WordInSentence._(word, ignoresCase: true, (sentence) {
      for (
        var start = sentence.indexOf(word);
        start >= 0;
        start = sentence.indexOf(word, start + 1)
      ) {
        if (!_letterBefore.hasMatch(
              sentence.substring(math.max(0, start - 2), start),
            ) &&
            _restOfWord.matchAsPrefix(sentence, start + word.length) == null &&
            (after == null || after(sentence.substring(0, start)))) {
          return true;
        }
      }
      return false;
    });
  }

  /// What [pattern] finds, a regular expression matching only sentences that
  /// have all of [characters]. It is compiled when first needed: most words
  /// are ruled out by their characters.
  factory WordInSentence.pattern(String characters, String pattern) {
    late final regExp = RegExp(pattern);
    return WordInSentence._(characters, regExp.hasMatch);
  }

  /// What [isIn] says, of sentences that have all of [characters].
  factory WordInSentence.where(
    String characters,
    bool Function(String sentence) isIn,
  ) => WordInSentence._(characters, isIn);

  /// Characters every sentence with the word has, by which the sentences to
  /// check are looked up. Never empty.
  final String characters;

  /// Whether [isIn] takes the sentence in lowercase.
  final bool ignoresCase;

  final bool Function(String sentence) _isIn;

  /// Whether [sentence] has the word.
  bool isIn(String sentence) => _isIn(sentence);

  /// At the end of the two code units before a match: a character outside the
  /// BMP takes both.
  static final _letterBefore = RegExp(r'[\p{L}\p{M}\p{N}]$', unicode: true);

  /// More of the same word: a letter, or an apostrophe and a letter (`n't`),
  /// except the `'s` of a possessive.
  static final _restOfWord = RegExp(
    r"[\p{L}\p{M}\p{N}]|['’](?!s(?![\p{L}\p{M}\p{N}]))\p{L}",
    unicode: true,
  );
}

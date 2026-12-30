/// Guesses which Cantonese words are the common ones from Wiktionary's own
/// sentences in Cantonese. Plain Dart, for `tool/wiktionary/build.dart`.
library;

import 'dart:math';

import '../../mandarin/pinyin_words.dart';
import '../../mandarin/wiktionary/mandarin_word_use.dart';

/// Counts words as [MandarinWordUse] does, but for how a sentence is cut:
/// Jyutping has a space after every syllable, not every word.
class CantoneseWordUse extends MandarinWordUse {
  /// The most characters of a word that is looked for.
  static const _longest = 8;

  static final _syllable = RegExp('[a-z]+[1-6]');
  static final _notJyutping = RegExp('[^a-z1-6]');

  @override
  String key(String reading) =>
      reading.toLowerCase().replaceAll(_notJyutping, '');

  @override
  String toneless(String reading) => reading.replaceAll(RegExp('[1-6]'), '');

  /// The longest word of the dictionary at each place, read as it is there.
  @override
  Iterable<(String, String)> wordsIn(
    String text,
    String reading,
    bool Function(String characters, String reading) isWord,
  ) sync* {
    final characters = [
      for (final rune in PinyinWords.characters(text).runes)
        String.fromCharCode(rune),
    ];
    final syllables = [
      for (final match in _syllable.allMatches(reading.toLowerCase()))
        match[0]!,
    ];
    if (characters.length != syllables.length) return;
    for (var from = 0; from < characters.length;) {
      var length = min(_longest, characters.length - from);
      for (; length > 0; length--) {
        final word = characters.sublist(from, from + length).join();
        final read = syllables.sublist(from, from + length).join();
        if (!isWord(word, read)) continue;
        yield (word, read);
        break;
      }
      from += max(1, length);
    }
  }
}

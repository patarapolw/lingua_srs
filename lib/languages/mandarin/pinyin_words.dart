/// Cuts Chinese sentences into words by their pinyin, which has the spaces
/// that Chinese is written without. Plain Dart, for
/// `tool/wiktionary/build.dart`.
library;

import 'pinyin.dart';

abstract final class PinyinWords {
  static final _han = RegExp(r'\p{Script=Han}', unicode: true);
  static final _punctuation = RegExp('[《》“”"‘’.,!?;:()（）。，！？：；、…—]');
  static final _notLetters = RegExp(r'[^\p{L}\p{M}]', unicode: true);
  static final _latin = RegExp(r'[\p{Script=Latin}\p{N}]', unicode: true);

  /// How many syllables [word] is as pinyin (`Xiāofèizhě` is 3), or null
  /// when it is not pinyin.
  static int? syllableCount(String word) {
    final plain = word
        .replaceAll(_punctuation, '')
        .split(RegExp("[-'·]"))
        .where((part) => part.isNotEmpty)
        .toList();
    if (plain.isEmpty) return null;
    var total = 0;
    for (final part in plain) {
      final count = Pinyin.syllableCount(part);
      if (count == null) return null;
      total += count;
    }
    return total;
  }

  /// [pinyin] as readings are compared: its letters alone, in lowercase.
  static String key(String pinyin) =>
      pinyin.replaceAll(_notLetters, '').toLowerCase();

  /// The characters of [text]: only its Han ones, with no punctuation.
  static String characters(String text) =>
      [for (final match in _han.allMatches(text)) match[0]!].join();

  /// The words of [chinese], a sentence read [pinyin], with the reading of
  /// each ([key]). Null when the two don't have as many syllables.
  static List<({String word, String reading})>? split(
    String chinese,
    String pinyin,
  ) {
    final characters = [
      for (final match in _han.allMatches(chinese)) match[0]!,
    ];
    final words = <({String word, String reading})>[];
    var at = 0;
    for (final written in pinyin.split(RegExp(r'\s+'))) {
      final reading = key(written);
      if (reading.isEmpty) continue;
      final count = syllableCount(written);
      if (count == null) {
        // A word in Latin letters (`OK`) is as it is in the sentence.
        if (_latin.hasMatch(chinese)) continue;
        return null;
      }
      if (at + count > characters.length) return null;
      words.add((
        word: characters.sublist(at, at + count).join(),
        reading: reading,
      ));
      at += count;
      // The 儿 of an erhua (`fānggér`) has no syllable of its own.
      if (at < characters.length &&
          (characters[at] == '儿' || characters[at] == '兒')) {
        final plain = Pinyin.plain(reading);
        if (plain.endsWith('r') && plain != 'er') at++;
      }
    }
    return at == characters.length ? words : null;
  }
}

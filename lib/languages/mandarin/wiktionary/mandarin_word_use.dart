/// Guesses which Mandarin words are the common ones from Wiktionary's own
/// sentences, since it doesn't say. Plain Dart, for
/// `tool/wiktionary/build.dart`.
library;

import 'dart:math';

import '../../../services/dictionary/wiktionary/wiktionary_reader.dart';
import '../pinyin.dart';
import '../pinyin_words.dart';

/// Counts how many sentences use each word, to put the common words first: no
/// list of common words is needed. Other languages have `WiktionaryWordUse`,
/// which needs spaces between words; here the pinyin has them, and tells 行
/// *xíng* from 行 *háng* too.
///
/// Give it every sentence, then ask for the order.
class MandarinWordUse {
  /// The most words of the pinyin that one word is written as: 的话 is
  /// `de huà`, and a proverb is several.
  static const _mostParts = 4;

  /// How much a word with an example gains: as one used nearly three times as
  /// much. A card can ask for it in a sentence, but a common word still goes
  /// before a rare one.
  static const _exampleGain = 1.0;

  /// The sentences counted, by their pinyin: each comes in both scripts, and
  /// can be under several words.
  final _seen = <String>{};

  /// How many sentences have each run of up to [_mostParts] words, by its
  /// characters and reading.
  final _uses = <String, Map<String, int>>{};

  /// Counts the words of [text], a sentence in either script read [pinyin].
  void addSentence(String text, String pinyin) {
    if (!_seen.add(PinyinWords.key(pinyin))) return;
    final words = PinyinWords.split(text, pinyin);
    if (words == null) return;
    final found = <(String, String)>{};
    for (var from = 0; from < words.length; from++) {
      var characters = '', reading = '';
      for (var at = from; at < min(from + _mostParts, words.length); at++) {
        characters += words[at].word;
        reading += words[at].reading;
        found.add((characters, reading));
      }
    }
    for (final (characters, reading) in found) {
      final readings = _uses[characters] ??= {};
      readings[reading] = (readings[reading] ?? 0) + 1;
    }
  }

  /// [words] with the common ones first, by how many sentences use them and
  /// whether they have an example; as they were among equals.
  List<KaikkiWord> inOrder(Iterable<KaikkiWord> words) {
    final all = words.toList();
    final byForm = <String, List<int>>{};
    for (final (place, word) in all.indexed) {
      for (final form in {
        PinyinWords.characters(word.word),
        if (word.simplified.isNotEmpty) PinyinWords.characters(word.simplified),
      }) {
        (byForm[form] ??= []).add(place);
      }
    }
    final readings = [
      for (final word in all)
        {
          PinyinWords.key(word.reading),
          if (word.otherReading.isNotEmpty) PinyinWords.key(word.otherReading),
        },
    ];
    final uses = List.filled(all.length, 0.0);
    for (final MapEntry(key: form, value: counts) in _uses.entries) {
      final places = byForm[form];
      if (places == null) continue;
      for (final MapEntry(key: reading, value: count) in counts.entries) {
        final read = _readAs(reading, places, readings);
        for (final place in read) {
          uses[place] += count / read.length;
        }
      }
    }
    final scores = [
      for (final (place, word) in all.indexed)
        log(1 + uses[place]) +
            (word.senses.any((sense) => sense.hasExample) ? _exampleGain : 0),
    ];
    final order = [for (var place = 0; place < all.length; place++) place]
      ..sort((a, b) {
        final byScore = scores[b].compareTo(scores[a]);
        return byScore != 0 ? byScore : a.compareTo(b);
      });
    return [for (final place in order) all[place]];
  }

  /// Those of [places], words written alike, that are read [reading], or else
  /// read so but for the tones: 不 is `bú` in some sentences, and 朋友
  /// `péngyǒu`. None when it is another word, such as 都 *dōu* for 都 *dū*.
  static List<int> _readAs(
    String reading,
    List<int> places,
    List<Set<String>> readings,
  ) {
    final same = [
      for (final place in places)
        if (readings[place].contains(reading)) place,
    ];
    if (same.isNotEmpty) return same;
    final toneless = Pinyin.toneless(reading);
    return [
      for (final place in places)
        if (readings[place].any((r) => Pinyin.toneless(r) == toneless)) place,
    ];
  }
}

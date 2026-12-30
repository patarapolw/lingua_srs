/// Puts the common words of the Korean Basic Dictionary first within each
/// learner level, for `tool/krdict/build.dart`. krdict doesn't say how common
/// a word is, but its own example sentences show it: they use common words
/// more. Plain Dart, since the tool runs without Flutter.
library;

import '../hangul_text.dart';
import '../korean_sentence_forms.dart';
import 'krdict_data.dart';

abstract final class KrdictOrder {
  /// People in krdict's sentences whose names are also words: 지수 (an index)
  /// is in thousands of them, and 김 (seaweed) and 박 (a gourd) are
  /// surnames, and 부산 (bustling) is the city. Only the examples of the
  /// words themselves count for these.
  static const _names = {'지수', '김', '박', '부산'};

  /// Forms that are nearly always of a word [KoreanSentenceForms] doesn't
  /// find in them, and look like another: 게 is short for 것이 far more often
  /// than it is a crab, and 말로 is 말 with a particle, not the end of
  /// one's life.
  static const _formsOf = {
    '게': '것',
    '걸': '것',
    '건': '것',
    '거니': '것',
    '땐': '때',
    '때면': '때',
    '적의': '적',
    '명의': '명',
    '중인': '중',
    '말로': '말',
    '일로': '일',
    '가신': '가다',
    '가신다': '가다',
    '라는': '라고',
  };

  /// The letters of a spaced word, without the punctuation and digits around
  /// it.
  static final _letters = RegExp('[가-힣一-鿿A-Za-z]+');

  /// [unsorted] by level ([KrdictRank]), and in each by how many example
  /// sentences use them ([uses]), the most first. Affixes and endings (`-들`)
  /// come last in their level: no sentence has one as a word. Those used as
  /// often are in alphabetical order.
  ///
  /// The same for the same entries in any order, so that a file it has sorted
  /// stays as it is, and apps aren't offered it as a new one.
  static List<KrdictEntry> sorted(Iterable<KrdictEntry> unsorted) {
    final entries = [...unsorted]
      ..sort((a, b) {
        final byWord = a.word.compareTo(b.word);
        return byWord != 0 ? byWord : a.id.compareTo(b.id);
      });
    final counts = uses(entries);
    final places = [for (var place = 0; place < entries.length; place++) place]
      ..sort((a, b) {
        final byLevel = entries[a].rank.compareTo(entries[b].rank);
        if (byLevel != 0) return byLevel;
        final byUse = counts[b].compareTo(counts[a]);
        return byUse != 0 ? byUse : a.compareTo(b);
      });
    return [for (final place in places) entries[place]];
  }

  /// How many of the example sentences of all [entries] use each, in any
  /// form (먹어요 for 먹다, 학교에서 for 학교).
  ///
  /// What a sentence writes can be a form of several words. It counts for
  /// the word the sentence is an example of. Otherwise it counts for the word
  /// [_formsOf] gives, or for those of the lowest level, so 우리 is "we" and not a form of 우리다 (to steep),
  /// and is shared among them by how many examples each has: krdict gives
  /// more to words with more meanings, so 말 (speech) gets more than 말 (a
  /// horse).
  static List<double> uses(List<KrdictEntry> entries) {
    // Each sentence once, with the entries it is an example of.
    final owners = <String, Set<int>>{};
    final examples = List.filled(entries.length, 0);
    final places = <String, List<int>>{};
    for (final (place, entry) in entries.indexed) {
      if (!_isAffix(entry)) (places[entry.word] ??= []).add(place);
      for (final sense in entry.senses) {
        examples[place] += sense.examples.length;
        for (final example in sense.examples) {
          (owners[example] ??= {}).add(place);
        }
      }
    }
    final sentences = [...owners.keys];
    final ownersOf = [...owners.values];
    final sentencesWith = <String, Set<int>>{};
    for (final (number, sentence) in sentences.indexed) {
      for (final match in _letters.allMatches(sentence)) {
        (sentencesWith[match[0]!] ??= {}).add(number);
      }
    }

    final counts = List.filled(entries.length, 0.0);
    final written = [...sentencesWith.keys]..sort();
    final wordsOf = <String, Set<String>>{};
    for (final MapEntry(key: word, value: at) in places.entries) {
      final first = _letters.firstMatch(word)?[0];
      if (first == null) continue;
      if (word.contains(' ')) {
        // A phrase, found whole: its words count for themselves too.
        final ways = KoreanSentenceForms.of(word).toList();
        final found = {
          for (final number in sentencesWith[first] ?? const <int>{})
            if (ways.any((way) => way.isIn(sentences[number]))) number,
        };
        for (final place in at) {
          counts[place] += found.length / at.length;
        }
        continue;
      }
      for (final way in KoreanSentenceForms.of(word)) {
        final start = way.characters;
        for (
          var i = _firstFrom(written, start);
          i < written.length && written[i].startsWith(start);
          i++
        ) {
          if (way.isIn(written[i])) (wordsOf[written[i]] ??= {}).add(word);
        }
      }
      if (at.any((place) => _isVerb(entries[place]))) {
        for (final form in _shortForms(word)) {
          if (sentencesWith.containsKey(form)) {
            (wordsOf[form] ??= {}).add(word);
          }
        }
      }
    }

    for (final MapEntry(key: form, value: word) in _formsOf.entries) {
      if (places.containsKey(word) && sentencesWith.containsKey(form)) {
        (wordsOf[form] ??= {}).add(word);
      }
    }

    // An entry has at least a half, for one without examples.
    double weight(int place) => examples[place] + 0.5;
    for (final MapEntry(key: form, value: words) in wordsOf.entries) {
      final all = {for (final word in words) ...places[word]!};
      final known = _formsOf[form];
      final others = [
        for (final place in words.contains(known) ? places[known]! : all)
          if (!_names.contains(entries[place].word)) place,
      ];
      var lowest = KrdictRank.unranked;
      for (final place in others) {
        if (entries[place].rank < lowest) lowest = entries[place].rank;
      }
      others.removeWhere((place) => entries[place].rank != lowest);
      final total = others.fold(0.0, (sum, place) => sum + weight(place));
      for (final number in sentencesWith[form]!) {
        final own = ownersOf[number].intersection(all);
        for (final place in own) {
          counts[place]++;
        }
        if (own.isNotEmpty) continue;
        for (final place in others) {
          counts[place] += weight(place) / total;
        }
      }
    }
    return counts;
  }

  /// `가-`, `-들`, `-거든요`, and grammar such as `-게 되다`.
  static bool _isAffix(KrdictEntry entry) =>
      entry.word.startsWith('-') || entry.word.endsWith('-');

  static bool _isVerb(KrdictEntry entry) => entry.tags.any(
    (tag) =>
        tag.startsWith('partOfSpeech:') &&
        (tag.endsWith('동사') || tag.endsWith('형용사')),
  );

  /// Forms of a verb of one syllable that [KoreanSentenceForms] leaves out,
  /// as they are easily other words: 할, 한, 하자 and 하지 of 하다. Here the
  /// words that share a form share its count, and without these, 할 would
  /// all count for the advanced word 할 (a tenth).
  static List<String> _shortForms(String word) {
    if (word.length != 2 || !word.endsWith('다') || word == '이다') {
      return const [];
    }
    final stem = word.substring(0, 1);
    final jamo = HangulSyllable.decompose(stem);
    if (jamo == null) return const [];
    final [initial, medial, tail] = jamo;
    const n = 4, l = 8;
    if (tail != 0 && tail != l) return const [];
    return [
      HangulSyllable.compose(initial, medial, n),
      HangulSyllable.compose(initial, medial, l),
      '$stem자',
      '$stem지',
    ];
  }

  /// The place in [sorted] of the first text not before [text].
  static int _firstFrom(List<String> sorted, String text) {
    var low = 0;
    var high = sorted.length;
    while (low < high) {
      final middle = (low + high) >> 1;
      if (sorted[middle].compareTo(text) < 0) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low;
  }
}

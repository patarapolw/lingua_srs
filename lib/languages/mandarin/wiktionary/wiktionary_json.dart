/// Reads the Mandarin words of English Wiktionary's Chinese entries, as
/// Kaikki has them (https://kaikki.org/dictionary/Chinese/). Plain Dart, for
/// `tool/wiktionary/build.dart`.
library;

import 'dart:convert';

import '../../../services/dictionary/wiktionary/wiktionary_data.dart';
import '../../../services/dictionary/wiktionary/wiktionary_reader.dart';
import '../pinyin.dart';
import 'mandarin_word_use.dart';
import 'wiktionary_names.dart';

/// The Mandarin words, and what Cantonese's (`CantoneseWiktionaryJson`),
/// which are in the same entries, are read alike.
class MandarinWiktionaryJson extends WiktionaryReader {
  @override
  Map<String, String> get partsOfSpeech => WiktionaryNames.partsOfSpeech;

  @override
  List<String> get levels => WiktionaryNames.levels;

  @override
  Iterable<(WiktionaryTagKind, String, String)> usageOf(
    KaikkiSense sense,
  ) sync* {
    for (final name in sense.tags) {
      if (WiktionaryNames.usage[name] case final label?) {
        yield (WiktionaryTagKind.usage, name, label);
      } else if (WiktionaryNames.regions[name] case final label?) {
        yield (WiktionaryTagKind.region, name, label);
      }
    }
  }

  /// How much each word is used, for the order of the file.
  late final MandarinWordUse _use = newWordUse();

  /// What counts the words of its sentences.
  MandarinWordUse newWordUse() => MandarinWordUse();

  /// The words a learner is likely to need first, first, within each level.
  @override
  Iterable<KaikkiWord> inOrder(Iterable<KaikkiWord> words) =>
      _use.inOrder(words);

  /// The system its readings are in, as every entry with one names it.
  String get readingSystem => 'Pinyin';

  @override
  void add(String line) {
    // Most lines are other varieties, or point to another page; skipping
    // them before reading the JSON makes the tool several times as fast.
    if (!line.contains('"zh"') ||
        !line.contains('"$readingSystem"') ||
        !line.contains('"glosses"')) {
      return;
    }
    final json = (jsonDecode(line) as Map).cast<String, Object?>();
    final word = json['word'];
    if (json['lang_code'] != 'zh') return;
    _countSentences(json);
    if (word is! String || !_han.hasMatch(word)) return;
    final (reading, other) = readings(json);
    if (reading.isEmpty) return;
    final entryNames = WiktionaryReader.categories(json);
    final read = [
      for (final sense in WiktionaryReader.maps(json['senses']))
        ?_sense(sense, json),
    ];
    if (read.isEmpty) return;
    final entry = words[(word, reading)] ??= KaikkiWord(word, reading);
    if (entry.otherReading.isEmpty) entry.otherReading = other;
    if (entry.simplified.isEmpty) {
      entry.simplified = WiktionaryReader.maps(json['forms'])
          .where((form) {
            // A phrase's own has no tags.
            final tags = WiktionaryReader.strings(form['tags']).join();
            return tags == 'Simplified-Chinese' || tags.isEmpty;
          })
          .map((form) => '${form['form']}')
          .firstWhere(
            (form) => form != word && _han.hasMatch(form),
            orElse: () => '',
          );
    }
    for (final (sense, names) in read) {
      entry.names.addAll([...names, ...entryNames]);
      entry.senses.add(sense);
      // The raw data has a word's categories on the entry instead.
      sense.subjects.addAll(WiktionaryReader.subjects(entryNames, 'zh'));
    }
  }

  /// Counts the words of the examples of [json], and of its quotations from
  /// today's Chinese: older ones are often Classical Chinese.
  void _countSentences(Map<String, Object?> json) {
    for (final sense in WiktionaryReader.maps(json['senses'])) {
      for (final example in WiktionaryReader.maps(sense['examples'])) {
        final text = '${example['text'] ?? ''}';
        final romanization = '${example['roman'] ?? ''}';
        final year = _year.firstMatch('${example['ref'] ?? ''}')?[1];
        if ((example['type'] == 'example' ||
                year != null && int.parse(year) >= _modern) &&
            isOurExample(
              WiktionaryReader.strings(example['tags']).toSet(),
              text,
              romanization,
            )) {
          _use.addSentence(text, readingOf(romanization));
        }
      }
    }
  }

  /// The year a quotation starts with (`2016 August 18, …`).
  static final _year = RegExp(r'^\s*(\d{4})\b');
  static const _modern = 1950;

  @override
  (WiktionaryHeader, List<WiktionaryEntry>) build({required String date}) {
    _simplifyCharacters();
    return super.build(date: date);
  }

  /// Gives characters their simplified form, which the extract has for words
  /// but not for most characters (馬): what most words with it turn it into
  /// (騎馬, 骑马).
  void _simplifyCharacters() {
    final forms = <int, Map<int, int>>{};
    for (final word in words.values) {
      final from = word.word.runes.toList();
      final to = word.simplified.isEmpty
          ? from
          : word.simplified.runes.toList();
      if (from.length < 2 || from.length != to.length) continue;
      for (final (place, character) in from.indexed) {
        final counts = forms[character] ??= {};
        counts[to[place]] = (counts[to[place]] ?? 0) + 1;
      }
    }
    for (final word in words.values) {
      final [character, ...rest] = word.word.runes.toList();
      if (rest.isNotEmpty || word.simplified.isNotEmpty) continue;
      final counts = forms[character];
      if (counts == null) continue;
      final most = counts.entries.reduce((a, b) => b.value > a.value ? b : a);
      if (most.key != character) {
        word.simplified = String.fromCharCode(most.key);
      }
    }
  }

  static final _han = RegExp(
    r'^[\u3007\u3400-\u4DBF\u4E00-\u9FFF\uF900-\uFAFF\u{20000}-\u{323AF}'
    r'，、；：·！？…]+$',
    unicode: true,
  );

  /// The standard reading ([readingUsed]), and Taiwan's when it is another.
  (String, String) readings(Map<String, Object?> json) {
    var first = '', taiwan = '';
    final standard = <String>[];
    final variants = <String>{};
    for (final sound in WiktionaryReader.maps(json['sounds'])) {
      final tags = {
        ...WiktionaryReader.strings(sound['tags']),
        ...WiktionaryReader.strings(sound['raw_tags']),
      };
      // A character's has its number too: `mǎ (ma³)`.
      final text = '${sound['zh_pron'] ?? ''}'.split(' (').first.trim();
      if (text.isEmpty || !tags.containsAll(const {'Mandarin', 'Pinyin'})) {
        continue;
      }
      if (tags.contains('variant')) variants.add(text);
      if (tags.difference(_readingTags).isNotEmpty) continue;
      if (first.isEmpty) first = text;
      final onlyTaiwan =
          tags.contains('Taiwan') && !tags.contains('Mainland-China');
      if (!onlyTaiwan) {
        standard.add(text);
      } else if (taiwan.isEmpty) {
        taiwan = text;
      }
    }
    if (standard.isEmpty) standard.add(first);
    final used = readingUsed(json, standard, variants: variants);
    // Taiwan's is of the one listed first.
    return (used, used != standard.first || taiwan == used ? '' : taiwan);
  }

  /// Which of [listed], the readings of an entry, it has: the first, unless
  /// its own examples read it as another.
  ///
  /// The page of a character with several etymologies lists all its readings
  /// for each, the literary ones first: 的 *dì*, *dí*, *de*, also for the
  /// particle. There the examples decide, when they have another reading over
  /// twice as often as the first. Elsewhere they can't: a page with one
  /// etymology may have meanings read differently (Cantonese 平 *ping4*, but
  /// *peng4* when it is cheap), and a longer word has its standard reading
  /// first, though people may say it another way (朋友 *péngyǒu*). [variants]
  /// are such other ways to say a character.
  String readingUsed(
    Map<String, Object?> json,
    List<String> listed, {
    Set<String> variants = const {},
  }) {
    final first = listed.first;
    if (listed.length < 2 ||
        json['etymology_number'] == null ||
        '${json['word']}'.runes.length != 1) {
      return first;
    }
    final counts = <String, int>{};
    final seen = <String>{};
    for (final sense in WiktionaryReader.maps(json['senses'])) {
      for (final example in WiktionaryReader.maps(sense['examples'])) {
        final romanization = '${example['roman'] ?? ''}';
        if (!isOurExample(
              WiktionaryReader.strings(example['tags']).toSet(),
              '${example['text'] ?? ''}',
              romanization,
            ) ||
            // It comes in both scripts.
            !seen.add(romanization)) {
          continue;
        }
        final runes = romanization.runes.toList();
        for (final (start, end) in WiktionaryReader.emphasis(
          example,
          runes.length,
          of: 'roman',
        )) {
          final reading = _use.key(
            unchangedReading(String.fromCharCodes(runes, start, end)),
          );
          counts[reading] = (counts[reading] ?? 0) + 1;
        }
      }
    }
    int count(String reading) => counts[_use.key(reading)] ?? 0;
    var used = first;
    for (final reading in listed.skip(1)) {
      if (!variants.contains(reading) &&
          count(reading) > 2 * count(first) &&
          (used == first || count(reading) > count(used))) {
        used = reading;
      }
    }
    return used;
  }

  /// [romanization] as lessons write it, but with the tones a word has on its
  /// own where Wiktionary gives those beside the ones said.
  String unchangedReading(String romanization) => readingOf(romanization);

  /// What a reading of the standard language may be tagged: any other tag
  /// makes it a dialect's (`Sichuanese`), or a way of saying it (`Erhua`).
  static const _readingTags = {
    'Mandarin',
    'Pinyin',
    'Standard',
    'Standard-Chinese',
    'Mainland-China',
    'Taiwan',
    'standard',
    'common',
  };

  /// Whether a meaning with [tags] is one of the language's: not one only
  /// other varieties of Chinese have.
  bool isOurs(Set<String> tags) =>
      !tags.any(WiktionaryNames.otherVarieties.contains) ||
      tags.any(WiktionaryNames.mandarin.contains);

  (KaikkiSense, Set<String>)? _sense(
    Map<String, Object?> json,
    Map<String, Object?> entry,
  ) {
    final glosses = WiktionaryReader.strings(json['glosses']);
    final tags = {
      ...WiktionaryReader.strings(json['tags']),
      ...WiktionaryReader.strings(json['raw_tags']),
    };
    if (glosses.isEmpty || tags.contains('form-of')) return null;
    if (tags.contains('alt-of') && !tags.contains('abbreviation')) return null;
    if (!isOurs(tags)) return null;
    if (json['qualifier'] == 'obsolete on its own in Standard Chinese') {
      tags.add('obsolete');
    }
    final names = WiktionaryReader.categories(json);
    if (names.contains('Mandarin chengyu') ||
        names.contains('Chinese chengyu')) {
      tags.add('chengyu');
    }
    return (
      KaikkiSense(
        pos: '${entry['pos']}',
        gloss: glosses.last,
        context: glosses.take(glosses.length - 1).join(': '),
        labelled: labelledOf(json),
        tags: tags,
        subjects: WiktionaryReader.subjects(names, 'zh'),
        examples: _examples(json),
      ),
      names,
    );
  }

  /// The gloss with its labels, to keep in a word's notes. None for
  /// Mandarin, whose tags say them.
  String labelledOf(Map<String, Object?> json) => '';

  /// Whether the example [text] with [tags], read as [romanization], is in
  /// the language. For Mandarin, only when it is read in pinyin: Wiktionary
  /// has Hokkien, Wu and others among them, not always tagged.
  bool isOurExample(Set<String> tags, String text, String romanization) =>
      tags.difference(const {
        'Traditional-Chinese',
        'Simplified-Chinese',
        'Pinyin',
      }).isEmpty &&
      isPinyin(romanization, text);

  /// Whether every word of [romanization] is pinyin, but for the Latin
  /// letters in [text] too (`Chrome`, the `OK` of `kǎlāOK`).
  static bool isPinyin(String romanization, String text) {
    if (_notPinyin.hasMatch(romanization)) return false;
    final latin = [for (final word in _latin.allMatches(text)) word[0]!];
    bool isWord(String word) =>
        _interjection.hasMatch(word) || Pinyin.syllables(word) != null;
    final words = [
      for (final word in _latin.allMatches(
        romanization
            // Some have the IPA's g.
            .replaceAll('\u0261', 'g')
            .replaceAll(RegExp(r'\([^)]*\)'), ''),
      ))
        if (!latin.contains(word[0])) word[0]!,
    ];
    return words.isNotEmpty &&
        words.every(
          (word) =>
              isWord(word) ||
              isWord(latin.fold(word, (rest, l) => rest.replaceAll(l, ''))),
        );
  }

  /// What pinyin has besides its syllables: 欸 `ế`, 呣 `m̀`, 嗯 `ńg`.
  static final _interjection = RegExp(
    r'^(?:h?[mnńňǹḿ][\u0300-\u030C]?g?|[êếềḗ][\u0300-\u030C]?)$',
    caseSensitive: false,
  );

  /// Tone numbers, and marks of other romanizations: Hokkien's `ⁿ`, `o͘`,
  /// `a̍` and `â` (pinyin has only `ê`).
  static final _notPinyin = RegExp(
    '[0-9⁰¹²³⁴-⁹₀-₉ⁿᴺ\u0358\u030D\u0302ÂÎÔÛâîôûåẤấ]',
  );
  static final _latin = RegExp(r'[\p{Script=Latin}\p{M}]+', unicode: true);

  /// An example's [romanization] as lessons write it.
  String readingOf(String romanization) => romanization;

  /// Traditional and simplified are examples of their own, one after the
  /// other.
  List<WiktionaryExample> _examples(Map<String, Object?> json) {
    final found = <WiktionaryExample>[];
    for (final example in WiktionaryReader.maps(json['examples'])) {
      final tags = WiktionaryReader.strings(example['tags']).toSet();
      final english = example['translation'] ?? example['english'];
      if (example['type'] != 'example' ||
          english is! String ||
          !isOurExample(
            tags,
            '${example['text']}',
            '${example['roman'] ?? ''}',
          )) {
        continue;
      }
      final text = '${example['text']}';
      final places = WiktionaryReader.emphasis(example, text.runes.length);
      if (places.isEmpty) continue;
      final marked = WiktionaryReader.mark(text, places);
      if (tags.contains('Simplified-Chinese') &&
          !tags.contains('Traditional-Chinese') &&
          found.isNotEmpty &&
          found.last.english == english) {
        final last = found.removeLast();
        found.add(
          WiktionaryExample(
            text: last.text,
            simplified: marked == last.text ? '' : marked,
            reading: last.reading,
            english: english,
          ),
        );
        continue;
      }
      if (found.length == WiktionaryReader.maxExamples) break;
      found.add(
        WiktionaryExample(
          text: marked,
          simplified: '',
          reading: readingOf('${example['roman'] ?? ''}'),
          english: english,
        ),
      );
    }
    return found;
  }
}

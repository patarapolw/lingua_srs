/// Reads the Mandarin words of English Wiktionary's Chinese entries, as
/// wiktextract extracts them and Kaikki publishes them
/// (https://kaikki.org/dictionary/Chinese/), a JSON object a line. Plain
/// Dart, for `tool/wiktionary/build.dart`.
library;

import 'dart:convert';

import 'wiktionary_data.dart';
import 'wiktionary_names.dart';

/// Give it every line with [add], then [build].
class WiktionaryJson {
  /// The most examples kept for a sense, as for krdict.
  static const maxExamples = 3;

  /// The fewest words a subject has to be a tag: a lesson's worth. Most of
  /// Wiktionary's 7,900 categories have fewer.
  static const minSubjectWords = 20;

  final _words = <(String, String), _Word>{};

  void add(String line) {
    // Most lines are other varieties, or point to another page; skipping
    // them before reading the JSON makes the tool several times as fast.
    if (!line.contains('"zh"') ||
        !line.contains('"Pinyin"') ||
        !line.contains('"glosses"')) {
      return;
    }
    final json = (jsonDecode(line) as Map).cast<String, Object?>();
    final word = json['word'];
    if (json['lang_code'] != 'zh' || word is! String || !_han.hasMatch(word)) {
      return;
    }
    final (pinyin, taiwan) = _pinyin(json);
    if (pinyin.isEmpty) return;
    final entryNames = _categories(json);
    final read = [
      for (final sense in _maps(json['senses'])) ?_sense(sense, json['pos']),
    ];
    if (read.isEmpty) return;
    final entry = _words[(word, pinyin)] ??= _Word(word, pinyin);
    if (entry.taiwan.isEmpty) entry.taiwan = taiwan;
    if (entry.simplified.isEmpty) {
      entry.simplified = _maps(json['forms'])
          .where((form) {
            // A phrase's own has no tags.
            final tags = _strings(form['tags']).join();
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
      sense.subjects.addAll(_subjects(entryNames));
    }
  }

  (WiktionaryHeader, List<WiktionaryEntry>) build({required String date}) {
    _simplifyCharacters();
    final sizes = <String, int>{};
    for (final word in _words.values) {
      for (final subject in {for (final s in word.senses) ...s.subjects}) {
        sizes[subject] = (sizes[subject] ?? 0) + 1;
      }
    }
    const example = WiktionaryTag.withExample;
    final tags = <String, WiktionaryTag>{example.code: example};
    String tag(WiktionaryTagKind kind, String name, String label) {
      final code = '${kind.name}:$name';
      tags[code] ??= WiktionaryTag(code: code, kind: kind, label: label);
      return code;
    }

    final entries = [
      for (final word in _words.values)
        () {
          final level = WiktionaryNames.levels.indexWhere(word.names.contains);
          return WiktionaryEntry(
            traditional: word.traditional,
            simplified: word.simplified,
            pinyin: word.pinyin,
            taiwanPinyin: word.taiwan,
            rank: level >= 0
                ? level
                : word.senses.any((sense) => sense.examples.isNotEmpty)
                ? WiktionaryRank.withExample
                : WiktionaryRank.others,
            senses: [
              for (final sense in word.senses)
                WiktionarySense(
                  tags: [
                    if (level >= 0)
                      tag(
                        WiktionaryTagKind.level,
                        WiktionaryNames.levels[level],
                        WiktionaryNames.levels[level],
                      ),
                    if (sense.examples.isNotEmpty) example.code,
                    if (WiktionaryNames.partsOfSpeech[sense.pos]
                        case final label?)
                      tag(WiktionaryTagKind.partOfSpeech, sense.pos, label),
                    for (final name in sense.tags)
                      if (WiktionaryNames.usage[name] case final label?)
                        tag(WiktionaryTagKind.usage, name, label)
                      else if (WiktionaryNames.regions[name] case final label?)
                        tag(WiktionaryTagKind.region, name, label),
                    for (final subject in sense.subjects)
                      if (sizes[subject]! >= minSubjectWords)
                        tag(WiktionaryTagKind.subject, subject, subject),
                  ],
                  gloss: sense.gloss,
                  context: sense.context,
                  examples: sense.examples,
                ),
            ],
          );
        }(),
    ];
    return (
      WiktionaryHeader(
        date: date,
        entries: entries.length,
        tags: [...tags.values],
      ),
      entries,
    );
  }

  /// Gives characters their simplified form, which the extract has for words
  /// but not for most characters (馬): what most words with it turn it into
  /// (騎馬, 骑马).
  void _simplifyCharacters() {
    final forms = <int, Map<int, int>>{};
    for (final word in _words.values) {
      final from = word.traditional.runes.toList();
      final to = word.simplified.isEmpty
          ? from
          : word.simplified.runes.toList();
      if (from.length < 2 || from.length != to.length) continue;
      for (final (place, character) in from.indexed) {
        final counts = forms[character] ??= {};
        counts[to[place]] = (counts[to[place]] ?? 0) + 1;
      }
    }
    for (final word in _words.values) {
      final [character, ...rest] = word.traditional.runes.toList();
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

  /// The standard reading, and Taiwan's when it is another.
  static (String, String) _pinyin(Map<String, Object?> json) {
    var first = '', standard = '', taiwan = '';
    for (final sound in _maps(json['sounds'])) {
      final tags = {..._strings(sound['tags']), ..._strings(sound['raw_tags'])};
      // A character's has its number too: `mǎ (ma³)`.
      final text = '${sound['zh_pron'] ?? ''}'.split(' (').first.trim();
      if (text.isEmpty ||
          !tags.containsAll(const {'Mandarin', 'Pinyin'}) ||
          tags.difference(_readingTags).isNotEmpty) {
        continue;
      }
      if (first.isEmpty) first = text;
      final onlyTaiwan =
          tags.contains('Taiwan') && !tags.contains('Mainland-China');
      if (onlyTaiwan) {
        if (taiwan.isEmpty) taiwan = text;
      } else if (standard.isEmpty) {
        standard = text;
      }
    }
    if (standard.isEmpty) standard = first;
    return (standard, taiwan == standard ? '' : taiwan);
  }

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

  static (_Sense, Set<String>)? _sense(Map<String, Object?> json, Object? pos) {
    final glosses = _strings(json['glosses']);
    final tags = {..._strings(json['tags']), ..._strings(json['raw_tags'])};
    if (glosses.isEmpty || tags.contains('form-of')) return null;
    if (tags.contains('alt-of') && !tags.contains('abbreviation')) return null;
    // A meaning only other varieties of Chinese have.
    if (tags.any(WiktionaryNames.otherVarieties.contains) &&
        !tags.any(WiktionaryNames.mandarin.contains)) {
      return null;
    }
    if (json['qualifier'] == 'obsolete on its own in Standard Chinese') {
      tags.add('obsolete');
    }
    final names = _categories(json);
    if (names.contains('Mandarin chengyu') ||
        names.contains('Chinese chengyu')) {
      tags.add('chengyu');
    }
    return (
      _Sense(
        pos: '$pos',
        gloss: glosses.last,
        context: glosses.take(glosses.length - 1).join(': '),
        tags: tags,
        subjects: _subjects(names),
        examples: _examples(json),
      ),
      names,
    );
  }

  /// Traditional and simplified are examples of their own, one after the
  /// other.
  static List<WiktionaryExample> _examples(Map<String, Object?> json) {
    final found = <WiktionaryExample>[];
    for (final example in _maps(json['examples'])) {
      final tags = _strings(example['tags']).toSet();
      final english = example['translation'] ?? example['english'];
      if (example['type'] != 'example' ||
          english is! String ||
          // Another variety's romanisation (`⁶la-shi`), though not tagged.
          _toneNumber.hasMatch('${example['roman'] ?? ''}') ||
          tags.difference(const {
            'Traditional-Chinese',
            'Simplified-Chinese',
            'Pinyin',
          }).isNotEmpty) {
        continue;
      }
      final text = _marked(example);
      if (text == null) continue;
      if (tags.contains('Simplified-Chinese') &&
          !tags.contains('Traditional-Chinese') &&
          found.isNotEmpty &&
          found.last.english == english) {
        final last = found.removeLast();
        found.add(
          WiktionaryExample(
            traditional: last.traditional,
            simplified: text == last.traditional ? '' : text,
            pinyin: last.pinyin,
            english: english,
          ),
        );
        continue;
      }
      if (found.length == maxExamples) break;
      found.add(
        WiktionaryExample(
          traditional: text,
          simplified: '',
          pinyin: '${example['roman'] ?? ''}',
          english: english,
        ),
      );
    }
    return found;
  }

  static final _toneNumber = RegExp('[0-9⁰¹²³⁴-⁹₀-₉]');

  /// The sentence with the word in `**`, or null when Wiktionary doesn't
  /// say where it is. Its offsets count characters, not UTF-16 units.
  static String? _marked(Map<String, Object?> example) {
    final offsets = example['bold_text_offsets'];
    if (offsets is! List || offsets.isEmpty) return null;
    final runes = '${example['text']}'.runes.toList();
    final marked = StringBuffer();
    var from = 0;
    for (final offset in offsets) {
      if (offset case [final int start, final int end]
          when start >= from && end > start && end <= runes.length) {
        marked
          ..write(String.fromCharCodes(runes, from, start))
          ..write('**${String.fromCharCodes(runes, start, end)}**');
        from = end;
      }
    }
    marked.write(String.fromCharCodes(runes, from));
    return from == 0 ? null : marked.toString();
  }

  /// The names of [json]'s categories. Kaikki's file of one language has
  /// objects with the name as `orig`, its raw data only the names.
  static Set<String> _categories(Map<String, Object?> json) => {
    if (json['categories'] case final List<Object?> categories)
      for (final category in categories)
        if (category case final String name)
          name
        else if (category case {'name': final String name})
          '${category['orig'] ?? name}',
  };

  /// Those about a subject, which Wiktionary marks with the language.
  static Set<String> _subjects(Set<String> names) => {
    for (final name in names)
      if (name.startsWith('zh:')) name.substring(3),
  };

  static Iterable<Map<String, Object?>> _maps(Object? json) => json is List
      ? json.whereType<Map<Object?, Object?>>().map((m) => m.cast())
      : const [];

  static List<String> _strings(Object? json) =>
      json is List ? json.whereType<String>().toList() : const [];
}

class _Word {
  final String traditional;
  final String pinyin;
  String simplified = '';
  String taiwan = '';
  final names = <String>{};
  final senses = <_Sense>[];

  _Word(this.traditional, this.pinyin);
}

class _Sense {
  final String pos;
  final String gloss;
  final String context;
  final Set<String> tags;
  final Set<String> subjects;
  final List<WiktionaryExample> examples;

  _Sense({
    required this.pos,
    required this.gloss,
    required this.context,
    required this.tags,
    required this.subjects,
    required this.examples,
  });
}

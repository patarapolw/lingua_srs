/// Makes lesson files of the Mandarin words of Wiktionary that have the
/// tags picked.
library;

import 'dart:convert';
import 'dart:math';

import '../../../models/lesson.dart';
import '../../../models/vocab_item.dart';
import '../../../models/vocab_merge_record.dart';
import '../../../services/dictionary/dictionary_platform.dart';
import '../../../services/dictionary/word_fill.dart';
import '../../../services/lesson/dictionary_lessons.dart';
import '../../../services/lesson/import_duplicates.dart';
import '../../language_support.dart';
import '../mandarin_support.dart';
import '../pinyin.dart';
import 'wiktionary_data.dart';
import 'wiktionary_index.dart';

/// A word, in the meaning that has the tags picked.
typedef WiktionaryWord = (WiktionaryEntry, WiktionarySense);

abstract final class WiktionaryLessons {
  /// The folder the lessons' folders go in, one per choice of tags, and the
  /// dictionary's name on its page.
  static const folder = 'Wiktionary';

  /// The first [limit] of [entries] that aren't [saved] yet, each with the
  /// sense that has the tags [codes]: not a word added from Wiktionary
  /// before, and none that an import would call a duplicate
  /// ([ImportDuplicates]). [language] is the lessons' (`zh-tw`).
  static List<WiktionaryWord> newWords(
    List<WiktionaryEntry> entries, {
    required String language,
    required Set<String> codes,
    required List<WiktionaryTag> tags,
    required List<VocabGroup> saved,
    required int limit,
  }) {
    final words = <String, WiktionaryWord>{
      for (final entry in entries)
        if (WiktionaryIndex.senseOf(entry, codes, tags) case final sense?)
          wordId(entry, sense, language): (entry, sense),
    };
    final savedIds = {for (final group in saved) group.id};
    final duplicates = {
      for (final pair in ImportDuplicates.find(
        saved: saved,
        incoming: [
          for (final MapEntry(key: id, value: (entry, sense)) in words.entries)
            if (!savedIds.contains(id)) group(entry, sense, language),
        ],
        language: language,
        meaningLanguage: {for (final id in words.keys) id: 'en'},
      ))
        if (savedIds.contains(pair.other.id)) pair.incoming.id,
    };
    return [
      for (final MapEntry(key: id, value: word) in words.entries)
        if (!savedIds.contains(id) && !duplicates.contains(id)) word,
    ].take(limit).toList();
  }

  /// [newWords] off the UI: comparing thousands of words with a big library
  /// takes seconds on a phone.
  static Future<List<WiktionaryWord>> newWordsInBackground(
    List<WiktionaryEntry> entries, {
    required String language,
    required Set<String> codes,
    required List<WiktionaryTag> tags,
    required List<VocabGroup> saved,
    required int limit,
  }) => inBackground(
    () async => newWords(
      entries,
      language: language,
      codes: codes,
      tags: tags,
      saved: saved,
      limit: limit,
    ),
  );

  /// Lessons of [perLesson] words each, in order, one for each of [numbers]
  /// (`DictionaryLessons.freeNumbers`) in the folder [path]; words past the
  /// last are left out. Never over `DictionaryLessons.maxLessons` lessons
  /// or `DictionaryLessons.partSize` words in one.
  static List<GeneratedLesson> write(
    List<WiktionaryWord> words, {
    required String language,
    required List<String> path,
    required List<int> numbers,
    required int perLesson,
    required List<WiktionaryTag> tags,
  }) {
    final labels = {for (final tag in tags) tag.code: tag.label};
    final size = min(perLesson, DictionaryLessons.partSize);
    return [
      for (final (place, number)
          in numbers.take(DictionaryLessons.maxLessons).indexed)
        if (place * size < words.length)
          () {
            final title = 'Lesson $number';
            final vocabulary = <String, List<Map<String, Object>>>{};
            for (final (entry, sense) in words.skip(place * size).take(size)) {
              (vocabulary[section(sense)] ??= []).add(
                _yaml(entry, sense, language, labels),
              );
            }
            final frontMatter = const JsonEncoder.withIndent('  ').convert({
              'unit': joinHierarchyPath(path),
              'title': title,
              'target': _tag(language),
              'meaning': 'en',
              'vocabulary': vocabulary,
            });
            return GeneratedLesson(
              path: [...path, title],
              contents: '---\n$frontMatter\n---\n',
            );
          }(),
    ];
  }

  /// [language] as a language tag is written: `zh-TW`.
  static String _tag(String language) {
    final [code, ...region] = language.split('-');
    return [code, for (final part in region) part.toUpperCase()].join('-');
  }

  /// A word's id: Wiktionary numbers nothing, so it is the word, its reading
  /// and which of its senses it is. With the language, as the Mainland's and
  /// Taiwan's lessons are studied apart.
  static String wordId(
    WiktionaryEntry entry,
    WiktionarySense sense,
    String language,
  ) => [
    'wiktionary',
    language,
    entry.traditional,
    entry.pinyin.replaceAll(' ', '_'),
    entry.senses.indexOf(sense) + 1,
  ].join('-');

  /// The word as the duplicate check compares it.
  static VocabGroup group(
    WiktionaryEntry entry,
    WiktionarySense sense,
    String language,
  ) {
    final id = wordId(entry, sense, language);
    final traditional = MandarinSupport.isTraditional(language);
    final simplified = _simplified(entry);
    return VocabGroup(
      id: id,
      entry: VocabItem(
        id: id,
        targetWord: traditional ? entry.traditional : simplified,
        reading: _pinyin(entry, language),
        simplified: simplified,
        traditional: entry.traditional,
        translation: _meaning(sense),
        pos: section(sense),
      ),
      reviews: 0,
      language: language,
    );
  }

  /// What [entries] have for [word], a word a lesson in [language] lists
  /// alone, in either script, the likeliest meaning first. Of a character's
  /// readings, the one with the most meanings comes first: Wiktionary has no
  /// frequencies, and its levels can be on the rarer one (好 *hào*). Of a
  /// longer word's, the one with a level does (东西 *dōngxi*). Pinyin
  /// the lesson gives has to be the word's, but for its tones when no
  /// reading has the same (*xuésheng* for *xuéshēng*).
  static List<WordFill> fills(
    WordToFill word,
    List<WiktionaryEntry> entries,
    String language,
    List<WiktionaryTag> tags,
  ) {
    final labels = {for (final tag in tags) tag.code: tag.label};
    var read = [
      for (final entry in entries)
        if (word.word == entry.traditional || word.word == _simplified(entry))
          entry,
    ];
    if (word.reading.isNotEmpty) {
      List<WiktionaryEntry> matching(String Function(String pinyin) plain) => [
        for (final entry in read)
          if ({
            plain(entry.pinyin),
            plain(entry.taiwanPinyin),
          }.contains(plain(word.reading)))
            entry,
      ];
      final exact = matching(
        (pinyin) =>
            LanguageSupport.of('zh')
                .normalizeReading(Pinyin.toToneMarks(pinyin)),
      );
      read = exact.isNotEmpty ? exact : matching(Pinyin.toneless);
    }
    // Two traditional words can share a simplified form (后 for 後 and 后):
    // the one the lesson names, when it does.
    final traditional = word.forms['traditional'] ?? '';
    if (read.any((entry) => entry.traditional == traditional)) {
      read.removeWhere((entry) => entry.traditional != traditional);
    }
    return DictionaryLessons.inOrder([
      for (final entry in read)
        for (final (place, sense) in entry.senses.indexed)
          (
            (place > 0 ? 10000 : 0) +
                (word.word.runes.length > 1 ? entry.rank * 1000 : 0) -
                min(entry.senses.length, 999),
            WordFill(
              entry: _yaml(entry, sense, language, labels)
                ..remove('target')
                ..remove('simplified')
                ..remove('traditional')
                ..addAll({
                  if (word.word != entry.traditional)
                    'traditional': entry.traditional
                  else if (word.word != _simplified(entry))
                    'simplified': _simplified(entry),
                }),
              section: section(sense),
            ),
          ),
    ]);
  }

  static String _simplified(WiktionaryEntry entry) =>
      entry.simplified.isEmpty ? entry.traditional : entry.simplified;

  static String _pinyin(WiktionaryEntry entry, String language) =>
      language == 'zh-tw' && entry.taiwanPinyin.isNotEmpty
      ? entry.taiwanPinyin
      : entry.pinyin;

  static const _classifier = ' (Classifier: ';

  /// The gloss without its measure words, which go in the notes.
  static String _gloss(WiktionarySense sense) {
    final at = sense.gloss.indexOf(_classifier);
    return at > 0 && sense.gloss.endsWith(')')
        ? sense.gloss.substring(0, at)
        : sense.gloss;
  }

  static String _measureWords(WiktionarySense sense) {
    final gloss = _gloss(sense);
    return gloss.length == sense.gloss.length
        ? ''
        : 'Measure word: ${sense.gloss.substring(gloss.length + _classifier.length, sense.gloss.length - 1)}';
  }

  /// Short, as every dictionary's: the rest go in the notes ([_yaml]).
  static String _meaning(WiktionarySense sense) =>
      DictionaryLessons.shortMeaning(_parts(_gloss(sense)));

  /// The meanings in [gloss], which has a `; ` between them, and sometimes
  /// inside brackets too.
  static List<String> _parts(String gloss) {
    final parts = <String>[];
    var depth = 0;
    var from = 0;
    for (var at = 0; at < gloss.length; at++) {
      if (gloss[at] == '(') depth++;
      if (gloss[at] == ')') depth--;
      if (depth <= 0 && gloss.startsWith('; ', at)) {
        parts.add(gloss.substring(from, at));
        from = at + 2;
      }
    }
    return [...parts, gloss.substring(from)];
  }

  /// The word's page, which names its authors, as the licence asks.
  static String url(WiktionaryEntry entry) =>
      'https://en.wiktionary.org/wiki/'
      '${Uri.encodeComponent(entry.traditional)}#Chinese';

  static const licence = 'CC BY-SA 4.0';

  static Map<String, Object> _yaml(
    WiktionaryEntry entry,
    WiktionarySense sense,
    String language,
    Map<String, String> labels,
  ) {
    final traditional = MandarinSupport.isTraditional(language);
    final simplified = _simplified(entry);
    final meaning = _meaning(sense);
    final described = [
      for (final tag in sense.tags)
        if (tag != WiktionaryTag.withExample.code) labels[tag] ?? tag,
    ];
    final source = '[Wiktionary](${url(entry)}), $licence';
    return {
      'id': wordId(entry, sense, language),
      'target': traditional ? entry.traditional : simplified,
      'pinyin': _pinyin(entry, language),
      if (simplified != entry.traditional)
        if (traditional)
          'simplified': simplified
        else
          'traditional': entry.traditional,
      'meaning': meaning,
      // Names the source on each word, also in a lesson that is exported.
      'notes': [
        [source, if (described.isNotEmpty) described.join('; ')].join(': '),
        // The whole meaning, when the card's was cut short.
        if (meaning != _gloss(sense)) _gloss(sense),
        if (sense.context.isNotEmpty) 'Under: ${sense.context}',
        _measureWords(sense),
      ].where((paragraph) => paragraph.isNotEmpty).join('\n\n'),
      if (sense.examples.isNotEmpty)
        'examples': [
          for (final example in sense.examples)
            {
              'target': traditional || example.simplified.isEmpty
                  ? example.traditional
                  : example.simplified,
              'meaning': example.english,
              'notes': [
                if (example.pinyin.isNotEmpty) example.pinyin,
                source,
              ].join('\n\n'),
            },
        ],
    };
  }

  /// The lesson section a word goes in, by its part of speech. Wiktionary
  /// gives most single characters none.
  static String section(WiktionarySense sense) {
    // Wiktionary calls most chengyu phrases.
    if (sense.tags.contains('usage:chengyu')) return 'idioms';
    for (final tag in sense.tags) {
      if (_sections[tag] case final section?) return section;
    }
    return DictionaryLessons.fallbackSection;
  }

  static const _sections = {
    'partOfSpeech:noun': 'nouns',
    'partOfSpeech:name': 'names',
    'partOfSpeech:verb': 'verbs',
    'partOfSpeech:adj': 'adjectives',
    'partOfSpeech:adv': 'adverbs',
    'partOfSpeech:phrase': 'expressions',
    'partOfSpeech:proverb': 'proverbs',
    'partOfSpeech:intj': 'interjections',
    'partOfSpeech:pron': 'pronouns',
    'partOfSpeech:conj': 'conjunctions',
    'partOfSpeech:classifier': 'counters',
    'partOfSpeech:num': 'numerals',
    'partOfSpeech:prep': 'prepositions',
    'partOfSpeech:postp': 'postpositions',
    'partOfSpeech:particle': 'particles',
    'partOfSpeech:suffix': 'affixes',
    'partOfSpeech:prefix': 'affixes',
    'partOfSpeech:det': 'determiners',
  };
}

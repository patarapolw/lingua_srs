/// Makes lesson files of the words of Wiktionary that have the tags picked.
library;

import 'dart:convert';
import 'dart:math';

import '../../../languages/language_support.dart';
import '../../../models/lesson.dart';
import '../../../models/vocab_item.dart';
import '../../../models/vocab_merge_record.dart';
import '../../../widgets/language_selector.dart';
import '../../lesson/dictionary_lessons.dart';
import '../../lesson/import_duplicates.dart';
import '../dictionary_note.dart';
import '../dictionary_platform.dart';
import '../word_fill.dart';

import 'wiktionary_data.dart';
import 'wiktionary_index.dart';
import 'wiktionary_language.dart';

/// A word, in the meaning that has the tags picked.
typedef WiktionaryWord = (WiktionaryEntry, WiktionarySense);

/// The lessons of [language] (`zh-tw`), the words of [source]. A language
/// with characters or readings to choose from has a subclass.
class WiktionaryLessons {
  final WiktionaryLanguage source;
  final String language;

  const WiktionaryLessons(this.source, this.language);

  /// Whether the lessons are in simplified characters, with the traditional
  /// ones beside them, rather than the other way round. Only for Chinese.
  bool get simplified => false;

  /// The reading the lessons give [entry].
  String readingOf(WiktionaryEntry entry) => entry.reading;

  /// The dictionary's name on its page.
  static const name = 'Wiktionary';

  /// The block of a word's notes with what Wiktionary says.
  static const note = DictionaryNote('wiktionary', name);

  /// The folder the lessons' folders go in, one per choice of tags: the
  /// language's own (`Wiktionary Spanish`).
  String get folder => '$name ${LanguageSelector.nameOf(language)}';

  /// The first [limit] of [entries] that aren't [saved] yet, each with the
  /// sense that has the tags [codes]: not a word added from Wiktionary
  /// before, and none that an import would call a duplicate
  /// ([ImportDuplicates]).
  List<WiktionaryWord> newWords(
    List<WiktionaryEntry> entries, {
    required Set<String> codes,
    required List<WiktionaryTag> tags,
    required List<VocabGroup> saved,
    required int limit,
  }) {
    final words = <String, WiktionaryWord>{
      for (final entry in entries)
        if (WiktionaryIndex.senseOf(entry, codes, tags) case final sense?)
          wordId(entry, sense): (entry, sense),
    };
    final savedIds = {for (final group in saved) group.id};
    final duplicates = {
      for (final pair in ImportDuplicates.find(
        saved: saved,
        incoming: [
          for (final MapEntry(key: id, value: (entry, sense)) in words.entries)
            if (!savedIds.contains(id)) group(entry, sense),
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
  Future<List<WiktionaryWord>> newWordsInBackground(
    List<WiktionaryEntry> entries, {
    required Set<String> codes,
    required List<WiktionaryTag> tags,
    required List<VocabGroup> saved,
    required int limit,
  }) => inBackground(
    () async =>
        newWords(entries, codes: codes, tags: tags, saved: saved, limit: limit),
  );

  /// Lessons of [perLesson] words each, in order, in the folder [path], their
  /// names counting from [first] (`DictionaryLessons.split`).
  List<GeneratedLesson> write(
    List<WiktionaryWord> words, {
    required List<String> path,
    required int first,
    required int perLesson,
    required List<WiktionaryTag> tags,
  }) {
    final labels = {for (final tag in tags) tag.code: tag.label};
    return [
      for (final (title, part) in DictionaryLessons.split(
        words,
        first: first,
        perLesson: perLesson,
      ))
        () {
          final vocabulary = <String, List<Map<String, Object>>>{};
          for (final (entry, sense) in part) {
            (vocabulary[section(sense)] ??= []).add(
              _yaml(entry, sense, labels),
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
  String wordId(WiktionaryEntry entry, WiktionarySense sense) => [
    'wiktionary',
    language,
    entry.word.replaceAll(' ', '_'),
    if (entry.reading.isNotEmpty) entry.reading.replaceAll(' ', '_'),
    entry.senses.indexOf(sense) + 1,
  ].join('-');

  /// The word as the duplicate check compares it.
  VocabGroup group(WiktionaryEntry entry, WiktionarySense sense) {
    final id = wordId(entry, sense);
    return VocabGroup(
      id: id,
      entry: VocabItem(
        id: id,
        targetWord: wordOf(entry),
        reading: readingOf(entry),
        simplified: entry.simplified,
        traditional: entry.simplified.isEmpty ? '' : entry.word,
        translation: _meaning(sense),
        pos: section(sense),
      ),
      reviews: 0,
      language: language,
    );
  }

  /// What [entries] have for [word], a word a lesson lists alone, in
  /// either script for Chinese, the likeliest meaning first. Of a character's
  /// readings, the one with the most meanings comes first: Wiktionary has no
  /// frequencies, and its levels can be on the rarer one (好 *hào*). Of a
  /// longer word's, the one with the most example sentences does (东西
  /// *dōngxi*, 告诉 *gàosu*), then the one with a level. A
  /// reading the lesson gives has to be the word's ([readingKeys]).
  List<WordFill> fills(
    WordToFill word,
    List<WiktionaryEntry> entries,
    List<WiktionaryTag> tags,
  ) {
    final labels = {for (final tag in tags) tag.code: tag.label};
    var read = [
      for (final entry in entries)
        if (word.word == entry.word || word.word == entry.simplified) entry,
    ];
    if (word.reading.isNotEmpty) {
      final all = read;
      read = const [];
      for (final keyOf in readingKeys) {
        if (read.isNotEmpty) break;
        read = [
          for (final entry in all)
            if ({
              keyOf(entry.reading),
              keyOf(entry.otherReading),
            }.contains(keyOf(word.reading)))
              entry,
        ];
      }
    }
    // Two traditional words can share a simplified form (后 for 後 and 后):
    // the one the lesson names, when it does.
    final traditional = word.forms['traditional'] ?? '';
    if (read.any((entry) => entry.word == traditional)) {
      read = [
        for (final entry in read)
          if (entry.word == traditional) entry,
      ];
    }
    return DictionaryLessons.inOrder([
      for (final entry in read)
        for (final (place, sense) in entry.senses.indexed)
          (
            (place > 0 ? 10000000 : 0) +
                (word.word.runes.length > 1
                    ? entry.rank * 1000 - min(_examples(entry), 99) * 10000
                    : 0) -
                min(entry.senses.length, 999),
            WordFill(
              entry: _yaml(entry, sense, labels)
                ..remove('target')
                ..remove('simplified')
                ..remove('traditional')
                ..addAll({
                  if (entry.simplified.isNotEmpty)
                    if (word.word == entry.word)
                      'simplified': entry.simplified
                    else
                      'traditional': entry.word,
                }),
              section: section(sense),
            ),
          ),
    ]);
  }

  static int _examples(WiktionaryEntry entry) =>
      entry.senses.fold(0, (sum, sense) => sum + sense.examples.length);

  /// How a reading a lesson gives is compared with a word's, the strictest
  /// first; each later one is for when none was the same.
  List<String Function(String reading)> get readingKeys => [
    LanguageSupport.of(language).normalizeReading,
  ];

  /// [entry] as the lessons write it.
  String wordOf(WiktionaryEntry entry) =>
      simplified && entry.simplified.isNotEmpty ? entry.simplified : entry.word;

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
        : sense.gloss.substring(
            gloss.length + _classifier.length,
            sense.gloss.length - 1,
          );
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
  String url(WiktionaryEntry entry) =>
      'https://en.wiktionary.org/wiki/'
      '${Uri.encodeComponent(entry.word.replaceAll(' ', '_'))}'
      '#${source.section}';

  static const licence = 'CC BY-SA 4.0';

  Map<String, Object> _yaml(
    WiktionaryEntry entry,
    WiktionarySense sense,
    Map<String, String> labels,
  ) {
    final reading = readingOf(entry);
    final meaning = _meaning(sense);
    final described = [
      for (final tag in sense.tags)
        if (tag != WiktionaryTag.withExample.code) labels[tag] ?? tag,
    ];
    return {
      'id': wordId(entry, sense),
      'target': wordOf(entry),
      if (reading.isNotEmpty) LanguageSupport.of(language).readingKey: reading,
      if (entry.simplified.isNotEmpty)
        if (simplified)
          'traditional': entry.word
        else
          'simplified': entry.simplified,
      'meaning': meaning,
      // Names the source on each word, also in a lesson that is exported.
      'notes': note.write(wordOf(entry), [
        (DictionaryNote.tags, described.join('; ')),
        // The whole meaning, when it has labels or the card's was cut short.
        if (sense.labelled.isNotEmpty)
          (DictionaryNote.meaning, sense.labelled)
        else if (meaning != _gloss(sense))
          (DictionaryNote.meaning, _gloss(sense)),
        (DictionaryNote.under, sense.context),
        (DictionaryNote.grammar, sense.grammar),
        (DictionaryNote.ipa, sense.sound),
        // A cloze card would have nothing to blank.
        for (final example in sense.examples)
          if (!_isMarked(example)) ...[
            (DictionaryNote.example, _text(example)),
            (DictionaryNote.exampleReading, example.reading),
            (DictionaryNote.exampleMeaning, example.english),
          ],
        (DictionaryNote.measureWord, _measureWords(sense)),
        (DictionaryNote.source, url(entry)),
        (DictionaryNote.license, licence),
      ]),
      if (sense.examples.any(_isMarked))
        'examples': [
          for (final example in sense.examples.where(_isMarked))
            {
              'target': _text(example),
              'meaning': DictionaryLessons.exampleMeaning(
                example.english,
                meaning,
                section: section(sense),
              ),
              'notes': [
                if (example.reading.isNotEmpty) example.reading,
                '[$name](${url(entry)}), $licence',
              ].join('\n\n'),
            },
        ],
    };
  }

  /// [example] in the characters the lessons are in.
  String _text(WiktionaryExample example) =>
      simplified && example.simplified.isNotEmpty
      ? example.simplified
      : example.text;

  static bool _isMarked(WiktionaryExample example) =>
      example.text.contains('**');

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
    'partOfSpeech:article': 'articles',
    'partOfSpeech:contraction': 'contractions',
    'partOfSpeech:prep_phrase': 'expressions',
  };
}

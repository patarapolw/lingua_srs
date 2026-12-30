/// Makes lesson files of the words of JMdict that have the tags picked.
library;

import 'dart:convert';

import '../../../models/lesson.dart';
import '../../../models/vocab_item.dart';
import '../../../models/vocab_merge_record.dart';
import '../../../services/dictionary/dictionary_note.dart';
import '../../../services/dictionary/dictionary_platform.dart';
import '../../../services/dictionary/word_fill.dart';
import '../../../services/lesson/dictionary_lessons.dart';
import '../../../services/lesson/import_duplicates.dart';
import '../../language_support.dart';
import 'jmdict_data.dart';
import 'jmdict_index.dart';

abstract final class JmdictLessons {
  /// The folder the lessons' folders go in, one per choice of tags.
  static const folder = 'JMdict';

  /// The block of a word's notes with what JMdict says.
  static const note = DictionaryNote('jmdict', folder);

  /// The folder of the lessons of [tags]: *JMdict*, then *food, cooking +
  /// noun (common)* ([DictionaryLessons.folderPath]).
  static List<String> folderPath(Iterable<JmdictTag> tags) =>
      DictionaryLessons.folderPath(folder, tags);

  /// The most lessons a folder of tags holds, and words a lesson: hard
  /// limits, whatever the page asks for.
  static const maxLessons = DictionaryLessons.maxLessons;
  static const maxWords = DictionaryLessons.partSize;

  /// The first [limit] of [entries] that aren't [saved] yet, each with the
  /// sense that has the tags [codes]: not a word added from JMdict before,
  /// and none that an import would call a duplicate ([ImportDuplicates]).
  static List<(JmdictEntry, JmdictSense)> newWords(
    List<JmdictEntry> entries, {
    required Set<String> codes,
    required List<JmdictTag> tags,
    required List<VocabGroup> saved,
    required int limit,
  }) {
    final words = {
      for (final entry in entries)
        if (JmdictIndex.senseOf(entry, codes, tags) case final sense?)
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
        language: 'ja',
        meaningLanguage: {for (final id in words.keys) id: 'en'},
      ))
        if (savedIds.contains(pair.other.id)) pair.incoming.id,
    };
    return [
      for (final MapEntry(key: id, value: word) in words.entries)
        if (!savedIds.contains(id) && !duplicates.contains(id)) word,
    ].take(limit).toList();
  }

  /// [newWords] off the UI: comparing 20,000 words with a big library takes
  /// seconds on a phone.
  static Future<List<(JmdictEntry, JmdictSense)>> newWordsInBackground(
    List<JmdictEntry> entries, {
    required Set<String> codes,
    required List<JmdictTag> tags,
    required List<VocabGroup> saved,
    required int limit,
  }) => inBackground(
    () async =>
        newWords(entries, codes: codes, tags: tags, saved: saved, limit: limit),
  );

  /// Lessons of [perLesson] words each, in order, in the folder [path], their
  /// names counting from [first] (`DictionaryLessons.split`).
  static List<GeneratedLesson> write(
    List<(JmdictEntry, JmdictSense)> words, {
    required List<String> path,
    required int first,
    required int perLesson,
    required List<JmdictTag> tags,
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
            'target': 'ja',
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

  /// A word's id: its entry's number and which of its senses it is, so
  /// that another sense, found by other tags, is a word of its own.
  static String wordId(JmdictEntry entry, JmdictSense sense) =>
      'jmdict-${entry.id}-${entry.senses.indexOf(sense) + 1}';

  /// The word as the duplicate check compares it.
  static VocabGroup group(JmdictEntry entry, JmdictSense sense) {
    final id = wordId(entry, sense);
    return VocabGroup(
      id: id,
      entry: _vocabItem(id, entry, sense),
      reviews: 0,
      language: 'ja',
    );
  }

  /// What [entries] have for [word], a word a lesson lists alone, the
  /// likeliest meaning first: the most common words, then their later
  /// meanings. A word the lesson writes in kana can be one JMdict gives in
  /// kanji (はし is 橋, 箸 or 端), after one usually written in kana that is
  /// as common. A reading or kanji the lesson gives has to be the word's.
  ///
  /// A する verb JMdict has no entry for (勉強する) gets the meanings of its
  /// noun that JMdict marks as taking する (`vs`), and no others.
  static List<WordFill> fills(
    WordToFill word,
    List<JmdictEntry> entries,
    List<JmdictTag> tags,
  ) {
    final own = _fills(word, entries, tags, ending: '');
    return own.isEmpty && suruNoun(word.word) != null
        ? _fills(word, entries, tags, ending: _suru)
        : own;
  }

  static const _suru = 'する';

  /// The noun of [word], a する verb (勉強 of 勉強する), or null for any other.
  static String? suruNoun(String word) =>
      word.length > _suru.length && word.endsWith(_suru)
      ? word.substring(0, word.length - _suru.length)
      : null;

  /// [fills] from the entries that are [word] with [ending] after them.
  static List<WordFill> _fills(
    WordToFill word,
    List<JmdictEntry> entries,
    List<JmdictTag> tags, {
    required String ending,
  }) {
    final verb = ending.isNotEmpty;
    final labels = {for (final tag in tags) tag.code: tag.label};
    final normalize = LanguageSupport.of('ja').normalizeReading;
    final kanji = word.forms['kanji'] ?? '';
    final found = <(int, WordFill)>[];
    for (final entry in entries) {
      final inKanji =
          entry.kanji.isNotEmpty && word.word == '${entry.kanji}$ending';
      final kana = '${entry.kana}$ending';
      if (!inKanji && word.word != kana) continue;
      if (word.reading.isNotEmpty &&
          normalize(word.reading) != normalize(kana)) {
        continue;
      }
      if (!inKanji && kanji.isNotEmpty && kanji != '${entry.kanji}$ending') {
        continue;
      }
      for (final (place, sense) in entry.senses.indexed) {
        if (verb && !sense.tags.contains('vs')) continue;
        final yaml = _yaml(entry, sense, labels)
          ..remove('target')
          ..remove('reading')
          ..remove('kanji');
        if (inKanji) {
          yaml['reading'] = kana;
        } else if (entry.kanji.isNotEmpty) {
          yaml['kanji'] = '${entry.kanji}$ending';
        }
        if (verb) {
          // A word of its own beside the noun, with the sentences that use it
          // as a verb.
          yaml['id'] = '${wordId(entry, sense)}-suru';
          final examples = _verbExamples(sense);
          yaml.remove('examples');
          if (examples.isNotEmpty) yaml['examples'] = examples;
        }
        found.add((
          JmdictRank.order(entry.rank, laterSense: place > 0) +
              (inKanji || _inKana(entry, sense) ? 0 : 250) +
              // 人 alone is a person, before the ending of 日本人.
              (section(sense) == 'affixes' ? 250 : 0),
          WordFill(entry: yaml, section: verb ? 'verbs' : section(sense)),
        ));
      }
    }
    return DictionaryLessons.inOrder(found);
  }

  /// Whether [sense] is usually written in kana (`uk`).
  static bool _inKana(JmdictEntry entry, JmdictSense sense) =>
      entry.kanji.isEmpty || sense.tags.contains('uk');

  /// Short, as every dictionary's: the rest go in the notes ([_yaml]).
  static String _meaning(JmdictSense sense) =>
      DictionaryLessons.shortMeaning(sense.glosses);

  static VocabItem _vocabItem(String id, JmdictEntry entry, JmdictSense sense) {
    final kana = _inKana(entry, sense);
    return VocabItem(
      id: id,
      targetWord: kana ? entry.kana : entry.kanji,
      reading: kana ? '' : entry.kana,
      kanji: kana ? entry.kanji : '',
      translation: _meaning(sense),
      pos: section(sense),
    );
  }

  static Map<String, Object> _yaml(
    JmdictEntry entry,
    JmdictSense sense,
    Map<String, String> labels,
  ) {
    final kana = _inKana(entry, sense);
    final own = {
      JmdictTag.common.code,
      JmdictTag.anyVerb.code,
      JmdictTag.anyAdjective.code,
    };
    final described = [
      for (final tag in sense.tags)
        if (!own.contains(tag)) labels[tag] ?? tag,
    ];
    return {
      'id': wordId(entry, sense),
      'target': kana ? entry.kana : entry.kanji,
      if (!kana) 'reading': entry.kana,
      if (kana && entry.kanji.isNotEmpty) 'kanji': entry.kanji,
      'meaning': _meaning(sense),
      // Names the source on each word, also in a lesson that is exported.
      'notes': note.write(entry.kanji.isEmpty ? entry.kana : entry.kanji, [
        (DictionaryNote.tags, described.join('; ')),
        // The whole meaning, when the card's was cut short.
        if (_meaning(sense) != sense.glosses.join('; '))
          (DictionaryNote.meaning, sense.glosses.join('; ')),
      ]),
      if (sense.examples.isNotEmpty)
        'examples': [
          // The word as the sentence has it, conjugated or not, for the cloze
          // to hide.
          for (final example in sense.examples)
            _example(
              example,
              example.japanese.replaceFirst(
                example.word,
                '**${example.word}**',
              ),
              sense,
              section: section(sense),
            ),
        ],
    };
  }

  static Map<String, Object> _example(
    JmdictExample example,
    String target,
    JmdictSense sense, {
    required String section,
  }) => {
    'target': target,
    'meaning': DictionaryLessons.exampleMeaning(
      example.english,
      _meaning(sense),
      section: section,
    ),
    // Tatoeba's licence asks for its author, whom its page names.
    'notes': '[Tatoeba](${example.url}), $exampleLicence',
  };

  /// The examples of [sense], a noun's, that have する after it, with the
  /// whole verb marked: 日本語を**勉強した**。
  static List<Map<String, Object>> _verbExamples(JmdictSense sense) => [
    for (final example in sense.examples)
      if (LanguageSupport.of('ja')
              .inflectedForms('${example.word}$_suru')
              ?.allMatches(example.japanese)
              .where((match) => match[0]!.length > example.word.length)
              .firstOrNull
          case final match?)
        _example(
          example,
          example.japanese.replaceRange(
            match.start,
            match.end,
            '**${match[0]}**',
          ),
          sense,
          // The sense is the noun's, but the word with する is a verb.
          section: 'verbs',
        ),
  ];

  /// The licence of the example sentences, credited on each.
  static const exampleLicence = 'CC BY 2.0 FR';

  /// The lesson section a word goes in, by its sense's first part of speech
  /// that has one.
  static String section(JmdictSense sense) {
    for (final tag in sense.tags) {
      if (JmdictTag.isVerb(tag)) return 'verbs';
      if (JmdictTag.isAdjective(tag)) return 'adjectives';
      if (_sections[tag] case final section?) return section;
    }
    return DictionaryLessons.fallbackSection;
  }

  static const _sections = {
    'n': 'nouns',
    'n-adv': 'nouns',
    'n-t': 'nouns',
    'n-pr': 'nouns',
    'vs': 'nouns',
    'adj-no': 'nouns',
    'adj-pn': 'adjectives',
    'adj-f': 'adjectives',
    'adv': 'adverbs',
    'adv-to': 'adverbs',
    'aux': 'verbs',
    'aux-v': 'verbs',
    'aux-adj': 'adjectives',
    'conj': 'conjunctions',
    'cop': 'verbs',
    'ctr': 'counters',
    'exp': 'expressions',
    'int': 'interjections',
    'num': 'numerals',
    'pn': 'pronouns',
    'pref': 'affixes',
    'n-pref': 'affixes',
    'suf': 'affixes',
    'n-suf': 'affixes',
    'prt': 'particles',
  };
}

/// Makes lesson files of the words of JMdict that have the tags picked.
library;

import 'dart:convert';

import '../../../models/lesson.dart';
import '../../../models/vocab_item.dart';
import '../../../models/vocab_merge_record.dart';
import '../../../services/lesson/import_duplicates.dart';
import '../../language_support.dart';
import 'jmdict_data.dart';
import 'jmdict_index.dart';
import 'jmdict_platform.dart';

abstract final class JmdictLessons {
  /// The folder the lessons' folders go in, one per choice of tags.
  static const folder = 'JMdict';

  /// The folder of the lessons of [tags]: *JMdict*, then *food, cooking +
  /// noun (common)*.
  static List<String> folderPath(Iterable<JmdictTag> tags) {
    final byKind = <JmdictTagKind, List<String>>{};
    for (final tag in tags) {
      // `::` would start another folder.
      (byKind[tag.kind] ??= []).add(tag.label.replaceAll('::', ':'));
    }
    return [
      folder,
      [
        for (final kind in JmdictTagKind.values)
          if (byKind[kind] case final labels?) labels.join(' / '),
      ].join(' + '),
    ];
  }

  /// The number of the first new lesson in [path], after those [lessons]
  /// already has there.
  static int nextNumber(List<String> path, Iterable<Lesson> lessons) {
    final name = joinHierarchyPath(path);
    var last = 0;
    for (final lesson in lessons) {
      if (joinHierarchyPath(lesson.folderPath) != name) continue;
      final number = _number.firstMatch(lesson.displayTitle)?[1];
      if (number != null && int.parse(number) > last) last = int.parse(number);
    }
    return last + 1;
  }

  static final _number = RegExp(r'^Lesson (\d+)$');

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

  /// Lessons of [perLesson] words each, in order, numbered from
  /// [firstNumber] in the folder [path].
  static List<GeneratedLesson> write(
    List<(JmdictEntry, JmdictSense)> words, {
    required List<String> path,
    required int firstNumber,
    required int perLesson,
    required List<JmdictTag> tags,
  }) {
    final labels = {for (final tag in tags) tag.code: tag.label};
    return [
      for (var start = 0; start < words.length; start += perLesson)
        () {
          final title = 'Lesson ${firstNumber + start ~/ perLesson}';
          final vocabulary = <String, List<Map<String, Object>>>{};
          for (final (entry, sense) in words.skip(start).take(perLesson)) {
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

  /// Whether [sense] is usually written in kana (`uk`).
  static bool _inKana(JmdictEntry entry, JmdictSense sense) =>
      entry.kanji.isEmpty || sense.tags.contains('uk');

  static String _meaning(JmdictSense sense) => sense.glosses.join('; ');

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
      'notes': [
        'JMdict',
        if (described.isNotEmpty) described.join('; '),
      ].join(': '),
    };
  }

  /// The lesson section a word goes in, by its sense's first part of speech
  /// that has one.
  static String section(JmdictSense sense) {
    for (final tag in sense.tags) {
      if (JmdictTag.isVerb(tag)) return 'verbs';
      if (JmdictTag.isAdjective(tag)) return 'adjectives';
      if (_sections[tag] case final section?) return section;
    }
    return 'others';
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

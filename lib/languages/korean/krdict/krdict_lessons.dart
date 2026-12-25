/// Makes lesson files of the words of the Korean Basic Dictionary that have
/// the tags picked.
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
import 'krdict_data.dart';

abstract final class KrdictLessons {
  /// The folder the lessons' folders go in, one per choice of tags, and the
  /// dictionary's name on its page.
  static const folder = 'Korean Basic Dictionary';

  /// The most example sentences a word gets.
  static const maxExamples = 3;

  /// The first [limit] of [entries] that aren't [saved] yet: not a word
  /// added from krdict before, and none that an import would call a
  /// duplicate ([ImportDuplicates]).
  static List<KrdictEntry> newWords(
    List<KrdictEntry> entries, {
    required List<VocabGroup> saved,
    required int limit,
  }) {
    final words = {for (final entry in entries) wordId(entry): entry};
    final savedIds = {for (final group in saved) group.id};
    final duplicates = {
      for (final pair in ImportDuplicates.find(
        saved: saved,
        incoming: [
          for (final MapEntry(key: id, value: entry) in words.entries)
            if (!savedIds.contains(id)) group(entry),
        ],
        language: 'ko',
        meaningLanguage: {for (final id in words.keys) id: 'en'},
      ))
        if (savedIds.contains(pair.other.id)) pair.incoming.id,
    };
    return [
      for (final MapEntry(key: id, value: entry) in words.entries)
        if (!savedIds.contains(id) && !duplicates.contains(id)) entry,
    ].take(limit).toList();
  }

  /// [newWords] off the UI: comparing thousands of words with a big library
  /// takes seconds on a phone.
  static Future<List<KrdictEntry>> newWordsInBackground(
    List<KrdictEntry> entries, {
    required List<VocabGroup> saved,
    required int limit,
  }) => inBackground(() async => newWords(entries, saved: saved, limit: limit));

  /// Lessons of [perLesson] words each, in order, one for each of [numbers]
  /// (`DictionaryLessons.freeNumbers`) in the folder [path]; words past the
  /// last are left out. Never over `DictionaryLessons.maxLessons` lessons
  /// or `DictionaryLessons.partSize` words in one.
  static List<GeneratedLesson> write(
    List<KrdictEntry> words, {
    required List<String> path,
    required List<int> numbers,
    required int perLesson,
    required List<KrdictTag> tags,
  }) {
    final labels = {for (final tag in tags) tag.code: _english(tag.label)};
    final size = min(perLesson, DictionaryLessons.partSize);
    return [
      for (final (place, number)
          in numbers.take(DictionaryLessons.maxLessons).indexed)
        if (place * size < words.length)
          () {
            final title = 'Lesson $number';
            final vocabulary = <String, List<Map<String, Object>>>{};
            for (final entry in words.skip(place * size).take(size)) {
              (vocabulary[section(entry)] ??= []).add(_yaml(entry, labels));
            }
            final frontMatter = const JsonEncoder.withIndent('  ').convert({
              'unit': joinHierarchyPath(path),
              'title': title,
              'target': 'ko',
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

  /// A word's id: its entry's number, and for an idiom or proverb listed
  /// under a word, its own text too, which stays when krdict adds others.
  static String wordId(KrdictEntry entry) => entry.phrase
      ? 'krdict-${entry.id}-${entry.word.replaceAll(_spaces, '')}'
      : 'krdict-${entry.id}';

  static final _spaces = RegExp(r'\s+');

  /// The word as the duplicate check compares it.
  static VocabGroup group(KrdictEntry entry) {
    final id = wordId(entry);
    return VocabGroup(
      id: id,
      entry: VocabItem(
        id: id,
        targetWord: entry.word,
        hanja: entry.hanja,
        translation: _meaning(entry),
        pos: section(entry),
      ),
      reviews: 0,
      language: 'ko',
    );
  }

  /// The meaning lessons give: the first, krdict's main one, as its tags
  /// are the entry's.
  static KrdictSense? _sense(KrdictEntry entry, [int place = 0]) =>
      entry.senses.elementAtOrNull(place);

  /// Short, as every dictionary's: the rest go in the notes ([_yaml]).
  static String _meaning(KrdictEntry entry, [int place = 0]) =>
      DictionaryLessons.shortMeaning(_sense(entry, place)?.glosses ?? const []);

  /// What [entries] have for [word], a word a lesson lists alone, the
  /// likeliest meaning first: each word written so by learner level, then
  /// their later meanings. Hanja the lesson gives has to be the word's.
  static List<WordFill> fills(
    WordToFill word,
    List<KrdictEntry> entries,
    List<KrdictTag> tags,
  ) {
    final labels = {for (final tag in tags) tag.code: _english(tag.label)};
    final hanja = word.forms['hanja'] ?? '';
    return DictionaryLessons.inOrder([
      for (final entry in entries)
        if (entry.word == word.word && (hanja.isEmpty || hanja == entry.hanja))
          for (final place in entry.senses.indexed.map((sense) => sense.$1))
            if (entry.senses[place].glosses.isNotEmpty)
              (
                entry.rank * 2 + (place > 0 ? 1 : 0),
                WordFill(
                  entry: _yaml(entry, labels, place: place)..remove('target'),
                  section: section(entry),
                ),
              ),
    ]);
  }

  /// A tag's label without the Korean name in brackets: `noun`.
  static String _english(String label) {
    final bracket = label.indexOf(' (');
    return bracket > 0 ? label.substring(0, bracket) : label;
  }

  /// [entry] in its meaning at [place]. A later one is a word of its own,
  /// with its number in its id.
  static Map<String, Object> _yaml(
    KrdictEntry entry,
    Map<String, String> labels, {
    int place = 0,
  }) {
    final sense = _sense(entry, place);
    final meaning = _meaning(entry, place);
    final glosses = sense?.glosses.join('; ') ?? '';
    final described = [for (final tag in entry.tags) labels[tag] ?? tag];
    final examples = [
      for (final example in sense?.examples ?? const <String>[])
        ?emphasized(example, entry),
    ].take(maxExamples);
    return {
      'id': place == 0 ? wordId(entry) : '${wordId(entry)}-${place + 1}',
      'target': entry.word,
      if (entry.hanja.isNotEmpty) 'hanja': entry.hanja,
      'meaning': meaning,
      // Names the source on each word, also in a lesson that is exported.
      'notes': [
        [folder, if (described.isNotEmpty) described.join('; ')].join(': '),
        // The whole meaning, when the card's was cut short.
        if (meaning != glosses) glosses,
        if (sense != null && sense.english.isNotEmpty) sense.english,
        if (sense != null && sense.korean.isNotEmpty) sense.korean,
        // krdict's other meanings, which this word doesn't have.
        for (final (at, other) in entry.senses.indexed)
          if (at != place)
            '${at + 1}. ${[if (other.glosses.isNotEmpty) other.glosses.join('; '), if (other.english.isNotEmpty) other.english].join(': ')}',
      ].where((paragraph) => paragraph.isNotEmpty).join('\n\n'),
      if (examples.isNotEmpty)
        'examples': [
          for (final example in examples) {'target': example},
        ],
    };
  }

  /// [sentence] with the word of [entry] in it marked with `**`, for the
  /// cloze to hide, or null when it can't be found there: as written from
  /// the start of a spaced word; else the spaced word the language's search
  /// for words in sentences finds it in, with its ending (`가다` in
  /// `갔어요`, `춥다` in `추워요`), which never finds `눈` in `눈물`; else one
  /// of the forms krdict lists.
  static String? emphasized(String sentence, KrdictEntry entry) {
    final word = entry.word;
    String? mark(String pattern) {
      final found = RegExp('$_start$pattern').firstMatch(sentence);
      if (found == null) return null;
      return sentence.replaceRange(found.start, found.end, '**${found[0]}**');
    }

    final finders = LanguageSupport.of('ko').findInSentences(word).toList();
    if (finders.any((finder) => finder.isIn(sentence))) {
      if (mark(RegExp.escape(word)) case final marked?) return marked;
      for (final spaced in _hangulWords.allMatches(sentence)) {
        if (finders.any((finder) => finder.isIn(spaced[0]!))) {
          return sentence.replaceRange(
            spaced.start,
            spaced.end,
            '**${spaced[0]}**',
          );
        }
      }
    }
    final forms = [...entry.forms]..sort((a, b) => b.length - a.length);
    for (final form in forms) {
      if (mark('${RegExp.escape(form)}[가-힣]*') case final marked?) {
        return marked;
      }
    }
    return null;
  }

  /// The Hangul of a spaced word, without the punctuation after it.
  static final _hangulWords = RegExp('$_start[가-힣]+');

  /// Not after another letter of the same spaced word.
  static const _start = '(?<![가-힣])';

  /// The lesson section a word goes in, by its part of speech, or for a
  /// phrase, its kind of entry.
  static String section(KrdictEntry entry) {
    for (final tag in entry.tags) {
      if (_sections[tag] case final section?) return section;
    }
    return DictionaryLessons.fallbackSection;
  }

  static const _sections = {
    'partOfSpeech:명사': 'nouns',
    'partOfSpeech:의존 명사': 'nouns',
    'partOfSpeech:대명사': 'pronouns',
    'partOfSpeech:수사': 'numerals',
    'partOfSpeech:동사': 'verbs',
    'partOfSpeech:보조 동사': 'verbs',
    'partOfSpeech:형용사': 'adjectives',
    'partOfSpeech:보조 형용사': 'adjectives',
    'partOfSpeech:부사': 'adverbs',
    'partOfSpeech:관형사': 'determiners',
    'partOfSpeech:감탄사': 'interjections',
    'partOfSpeech:조사': 'particles',
    'partOfSpeech:어미': 'endings',
    'partOfSpeech:접사': 'affixes',
    'unit:관용구': 'idioms',
    'unit:속담': 'proverbs',
    'unit:구': 'expressions',
    'unit:문법‧표현': 'grammar',
  };
}

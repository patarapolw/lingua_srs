part of '../yaml_parser_service.dart';

class YamlParseResult {
  final Lesson lesson;
  final List<Sentence> sentences;

  /// Where each word of [lesson] is in the YAML, in the same order as
  /// [Lesson.vocabularies].
  final List<VocabEntryLocation> locations;

  /// Every vocabulary section of the YAML, by its names joined with
  /// [sectionSeparator].
  final Map<String, VocabSectionLocation> sections;

  /// The path of the map that holds the sections: `vocabulary`, or the root
  /// of plain YAML that has no such key.
  final List<Object?> vocabularyPath;

  /// The text of the Markdown body's `## Vocabulary` section, without its
  /// heading and closing comment, which import leaves out of the lesson
  /// (docs/lesson-format/markdown.md). Null when the body has no such section.
  final String? vocabularySection;

  /// The lesson is Markdown without frontmatter, so its words were read from
  /// its `## Vocabulary` section ([YamlParserService.parseVocabularySection])
  /// rather than from YAML.
  final bool wordsFromSection;

  /// The lesson doesn't state its language, but its script shows one
  /// ([LanguageSupport.detect]): another language may share it, as Japanese
  /// and Taiwan Mandarin share Han characters.
  final bool languageFromScript;

  /// The words the lesson gives no meaning, for a dictionary to fill in,
  /// each once: those filled in and those not. Not an entry with an `id`,
  /// which the app or another tool wrote as it is, nor a kanji entry.
  final List<WordToFill> wordsToFill;

  /// Those of [wordsToFill] left out of [lesson], as the dictionary's entries
  /// it was parsed with had none for them.
  final List<WordToFill> skippedWords;

  /// The [WordToFill.key] of each word of [lesson] that a dictionary filled
  /// in, by the word's id.
  final Map<String, String> filledWords;

  YamlParseResult({
    required this.lesson,
    required this.sentences,
    this.locations = const [],
    this.sections = const {},
    this.vocabularyPath = const [],
    this.vocabularySection,
    this.wordsFromSection = false,
    this.languageFromScript = false,
    this.wordsToFill = const [],
    this.skippedWords = const [],
    this.filledWords = const {},
  });

  static const sectionSeparator = '\u0000';

  static String sectionKey(Iterable<String> names) =>
      names.map((name) => name.trim()).join(sectionSeparator);

  /// The keys new words and examples are written with in this file, so they
  /// match its others: the ones its words, and its examples, use most, else
  /// `target` and `meaning` (#352).
  WritingKeys get writingKeys {
    String? mostUsed(Iterable<Object?> keys) {
      final counts = <String, int>{};
      for (final key in keys) {
        if (key is String) counts[key] = (counts[key] ?? 0) + 1;
      }
      String? best;
      for (final entry in counts.entries) {
        if (best == null || entry.value > counts[best]!) best = entry.key;
      }
      return best;
    }

    final examples = locations.expand((location) => location.examples);
    final word =
        mostUsed(locations.map((location) => location.targetKey)) ?? 'target';
    final meaning =
        mostUsed(locations.map((location) => location.translationKey)) ??
        'meaning';
    return (
      word: word,
      meaning: meaning,
      exampleWord: mostUsed(examples.map((e) => e.targetKey)) ?? word,
      exampleMeaning:
          mostUsed(examples.map((e) => e.translationKey)) ?? meaning,
    );
  }
}

/// The keys words and examples are written with: the word and its meaning,
/// and an example's sentence and its translation
/// ([YamlParseResult.writingKeys]).
typedef WritingKeys = ({
  String word,
  String meaning,
  String exampleWord,
  String exampleMeaning,
});

/// Where a vocabulary section is in a lesson's YAML: the keys from the root
/// of the document as they are written, and whether it holds entries (a
/// list) or more sections (a map).
class VocabSectionLocation {
  final List<Object?> path;
  final bool isList;

  const VocabSectionLocation(this.path, {required this.isList});
}

/// Where a vocabulary entry is in a lesson's YAML, and the keys it is
/// written with, so that the entry can be changed in place
/// (`LessonFileUpdate`) without reading the lesson syntax again.
class VocabEntryLocation {
  /// From the root of the document to the entry's map.
  final List<Object?> path;
  final Object? targetKey;
  final Object? translationKey;
  final Object? ttsKey;

  /// The keys the entry's reading and other forms are written with, by
  /// [VocabSource.formFields] name. A field the entry does not have has none.
  final Map<String, Object?> formKeys;

  /// The entry's examples that became sentences, in the order of
  /// [VocabItem.sentenceIds] as parsed.
  final List<ExampleLocation> examples;

  /// Whether `examples` is a list in the entry.
  final bool hasExamples;

  const VocabEntryLocation({
    required this.path,
    this.targetKey,
    this.translationKey,
    this.ttsKey,
    this.formKeys = const {},
    this.examples = const [],
    this.hasExamples = false,
  });
}

/// An example of a vocabulary entry: its place in the entry's `examples`
/// list and the keys it is written with.
class ExampleLocation {
  final int index;
  final String sentenceId;
  final Object? targetKey;
  final Object? translationKey;

  const ExampleLocation({
    required this.index,
    required this.sentenceId,
    this.targetKey,
    this.translationKey,
  });
}

/// An example sentence in the target language that has no `**emphasis**`.
typedef MissingEmphasis = ({String word, String sentence});

/// A lesson whose language nothing says or shows: no `target:`, no entry
/// keyed by a language (`ja:`), and no Hangul, kana or Han characters in its
/// words or text to tell it by (docs/lesson-format/readings.md). The import
/// asks for the language and parses the lesson again with it as `language`
/// (#296).
class LessonLanguageUnknownException extends FormatException {
  const LessonLanguageUnknownException() : super(text);

  static const text =
      "The lesson doesn't say its language: add target: (for example "
      'target: es), or choose the language when importing.';
}

/// A file with example sentences that have no `**emphasis**`, every one of
/// them, so the file can be fixed in one go. Importing needs the marking to
/// know which part of the sentence a word is about.
class MissingEmphasisException extends FormatException {
  MissingEmphasisException(this.sentences) : super(_describe(sentences));

  final List<MissingEmphasis> sentences;

  static String _describe(List<MissingEmphasis> sentences) {
    final count = sentences.length;
    return '$count example ${count == 1 ? 'sentence has' : 'sentences have'} '
        'no **emphasis**. Wrap the word being studied in ** **, for '
        'example: 저는 **배**를 먹어요.\n'
        '${sentences.map((m) => '  ${m.word}: ${m.sentence}').join('\n')}';
  }
}

/// An entry kept by [YamlParserService.withoutKnownVocabulary].
typedef KeptVocabularyEntry = ({String word, String section});

/// A word the learner has, to compare suggested vocabulary with: its target
/// word, its translation, and, where the target word does not show both how
/// it is written and how it is read, the other one, each of which can be
/// empty:
/// - [hanja], the written form of a Korean word, whose Hangul is its reading:
///   공부 is 工夫;
/// - [reading], how a word written in characters is read, such as the pinyin
///   of a Chinese word: 行 is xíng or háng.
typedef KnownVocabulary = ({
  String word,
  String meaning,
  String hanja,
  String reading,
});

/// How a word is told apart from others written alike: the key it is
/// compared under, its written form and its reading, either of which can be
/// unknown (empty).
typedef _WordIdentity = ({String key, String form, String reading});

/// A kept entry written exactly like another word, but whose translation has
/// no meaning in common with it, so it may be another word that is spelled
/// and read the same (배 "pear" and 배 "ship"), or the same word translated
/// differently.
typedef PossibleDuplicate = ({
  String word,
  String meaning,
  String otherMeaning,

  /// Whether the other word is earlier in the same YAML, rather than a word
  /// the learner has.
  bool inList,
});

/// Vocabulary YAML with the words that are already known left out, from
/// [YamlParserService.withoutKnownVocabulary].
class VocabularyYamlFilter {
  /// The YAML without the left-out entries, as written otherwise.
  final String yaml;

  /// The entries that are kept, in order: each one's target word and the
  /// section (usually a part of speech) it is listed under.
  final List<KeptVocabularyEntry> keptEntries;

  /// The target words of the entries that are kept, in order.
  List<String> get kept => [for (final entry in keptEntries) entry.word];

  /// The target words of the entries that were left out, in order.
  final List<String> removed;

  /// Kept entries that may still be duplicates, in order.
  final List<PossibleDuplicate> possibleDuplicates;

  const VocabularyYamlFilter({
    required this.yaml,
    required this.keptEntries,
    required this.removed,
    this.possibleDuplicates = const [],
  });
}

/// An example sentence of a [SectionWord]: the sentence with the word
/// marked in `**`, once [YamlParserService.emphasizeWord] could find it, its
/// translation (may be empty) and its notes.
class SectionExample {
  final String sentence;
  final String translation;
  final List<String> notes;

  SectionExample({
    required this.sentence,
    this.translation = '',
    List<String>? notes,
  }) : notes = notes ?? [];
}

/// A word read from a `## Vocabulary` section of a lesson's Markdown body
/// ([YamlParserService.parseVocabularySection]), with what the section says
/// about it, to be written into the frontmatter.
class SectionWord {
  /// The part of speech it is listed under: a frontmatter section name such
  /// as `nouns`.
  final String section;
  final String word;

  /// Empty for a word listed alone, for a dictionary to fill in.
  final String meaning;

  /// How it is read: pinyin for Chinese, kana for Japanese. May be empty.
  final String reading;

  /// Its other written forms, by frontmatter key: `simplified`,
  /// `traditional`, `hanja`, `kanji` or `variants`, or a kanji's `onyomi` and
  /// `kunyomi`
  /// ([YamlParserService.sectionFormKeys]).
  final Map<String, String> forms;

  /// Paragraphs of notes.
  final List<String> notes;
  final List<SectionExample> examples;

  SectionWord({
    required this.section,
    required this.word,
    required this.meaning,
    this.reading = '',
    Map<String, String>? forms,
    List<String>? notes,
    List<SectionExample>? examples,
  }) : forms = forms ?? {},
       notes = notes ?? [],
       examples = examples ?? [];
}

/// What [YamlParserService.parseVocabularySection] read from a
/// `## Vocabulary` section.
class VocabularySectionReading {
  final List<SectionWord> words;

  /// Lines that look like a word but could not be read as one, such as a
  /// list item of prose. They are kept in [notes] too.
  final List<String> unread;

  /// Words listed without a meaning that are not in [words]: a dictionary
  /// has not filled them in. Their lines are kept in [notes] too.
  final List<WordToFill> withoutMeaning;

  /// The Markdown of the section that is not about one word, such as text
  /// under a `###` heading, with the headings it is under. It cannot go into
  /// the frontmatter, so it is kept in the lesson's text.
  final String notes;

  const VocabularySectionReading({
    required this.words,
    this.unread = const [],
    this.withoutMeaning = const [],
    this.notes = '',
  });
}

/// An example sentence for a word: the plain sentence for the Sentence Pool,
/// and the word's own `**` marking of it.
typedef ExampleSentence = ({Sentence sentence, SentenceEmphasis emphasis});

/// Another sense of a word that an AI chat about the word suggests learning
/// as a word of its own ([YamlParserService.parseNewWordSuggestion]).
typedef NewWordSuggestion = ({
  /// The new word as written, often the same as the word of the chat.
  String word,

  /// Its meaning in the learner's language.
  String meaning,

  /// Its reading (pinyin, say), when the AI gives one: often the sense that
  /// is read differently is the one to split off. Null when it gives none;
  /// empty for a word that has none ([LanguageSupport.hasReading]).
  String? reading,

  /// Its kanji, when the AI gives them: a Japanese word written in kana.
  String? kanji,

  /// Notes on the new word, or empty.
  String notes,

  /// Which of the chat word's saved examples belong to the new sense, as
  /// indexes into the list the AI was given, counted from 0.
  List<int> savedExamples,

  /// New example sentences for the new word.
  List<ExampleSentence> newExamples,
});

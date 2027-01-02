/// Markdown/YAML lesson & sentence parser.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:yaml/yaml.dart';

import '../languages/language_support.dart';
import '../languages/word_places.dart';
import '../models/lesson.dart';
import '../models/vocab_item.dart';
import '../models/sentence.dart';
import '../models/srs_card.dart';
import 'dictionary/word_fill.dart';
import 'lesson/lesson_links.dart';

part 'yaml_parser_service/results.dart';
part 'yaml_parser_service/lesson.dart';
part 'yaml_parser_service/files.dart';
part 'yaml_parser_service/section.dart';
part 'yaml_parser_service/section_table.dart';
part 'yaml_parser_service/duplicates.dart';

class YamlParserService {
  /// Keys that hold a word, or an example's sentence, in any lesson
  /// (docs/lesson-format/vocabulary.md). `target` is what export, the app and
  /// AI prompts write.
  static const wordKeys = ['target', 'term', 'word'];

  /// Keys that hold a word's meaning, or an example's translation, in any
  /// lesson. `meaning` is what export, the app and AI prompts write.
  static const meaningKeys = ['meaning', 'native', 'translation', 'trans'];

  /// Language codes read as a key without the lesson naming them: as its
  /// language when it has no `target:` (all but `en`), and as the language
  /// of its meanings when it has no `meaning:`. A code the lesson names on
  /// `target:` or `meaning:` is read as a key whether it is here or not.
  static const languageKeys = [
    'ko',
    'ja',
    'zh',
    // Mandarin and Cantonese by their own codes, for `target: cmn` or `yue`.
    'cmn',
    'yue',
    'es',
    'fr',
    'de',
    'ru',
    'it',
    'pt',
    'ar',
    'en',
  ];

  /// Example sentences for one word, as an AI chat about the word gives them:
  /// YAML with an `examples:` list at its root, each example written as in a
  /// word's `examples` in a lesson (see docs/lesson-format/vocabulary.md). An
  /// example without a sentence is skipped. Each [ExampleSentence.sentence] is
  /// plain text, and its [ExampleSentence.emphasis] keeps the `**` as written,
  /// which may be none. Throws a [FormatException] for YAML that is not that.
  static List<ExampleSentence> parseExampleSentences(String yaml) =>
      _parseExampleSentences(yaml);

  /// Another sense of a word to learn as a word of its own, as an AI chat
  /// about the word suggests it: YAML with a `new_word:` map at its root,
  /// holding the word and its meaning under the keys of a word in a lesson
  /// (see docs/lesson-format/vocabulary.md), an optional reading under one of
  /// [readingKeys], optional `notes`, `examples_of_this_word` (the numbers,
  /// from 1, of the word's saved examples that belong to this sense) and
  /// `examples` (new ones, read as [parseExampleSentences] reads them).
  /// Throws a [FormatException] for YAML that is not that, or a word
  /// without its word or meaning.
  static NewWordSuggestion parseNewWordSuggestion(String yaml) =>
      _parseNewWordSuggestion(yaml);

  /// One new word as [parseNewWordSuggestion] reads the map under
  /// `new_word:`, given as the map itself, such as an item of a JSON reply.
  /// Throws a [FormatException] for a word without its word or meaning.
  static NewWordSuggestion parseNewWordSuggestionMap(Map entry) =>
      _newWordSuggestionOf(entry);

  /// Changes to a word's own entry, as an AI chat about the word suggests
  /// them: YAML with an `entry_changes:` map at its root, holding the new
  /// meaning, reading and other forms under the keys of a word in a lesson in
  /// [language]. They are returned by [VocabSource.formFields] name, and
  /// `meaning` for the meaning; other keys and blank values are left out.
  /// Throws a [FormatException] for YAML that is not that.
  static Map<String, String> parseEntryChanges(
    String yaml, {
    required String language,
  }) => _parseEntryChanges(yaml, language: language);

  /// The error for Markdown given to [parseLessonYaml] with `allowMarkdown`
  /// false.
  static const markdownNotAllowed =
      'Only vocabulary can be added here, as plain YAML starting with '
      '"vocabulary:". Markdown (a "---" frontmatter block and lesson text) '
      'is not allowed: it would replace the lesson\'s text. Edit the lesson '
      'to change its text.';

  /// Parses a lesson: Markdown with YAML frontmatter, or plain YAML. With
  /// [allowMarkdown] false, as when only vocabulary is added to a lesson,
  /// Markdown is a [FormatException] ([markdownNotAllowed]).
  ///
  /// The lesson's language is its `target:`, else its entries' language key,
  /// else the one the script of its words, then of its text, shows
  /// ([scriptLanguage]), else [language]: the one picked for it, or that of
  /// the lesson being edited or imported again. A script shared by languages
  /// (Han) is read as [language] when that is one of them; [languagePicked]
  /// false says [language] is only the one the app shows
  /// ([LanguageSupport.settle]). With none of them it throws a
  /// [LessonLanguageUnknownException] (#296).
  ///
  /// [fills] are a dictionary's entries for the words the lesson gives no
  /// meaning ([YamlParseResult.wordsToFill]), by [WordToFill.key]: those
  /// words are filled in, and the others without a meaning are left out.
  /// Without [fills], frontmatter entries without a meaning are read as they
  /// are, and bare words of a `## Vocabulary` section are not read.
  static YamlParseResult parseLessonYaml(
    String yamlString, {
    String? defaultTitle,
    String? defaultUnitTitle,
    bool allowMarkdown = true,
    String? sourcePath,
    String? language,
    bool languagePicked = true,
    Map<String, WordFill>? fills,
  }) => _parseLessonYaml(
    yamlString,
    defaultTitle: defaultTitle,
    defaultUnitTitle: defaultUnitTitle,
    allowMarkdown: allowMarkdown,
    sourcePath: sourcePath,
    language: language,
    languagePicked: languagePicked,
    fills: fills,
  );

  /// Whether [markdown], text without frontmatter, is a lesson read from
  /// its `## Vocabulary` section: it has one, and is not plain YAML (where
  /// `## Vocabulary` would be a comment).
  static bool isSectionOnlyMarkdown(String markdown) =>
      _isSectionOnlyMarkdown(markdown);

  /// Whether [text], typed or pasted into Add Lessons, is Markdown with no
  /// source of words: no `vocabulary:` in its frontmatter (or no frontmatter
  /// at all), and no `## Vocabulary` section. Such text fails to parse with a
  /// YAML error that means nothing to its writer (`---` rules in pasted
  /// Markdown read as YAML documents), so the import screen offers to give
  /// it a `vocabulary:` instead. Plain YAML is not Markdown, and keeps its
  /// own errors.
  static bool needsVocabulary(String text) => _needsVocabulary(text);

  /// Whether a Markdown file found in a folder or ZIP is a lesson: it has
  /// frontmatter with a `vocabulary:` key, or no frontmatter and a
  /// `## Vocabulary` section. Frontmatter without `vocabulary:` marks a page
  /// that is not a lesson, such as a VitePress `index.md`.
  static bool isLessonMarkdown(String markdown) => _isLessonMarkdown(markdown);

  /// The heading the text of a `## Vocabulary` section that is not about one
  /// word is kept under, when its words are read from it.
  static const vocabularyNotesHeading = '## Vocabulary notes';

  /// [body], a lesson's Markdown, with its `## Vocabulary` sections replaced
  /// by [notes] under [vocabularyNotesHeading], or removed when [notes] is
  /// empty.
  static String withVocabularyNotes(String body, String notes) =>
      _withVocabularyNotes(body, notes);

  /// The language of a `## Vocabulary` section with no `target:` to say it,
  /// as its script shows ([scriptLanguage]): Korean if it has Hangul,
  /// Japanese if it has kana, Chinese if it has Han characters alone (or
  /// Japanese, when [context], the whole lesson, has kana). Null when the
  /// script doesn't decide, as for Latin text (#296).
  static String? guessSectionLanguage(String section, {String? context}) =>
      _guessSectionLanguage(section, context: context);

  /// The language the script of [texts] (a lesson's words, or its text)
  /// shows: Korean for Hangul, Japanese for kana, and for Han characters
  /// alone Japanese when [context] has kana, else Chinese. Null when none of
  /// them has those scripts, or when some are Hangul and others kana.
  static String? scriptLanguage(
    Iterable<String> texts, {
    String context = '',
  }) => _scriptLanguage(texts, context: context);

  /// A reading or form field's value as a word saves it: a YAML list of
  /// alternatives (`traditional: [臺灣, 台灣]`) joined by
  /// [VocabItem.variantsSeparator], anything else as its text.
  static String formText(Object? value) => _formText(value);

  /// A reading or form as a lesson file writes it: one string, or a YAML
  /// list when it has more than one alternative ([VocabItem.variantsOf]).
  static Object formYaml(String value) => _formYaml(value);

  /// The frontmatter keys of a word's other written forms, as a
  /// [SectionWord] has them.
  static const sectionFormKeys = [
    'simplified',
    'traditional',
    'hanja',
    'kanji',
    'variants',
    VocabSource.onyomiField,
    VocabSource.kunyomiField,
  ];

  /// The frontmatter entry for [word]: the word and its meaning under
  /// `target` and `meaning`, then its reading (`pinyin` in a Chinese
  /// lesson), other forms, notes and examples. An example in which the word
  /// is not marked in `**` and cannot be found to mark becomes a note.
  static Map<String, Object> sectionWordYaml(
    SectionWord word, {
    required String targetLanguage,
  }) => _sectionWordYaml(word, targetLanguage: targetLanguage);

  /// A `## Vocabulary` section of a lesson's Markdown body: from that heading
  /// to a `<!-- /Vocabulary -->` line, the next `## ` heading or the end.
  /// Import leaves it out of the lesson.
  static final vocabularySectionPattern = RegExp(
    r'(?:^|\r?\n)## Vocabulary(?=\r?\n|$)[^]*?'
    r'(?:\r?\n<!-- /Vocabulary -->(?=\r?\n|$)|(?=\r?\n## |$))',
  );

  /// A `##` heading that looks like a Vocabulary section's but isn't one, so
  /// its words are read as lesson text: `## Vocabularies`, or `## vocabulary`
  /// in another case. Only `## Vocabulary` starts a section. Null when
  /// [markdown] has none; otherwise the heading, as written.
  static String? nearMissVocabularyHeading(String markdown) =>
      _nearMissVocabularyHeading(markdown);

  /// The text of the `## Vocabulary` sections of [markdown], a lesson's
  /// Markdown body, joined, without their headings and closing comments.
  /// Null when it has none.
  static String? vocabularySectionOf(String markdown) =>
      _vocabularySectionOf(markdown);

  /// Reads the words of a `## Vocabulary` section ([YamlParseResult
  /// .vocabularySection]) without an AI, by the rules in
  /// docs/lesson-format/vocabulary-sections.md (*Reading a Vocabulary
  /// section*): list items and table rows, with readings, other written forms,
  /// notes and examples. [targetLanguage] is the lesson's (`zh-TW`, `ko`),
  /// which decides what a bracketed form after a word is. A word listed
  /// without a meaning is read as one only when [takeBare] says so, as when a
  /// dictionary has it.
  static VocabularySectionReading parseVocabularySection(
    String section, {
    required String targetLanguage,
    bool Function(WordToFill word)? takeBare,
  }) => _parseVocabularySection(
    section,
    targetLanguage: targetLanguage,
    takeBare: takeBare,
  );

  /// [sentence] with the first place [word] (or one of its [alternatives]
  /// forms) is in it marked in `**`, or null when it is not in it. For a
  /// Korean `-다` word, its stem is looked for too (`먹다` in `먹어요`), and
  /// for a `-하다` verb the part before `하다` (`공부하다` in `공부해요`).
  /// Failing that, the word conjugated is marked whole
  /// ([LanguageSupport.inflectedForms]): `食べる` in `食べました`. A word is
  /// never marked inside another: `an` is not in `dans` ([WordPlaces]).
  static String? emphasizeWord(
    String sentence,
    String word, {
    Iterable<String> alternatives = const [],
    String language = '',
  }) => _emphasizeWord(
    sentence,
    word,
    alternatives: alternatives,
    language: language,
  );

  /// Where the YAML of [markdown]'s frontmatter starts and ends in it: the
  /// text between the `---` lines, without them. Null when there is no
  /// frontmatter. Everything outside the span is the rest of the file, which
  /// stays as it is when only the frontmatter is rewritten.
  static (int, int)? frontmatterSpan(String markdown) =>
      _frontmatterSpan(markdown);

  /// [markdown] after its frontmatter (the `---` lines included): the lesson
  /// text, as the import editor's Preview shows it. [markdown] itself when
  /// it has no frontmatter.
  static String withoutFrontmatter(String markdown) =>
      _withoutFrontmatter(markdown);

  /// Two target words with the same key are the same word: they differ only
  /// in case or spacing.
  static String vocabularyKey(String word) => _vocabularyKey(word);

  /// The id an entry of a lesson in [language] has when its file gives it
  /// none, made from its word and meaning; a character's is never a word's
  /// (#211).
  static String generatedVocabId(
    String language,
    String targetWord,
    String translation, {
    bool isCharacter = false,
  }) => _generatedVocabId(
    Lesson.languageCodeOf(language),
    targetWord,
    translation,
    isCharacter: isCharacter,
  );

  /// [path], a word's sections, with each that holds the characters of a
  /// lesson in [language] named `character` (#211): `kanji` and `Extra ›
  /// 漢字` in Japanese become `character` and `Extra › character`.
  static List<String> withCharacterSection(
    List<String> path,
    LanguageSupport language,
  ) => [
    for (final name in path)
      language.isCharacterSection(name)
          ? LanguageSupport.characterSection
          : name,
  ];

  /// Keys that hold the Hanja of a Korean word in vocabulary YAML: its
  /// written form, where the Hangul is how it is read.
  static const hanjaKeys = ['hanja'];

  /// Keys that hold the kanji of a Japanese word written in kana.
  static const kanjiKeys = ['kanji'];

  /// Keys that hold a kanji's on'yomi and kun'yomi, in a kanji entry
  /// ([VocabItem.isKanjiEntry]).
  static const onyomiKeys = ['onyomi', "on'yomi", 'on', '音読み'];
  static const kunyomiKeys = ['kunyomi', "kun'yomi", 'kun', '訓読み'];

  /// Keys that hold other ways a word is written, in any language.
  static const variantsKeys = ['variants', 'variant'];

  /// Keys that hold how a word is read in vocabulary YAML: the Hangul of a
  /// Korean word, or the reading of a word written in characters, such as the
  /// pinyin of a Mandarin word or the Jyutping of a Cantonese one. A
  /// language's [LanguageSupport.otherReadingKey] holds a reading kept apart
  /// instead: `jyutping` in a Mandarin lesson, `pinyin` in a Cantonese one.
  static const readingKeys = [
    'hangul',
    'reading',
    ...pinyinKeys,
    ...jyutpingKeys,
  ];

  /// Keys that hold a word's pinyin, and its Jyutping (#566).
  static const pinyinKeys = ['pinyin', '拼音'];
  static const jyutpingKeys = ['jyutping', '粵拼', '粤拼'];

  /// Keys that hold a Mandarin word's Zhuyin, also called Bopomofo
  /// (ㄒㄩㄝˊ ㄕㄥ˙), in any lesson (#566).
  static const zhuyinKeys = ['zhuyin', 'bopomofo', '注音'];

  /// The key of a lesson's, or a word's, reading cards to turn on (#470).
  static const cardsKey = 'cards';

  /// The names a `cards:` key takes, and the cards each turns on.
  static const cardNames = <String, Set<CardDirection>>{
    'reading': _fromWord,
    'meaning-reading': _fromMeaning,
    'meaning_reading': _fromMeaning,
    'onyomi': {CardDirection.wordToOnyomi},
    'on': {CardDirection.wordToOnyomi},
    'kunyomi': {CardDirection.wordToKunyomi},
    'kun': {CardDirection.wordToKunyomi},
    'meaning-onyomi': {CardDirection.meaningToOnyomi},
    'meaning-on': {CardDirection.meaningToOnyomi},
    'meaning-kunyomi': {CardDirection.meaningToKunyomi},
    'meaning-kun': {CardDirection.meaningToKunyomi},
    // A reading in another system than the lesson's own (#566). `reading`
    // doesn't turn these on: each is named.
    'pinyin': {CardDirection.wordToPinyin},
    'meaning-pinyin': {CardDirection.meaningToPinyin},
    'jyutping': {CardDirection.wordToJyutping},
    'meaning-jyutping': {CardDirection.meaningToJyutping},
    'zhuyin': {CardDirection.wordToZhuyin},
    'bopomofo': {CardDirection.wordToZhuyin},
    'meaning-zhuyin': {CardDirection.meaningToZhuyin},
    'meaning-bopomofo': {CardDirection.meaningToZhuyin},
  };

  static const _fromWord = {
    CardDirection.wordToReading,
    CardDirection.wordToOnyomi,
    CardDirection.wordToKunyomi,
  };
  static const _fromMeaning = {
    CardDirection.meaningToReading,
    CardDirection.meaningToOnyomi,
    CardDirection.meaningToKunyomi,
  };

  /// What a word's `cards:` says for [word]'s reading cards that are on,
  /// as export and writing back to a lesson file write it, from the word
  /// then from the meaning: `reading` (or `meaning-reading`) for a word's
  /// card, or for a kanji with both its on'yomi and kun'yomi cards on;
  /// else `onyomi` and `kunyomi` (or `meaning-onyomi`, `meaning-kunyomi`);
  /// then `pinyin`, `jyutping` and `zhuyin` (and their `meaning-` cards) for
  /// a reading in another system (#566). Empty when none is on.
  static List<String> cardNamesOf(VocabItem word) {
    final on = {
      for (final card in word.shared.readingCards.values)
        if (card.isEnabled) card.direction,
    };
    List<String> names(
      String prefix,
      CardDirection reading,
      CardDirection onyomi,
      CardDirection kunyomi,
    ) {
      final both = on.contains(onyomi) && on.contains(kunyomi);
      return [
        if (on.contains(reading) || both) '${prefix}reading',
        if (!both && on.contains(onyomi)) '${prefix}onyomi',
        if (!both && on.contains(kunyomi)) '${prefix}kunyomi',
      ];
    }

    return [
      ...names(
        '',
        CardDirection.wordToReading,
        CardDirection.wordToOnyomi,
        CardDirection.wordToKunyomi,
      ),
      ...names(
        'meaning-',
        CardDirection.meaningToReading,
        CardDirection.meaningToOnyomi,
        CardDirection.meaningToKunyomi,
      ),
      for (final (name, direction) in const [
        ('pinyin', CardDirection.wordToPinyin),
        ('jyutping', CardDirection.wordToJyutping),
        ('zhuyin', CardDirection.wordToZhuyin),
        ('meaning-pinyin', CardDirection.meaningToPinyin),
        ('meaning-jyutping', CardDirection.meaningToJyutping),
        ('meaning-zhuyin', CardDirection.meaningToZhuyin),
      ])
        if (on.contains(direction)) name,
    ];
  }

  /// Keys that hold the simplified and the traditional form of a Chinese
  /// word in vocabulary YAML.
  static const simplifiedKeys = ['simplified'];

  static const traditionalKeys = ['traditional'];

  /// Whether translations [a] and [b], written in [meaningLanguage], have a
  /// meaning in common: a sense, split at commas, semicolons and slashes,
  /// that is the same once notes in parentheses, punctuation and case are set
  /// aside, and what that language sets aside ([LanguageSupport.senseCore]):
  /// in English, a leading "to", "be" or article, so "to be pretty" and
  /// "Pretty!" share one. A translation that is empty, or has no sense left,
  /// has one in common with any.
  static bool meaningsOverlap(
    String a,
    String b, {
    required String meaningLanguage,
  }) => _meaningsOverlap(a, b, meaningLanguage: meaningLanguage);

  /// [yaml], plain vocabulary YAML, without the entries that duplicate a word
  /// in [known] or an earlier entry in [yaml]. The rest of the text is kept
  /// as it is written, so only whole entries go, and a part of speech left
  /// with no entries goes too. YAML that cannot be read, and lists written in
  /// flow style (`[...]`), are left as they are.
  ///
  /// An entry duplicates a word written the same ([vocabularyKey]), the same
  /// Korean word read the same, unless both have a written form and the forms
  /// differ, or both have a reading and the readings differ: then they are
  /// different words, such as 사기 詐欺 (fraud) and 사기 士氣 (morale), or
  /// 行 xíng and 行 háng. [LanguageSupport.wordIdentity] says what a word's
  /// form and reading are in [language]. If their translations, written in
  /// [meaningLanguage], have no meaning in common ([meaningsOverlap]), the
  /// entry is kept but listed in [VocabularyYamlFilter.possibleDuplicates].
  ///
  /// [known] should only have words of [language], the language of the
  /// YAML: the same characters can be another word in another language, as
  /// 工夫 is.
  static VocabularyYamlFilter withoutKnownVocabulary(
    String yaml,
    Iterable<KnownVocabulary> known, {
    required String language,
    required String meaningLanguage,
  }) => _withoutKnownVocabulary(
    yaml,
    known,
    language: language,
    meaningLanguage: meaningLanguage,
  );

  /// The language of a lesson from [lessonFileInfo] whose language was not
  /// read (BCP 47 `und`, undetermined). Such a lesson only names a file; it
  /// is never saved.
  static const unknownLanguage = 'und';

  /// The lesson a Markdown file at [sourcePath] is, without its vocabulary:
  /// its title (the first `#` heading, or the frontmatter's `title`), its
  /// folders ([defaultUnitTitle]) and its file and folder names. For a file
  /// that import skips because it has not changed, so the lesson made from
  /// it can still take its file path. Null if it is not a lesson file.
  static Lesson? lessonFileInfo(
    String markdown, {
    required String sourcePath,
    String? defaultUnitTitle,
  }) => _lessonFileInfo(
    markdown,
    sourcePath: sourcePath,
    defaultUnitTitle: defaultUnitTitle,
  );

  static bool hasVocabularyFrontmatter(String markdown) =>
      _hasVocabularyFrontmatter(markdown);
}

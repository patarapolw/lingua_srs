import 'package:material_ui/material_ui.dart' show BuildContext;

import '../models/lesson.dart';
import '../services/dictionary/tag_dictionary.dart';
import '../services/dictionary/wiktionary/wiktionary_dictionary.dart';
import '../services/dictionary/wiktionary/wiktionary_language.dart';
import '../services/dictionary/wiktionary/wiktionary_lessons.dart';
import 'cantonese/cantonese_support.dart';
import 'english/english_support.dart';
import 'french/french_support.dart';
import 'japanese/japanese_support.dart';
import 'language_ai_questions.dart';
import 'reading_check.dart';
import 'reading_input.dart';
import 'reading_style.dart';
import 'word_characters.dart';
import 'word_in_sentence.dart';
import 'korean/korean_support.dart';
import 'mandarin/mandarin_support.dart';

/// A written form of a word besides the word itself, that the edit dialog
/// can offer a field for. Saved data keeps its own field names
/// (`VocabSource.hanjaField` and the rest).
enum WordForm {
  reading,
  simplified,
  traditional,
  hanja,
  kanji,

  /// Readings in another system than the lesson's own (#566).
  pinyin,
  jyutping,
  zhuyin,
}

/// The words and sentences of the example lesson in the import screen's empty
/// editor ([LanguageSupport.lessonExample]), as a `## Vocabulary` list
/// writes them: a word with its reading or other form in brackets.
class LessonExample {
  /// "school", and "I go to school."
  final String school, schoolSentence;

  /// "student".
  final String student;

  /// "to go", and "I'm going to the park."
  final String go, goSentence;

  /// A `### Kanji` entry with its readings and meaning, for a language that
  /// studies characters on their own; null for the others.
  final String? kanji;

  const LessonExample({
    required this.school,
    required this.schoolSentence,
    required this.student,
    required this.go,
    required this.goSentence,
    this.kanji,
  });

  /// The lesson: a title, some text and a `## Vocabulary` list with notes
  /// and example sentences, in Markdown alone.
  String get markdown => _markdown('$student - student', '');

  /// [markdown] with one word listed alone, saying that [dictionary] can fill
  /// in the rest of it ([LanguageSupport.wordDictionary]).
  String markdownWithBareWord(String dictionary) => _markdown(
    student.split(' (').first,
    'A word alone is enough: $dictionary can fill in the rest.\n\n',
  );

  String _markdown(String studentEntry, String about) =>
      '''
# Lesson 1

Lesson contents go **here**.

## Vocabulary

$about### Nouns
- $school - school
  - Note: Optional notes about the word.
  - $schoolSentence - I go to school.
    - Note: Optional notes about the sentence.
- $studentEntry

### Verbs
- $go - to go
  - $goSentence - I'm going to the park.${kanji == null ? '' : '\n\n### Kanji\n- $kanji'}''';
}

/// A lesson made in the app, as from a dictionary's words
/// ([ImportFormat.generate]), to be read and previewed like a picked file.
class GeneratedLesson {
  /// The folders it goes in, then its title.
  final List<String> path;

  /// The lesson as a Markdown file, which says its folder and title too.
  final String contents;

  const GeneratedLesson({required this.path, required this.contents});
}

/// Opens a screen that makes lessons, and returns them, or null when it was
/// left without making any.
typedef GenerateLessons = Future<List<GeneratedLesson>?> Function(
  BuildContext context,
);

/// A file format of another app, or a dictionary, that lessons of one
/// language can be imported from ([LanguageSupport.importFormats]).
class ImportFormat {
  /// Its name in the import screen's *Import from* menu (`Pleco
  /// flashcards`).
  final String name;

  /// The app or dictionary it is from (`Pleco`), which can have several.
  final String app;

  /// The extensions of its files, without a dot (`xml`).
  final List<String> extensions;

  /// How it is imported for this language (`Traditional`), or null when
  /// there is nothing to say.
  final String? note;

  /// For a dictionary, which has no files to pick: opens the screen that
  /// downloads it and makes lessons of its words. Null for a file format.
  final GenerateLessons? generate;

  const ImportFormat({
    required this.app,
    required this.name,
    required this.extensions,
    this.note,
  }) : generate = null;

  /// The dictionary [name].
  const ImportFormat.dictionary({
    required this.name,
    required GenerateLessons this.generate,
  }) : app = name,
       extensions = const [],
       note = null;

  /// [name] with its [note] and extensions: `Pleco flashcards (.xml)`,
  /// `Pleco flashcards (Traditional, .xml)`.
  String get label => extensions.isEmpty
      ? name
      : '$name (${[?note, for (final e in extensions) '.$e'].join(', ')})';
}

/// Scripts that tell languages apart, for [LanguageSupport.detect] and the
/// languages' own checks.
abstract final class Scripts {
  static final han = RegExp(r'\p{Script=Han}', unicode: true);
  static final hangul = RegExp(r'\p{Script=Hangul}', unicode: true);
  static final kana = RegExp(
    r'[\p{Script=Hiragana}\p{Script=Katakana}]',
    unicode: true,
  );
  static final latin = RegExp(r'\p{Script=Latin}', unicode: true);
}

/// What one language does differently from the rest: the decisions shared
/// code used to make with `if (language == 'zh')`. Each language with its
/// own rules has a subclass in its folder (`korean/korean_support.dart`);
/// every other language, and a lesson whose language is unknown, gets the
/// neutral defaults of this class ([neutral]).
class LanguageSupport {
  const LanguageSupport._neutral() : code = '';

  const LanguageSupport.withCode(this.code);

  /// The defaults, for a language with no rules of its own.
  static const neutral = LanguageSupport._neutral();

  /// The lowercase language code without a region (`zh` for `zh-TW`), or
  /// empty for [neutral].
  final String code;

  static const _languages = <LanguageSupport>[
    EnglishSupport(),
    FrenchSupport(),
    KoreanSupport(),
    MandarinSupport(),
    CantoneseSupport(),
    JapaneseSupport(),
  ];

  /// The languages the app officially supports (#12), as tags, in the order
  /// pickers list them: first, and whether or not they are being learned.
  /// Others can be learned too, some with rules of their own.
  static const official = ['ko', 'ja', 'zh-CN', 'zh-TW'];

  /// The support for [language], a code such as `ko`, `zh-TW` or `ja_JP`.
  /// [neutral] when it is null, empty or a language with no rules of its
  /// own. Chinese of Hong Kong and Macau (`zh-HK`) is Cantonese
  /// ([CantoneseSupport.isCantonese]), though its code is `zh`.
  static LanguageSupport of(String? language) {
    if (CantoneseSupport.isCantonese(language ?? '')) {
      return const CantoneseSupport();
    }
    final code = codeOf(language ?? '');
    for (final support in _languages) {
      if (support.code == code || support.aliases.contains(code)) {
        return support;
      }
    }
    return neutral;
  }

  /// Other codes, without a region, that stand for this language: `cmn`
  /// for Mandarin.
  Set<String> get aliases => const {};

  /// The key [language], a tag of this language, has in the language
  /// switch (`Lesson.languageKey`), when this language decides it: `zh-cn`
  /// for plain `zh`. Null leaves it to the rule for every language.
  String? switchKey(String language) => null;

  /// The key under which the learner's AI instructions for this language
  /// are kept, given its [switchKey] (`Lesson.languageKey`). By default the
  /// same: each language in the switch has its own instructions.
  String aiInstructionsKey(String switchKey) => switchKey;

  /// [language] as a lowercase code without a region or script.
  static String codeOf(String language) =>
      language.trim().toLowerCase().split(RegExp(r'[-_]')).first;

  /// The language the script of [texts] (a lesson's words, or its text)
  /// shows: Korean for Hangul, Japanese for kana, and for Han characters
  /// alone Japanese when [context] has kana, else Chinese. Null when none of
  /// them has those scripts, or when some are Hangul and others kana.
  static String? detect(Iterable<String> texts, {String context = ''}) {
    var korean = false;
    var japanese = false;
    var han = false;
    for (final text in texts) {
      if (KoreanSupport.isWrittenIn(text)) {
        korean = true;
      } else if (JapaneseSupport.isWrittenIn(text)) {
        japanese = true;
      } else if (MandarinSupport.isWrittenIn(text)) {
        han = true;
      }
    }
    if (korean && japanese) return null;
    if (korean) return const KoreanSupport().code;
    if (japanese) return const JapaneseSupport().code;
    if (han) {
      return JapaneseSupport.isWrittenIn(context)
          ? const JapaneseSupport().code
          : const MandarinSupport().code;
    }
    return null;
  }

  /// The words of the example lesson in the import screen's empty editor,
  /// for a lesson in [language], a tag of this language: Traditional for
  /// `zh-TW`. By default none is known, and the example says what goes where.
  LessonExample lessonExample(String language) => const LessonExample(
    school: 'word',
    schoolSentence: 'Sentence with the word.',
    student: 'word (reading)',
    go: 'verb',
    goSentence: 'Sentence with the verb.',
  );

  /// What [detect] can say of a lesson that is in this language: `zh` as
  /// well as `ja` for Japanese, whose words can be all in kanji. Empty for a
  /// language it never names, such as one in Latin letters.
  Set<String> get detectedAs => const {};

  /// The language of a lesson that doesn't state one: [language], the one
  /// picked for it or shown, unless the script says otherwise. [detected] is
  /// what [detect] says of it. Characters shared by several languages (Han)
  /// are read as [language]; Hangul stays Korean whatever [language] is.
  ///
  /// With [picked] false, [language] is only what the app was showing, so it
  /// is not taken for text without the script it would have: a lesson in
  /// Latin letters isn't Korean because Korean was on screen. Null when
  /// nothing decides.
  static String? settle(
    String? detected,
    String? language, {
    bool picked = true,
  }) {
    final given = language?.trim() ?? '';
    if (given.isEmpty) return detected;
    final scripts = of(given).detectedAs;
    if (detected == null) return picked || scripts.isEmpty ? given : null;
    return scripts.contains(detected) &&
            Lesson.languageKeyOf(given) != Lesson.languageKeyOf(detected)
        ? given
        : detected;
  }

  /// The forms the edit dialog offers a field for. A field that already has
  /// text is shown whatever the language; *Also written* is always shown.
  Set<WordForm> get formFields => const {WordForm.reading};

  /// The label of the reading field in the edit dialog.
  String get readingLabel => 'Reading';

  /// The hint of the reading field in the edit dialog, if any.
  String? get readingHint => null;

  /// The hint of a word's text-to-speech field in the edit dialog: a word
  /// of this language written one way and spoken another (`세 개 for 3개`),
  /// or null when there is no good one (#514).
  String? get ttsHint => null;

  /// Whether [word], as it is written, has a reading to save beside it. An
  /// AI is not asked for the reading of a word without one, and one it gives
  /// anyway is dropped: it would be a romanization (#586). By default, when
  /// the language's words have a reading field ([formFields]).
  bool hasReading(String word) => formFields.contains(WordForm.reading);

  /// Whether [reading] is a romanization that a word of this language should
  /// not have as its reading, such as "deulda" for Korean 들다 (#586). By
  /// default never: Chinese is read in pinyin, and other languages may be.
  bool isRomanized(String reading) => false;

  /// The key a word's reading is written under in lesson YAML.
  String get readingKey => 'reading';

  /// The key of a reading in another system that a word of this language
  /// keeps apart from its reading, as it is written in lesson YAML: a
  /// Mandarin word's `jyutping`, a Cantonese word's `pinyin` (#566). Null
  /// when there is none: every reading key is then the word's reading.
  String? get otherReadingKey => null;

  /// What the front of a word's reading card shows and the answer it asks
  /// for (#470), or null when the word has no reading to ask for. [word] is
  /// the word as its lesson writes it, [reading] its `reading` field, and
  /// [kanji] and [hanja] those forms. By default, any language: a word
  /// with a reading that differs from how it is written, to its reading.
  ({String front, String answer})? readingCardOf({
    required String word,
    required String reading,
    String kanji = '',
    String hanja = '',
  }) {
    final front = word.trim();
    if (front.isEmpty || reading.trim().isEmpty) return null;
    if (reading.trim() == front) return null;
    return (front: front, answer: reading);
  }

  /// The formats lessons of this language can be imported from besides
  /// lesson files, such as another app's export (Pleco's for Mandarin): the
  /// import screen lists them under *Import from*. By default Wiktionary, for
  /// the languages whose words the app has from it
  /// ([WiktionaryLanguage.others]), and none for the rest. [language] is a tag of this language: Taiwan Mandarin's say that they
  /// import Traditional characters.
  List<ImportFormat> importFormats(String language) => [
    if (wordDictionary(language) case final WiktionaryDictionary dictionary)
      dictionary.importFormat,
  ];

  /// The dictionary that fills in the words a lesson in [language], a tag of
  /// this language, lists without a meaning, or null when the app has none:
  /// the import then leaves those words out, and names them. By default
  /// Wiktionary, for the languages in [WiktionaryLanguage.others].
  TagDictionary? wordDictionary(String language) {
    final source = WiktionaryLanguage.others[codeOf(language)];
    return source == null
        ? null
        : WiktionaryDictionary(
            WiktionaryLessons(source, Lesson.languageKeyOf(language)),
          );
  }

  /// [reading], a word's reading as its lesson writes it, as it is shown in
  /// a lesson of [language] (`zh-TW`, a tag of this language). By default
  /// the same.
  String displayReading(String reading, String language) => reading;

  /// What the learner can choose about how readings are shown: how tones are
  /// written, and whether they are coloured. Null when there is nothing to
  /// choose, as by default.
  ReadingOptions? get readingOptions => null;

  /// [reading] as it is shown in [style], in pieces that each have the tone
  /// they are coloured by. By default, one piece as [displayReading] has it,
  /// which is also what is compared: only screens use the style.
  List<ReadingPart> readingParts(
    String reading,
    String language,
    ReadingStyle style,
  ) => [(text: displayReading(reading, language), tone: null)];

  /// [typed], what was typed on a reading card, checked against [answer],
  /// the reading it asks for, in a lesson of [language]; [word] is the word
  /// as written. Null when nothing was typed. By
  /// default, whole answers compared after [normalizeReading]
  /// ([ReadingCheck.compare]).
  ReadingCheck? checkReading(
    String typed,
    String answer, {
    required String language,
    String word = '',
  }) => ReadingCheck.compare(
    typed,
    answer,
    normalize: normalizeReading,
    forms: readingForms,
  );

  /// The forms [reading], one alternative of a reading asked for, is right
  /// typed in. By default, itself.
  Iterable<String> readingForms(String reading) => [reading];

  /// [reading] as a typed reading is compared with the one asked for. By
  /// default, lowercase, without spaces or punctuation
  /// ([ReadingCheck.plain]).
  String normalizeReading(String reading) => ReadingCheck.plain(reading);

  /// How Latin letters typed in a reading card's answer turn into this
  /// language's script as they are typed (romaji into kana for Japanese),
  /// when the learner leaves it on; null when they are typed as they are.
  ReadingInput? get readingInput => null;

  /// What [typed], a reading being typed in a lesson of [language], reads
  /// as, shown under the answer box while it is typed (`xue2` as `xué`).
  /// Null when it reads as it is typed. By default, always.
  String? typedReadingPreview(String typed, String language) => null;

  /// The on'yomi and kun'yomi in [text], the readings a `## Vocabulary` list
  /// or table gives an entry of its kanji section, each with its
  /// alternatives. Null when [text] is something else. By default, always.
  ({String onyomi, String kunyomi})? kanjiReadings(String text) => null;

  /// How a word of this language is told apart from words written alike,
  /// from the word as a lesson writes it ([word]) and its `reading` and
  /// `hanja` fields: the text it is compared under ([key]), its written form
  /// and its reading. Form and reading can be unknown (empty). By default the
  /// word is its written form, and is compared under it.
  ({String key, String form, String reading}) wordIdentity({
    required String word,
    required String reading,
    required String hanja,
  }) => (key: word, form: word, reading: reading);

  /// The part of one sense of a meaning written in this language that tells
  /// it apart from others, once case and punctuation are set aside: for
  /// English, without a leading "to", "be" or article, so that "to be pretty"
  /// and "Pretty!" are the same sense. By default the sense as it is.
  String senseCore(String sense) => sense;

  /// Other ways one [sense] of a meaning written in this language is found
  /// in the translation of an example that doesn't have it as written, the
  /// closest first: only the first group with a form in the translation
  /// counts. For English, "to go" is found as "go", or else as "went". Empty
  /// when the sense has no other forms. [isVerb] is whether the word is known
  /// to be a verb: then "go" is found as "went" too.
  List<List<String>> senseForms(String sense, {bool isVerb = false}) =>
      const [];

  /// The form a bare `漢字` label or table column stands for: `hanja` in
  /// Korean, `kanji` in Japanese. Null when the language doesn't say.
  String? get hanCharactersForm => null;

  /// The name of the section whose entries are single Han characters, not
  /// words, the same in every language that has them (#211): `character:`.
  static const characterSection = 'character';

  /// Whether this language studies single Han characters, in a
  /// [characterSection]: only Japanese, Chinese and Korean. In any other
  /// language, `character` is a section name like any other.
  bool get hasCharacters => false;

  /// The names this language's section of characters had before it was
  /// `character:` (#211), in lowercase: only read, so that old files keep
  /// their characters until the migration renames the section. Only this
  /// language reads them so: a `kanji:` section of a Chinese lesson holds
  /// words.
  Set<String> get oldCharacterSections => const {};

  /// Whether a section named [label], whatever its case and spacing, holds
  /// this language's single characters: [characterSection], or one of its
  /// [oldCharacterSections].
  bool isCharacterSection(String label) {
    if (!hasCharacters) return false;
    final name = label.trim().toLowerCase();
    return name == characterSection || oldCharacterSections.contains(name);
  }

  /// Whether this language's characters have on'yomi and kun'yomi, as
  /// Japanese kanji do: their entries have those fields, and reading cards
  /// for each, instead of a `reading`.
  bool get hasKanjiReadings => false;

  /// What the editor calls one of those characters (*Add [characterName]
  /// card…*), and what its section is shown as.
  String get characterName => 'character';

  /// How a section named [name] is shown: the section of characters by the
  /// language's name for them ([characterName]), `Kanji`, `Hanzi` or
  /// `Hanja`, and any other as it is named.
  String sectionTitle(String name) =>
      hasCharacters && name.trim().toLowerCase() == characterSection
      ? '${characterName[0].toUpperCase()}${characterName.substring(1)}'
      : name;

  /// Whether a character is a word like any other, as in Chinese: its card is
  /// then the same whichever section it is in, and [wordDictionary] can say
  /// what it means. A kanji or Hanja isn't: 食 the character is not 食 the
  /// word.
  bool get charactersAreWords => false;

  /// The Han characters of a word that can be given cards of their own, each
  /// once, with what the word says of them. The arguments are the word's
  /// fields, with their alternatives as saved. Empty by default, and for a
  /// word that has none but itself.
  List<WordCharacter> wordCharacters({
    required String word,
    String reading = '',
    String simplified = '',
    String traditional = '',
    String hanja = '',
    String kanji = '',
  }) => const [];

  /// What a bracketed [group] after [word], with no label to say, is in
  /// this language: `reading`, `simplified`, `traditional`, `hanja` or
  /// `kanji`, with its text. [language] is the lesson's full language, with
  /// its region. Null when this language doesn't recognize it.
  MapEntry<String, String>? classifyBracket(
    String group,
    String word,
    String language,
  ) => null;

  /// The pieces of a word's written [forms] that a learner comes to know
  /// word by word, such as the Chinese characters of 安心 or the Hanja of 학생
  /// (學生). New cards come first when their pieces are in words already
  /// reviewed (the study queue's `pickNewCards`), so that 安心 comes after
  /// 安静 and 小心. Those of a sentence say whether it has only known ones.
  /// Empty by default: new cards are shuffled.
  Set<String> knownPieces(Iterable<String> forms) => const {};

  /// Whether words of this language have [knownPieces]. One word can still
  /// have none: a Korean word without Hanja.
  bool get hasKnownPieces => false;

  /// What [knownPieces] are called, as *Regroup words* names its lessons
  /// (`New characters`), unless [someWordsLackPieces].
  String get knownPiecesName => 'pieces';

  /// Whether many words have no [knownPieces], as native Korean words have
  /// no Hanja. *Regroup words* puts them with the words of new pieces, so it
  /// then names those lessons `New`, not after the pieces.
  bool get someWordsLackPieces => false;

  /// Other forms of [word] to look for when marking it in an example
  /// sentence, such as the stem of a Korean `-다` word.
  Iterable<String> wordStems(String word) => const [];

  /// A pattern that finds [word] as it is inflected in a sentence, when it
  /// isn't there as written: `먹어요` for Korean `먹다`, `食べました` for
  /// Japanese `食べる`. Null when this language has no such rules for
  /// [word]; the learner then marks the word with `**` by hand.
  RegExp? inflectedForms(String word) => null;

  /// How to find [form], one way a word is written, in the sentences review
  /// cards have shown (`SentenceWords`): a sentence has it when any of these
  /// finds it. A new word found there comes first among new cards, and goes
  /// in the *Seen* lessons of *Regroup words* (#584), so a miss costs little,
  /// while a false match puts a word first that the learner hasn't met: rules
  /// here are stricter than [inflectedForms], which marks a word in a
  /// sentence known to have it. By default, the whole word, ignoring case.
  Iterable<WordInSentence> findInSentences(String form) => [
    if (form.trim().isNotEmpty) WordInSentence.wholeWord(form),
  ];

  /// The forms of [word], a word of a search query or document, that search
  /// treats as the same word: the word itself, and for Korean its stem with
  /// endings and particles removed. A query finds a word when one of its
  /// forms is one of the word's. [inDocument] is whether [word] is from a
  /// document rather than a query: Korean then also restores the dictionary
  /// stems of irregular verbs, which over-generates, and French gives only the
  /// word, since the query has the forms.
  Set<String> searchVariants(String word, {bool inDocument = false}) => {word};

  /// [query], a search in lowercase, as its words are looked for one by one
  /// in text of this language: French leaves out the pronoun of `se lever`.
  /// Only used with [searchesOnlyOwnText]. By default the same.
  String searchQuery(String query) => query;

  /// Whether [searchVariants] is only for text known to be in this language.
  /// By default it is used for every text, whatever its language, since it only
  /// changes words in this language's script (Hangul). A language that shares
  /// its letters with others, such as French, would change theirs too.
  bool get searchesOnlyOwnText => false;

  /// Whether [a] and [b], two different ways of writing words of this
  /// language (or two of their readings), are forms of one word: a Korean
  /// stem's conjugations (아름답다, 아름답고), a Japanese verb's (食べる,
  /// 食べました), a Chinese word and its reduplication (看, 看看). The merge
  /// picker, Find duplicates and the search of words call such a word a
  /// *similar word* (#517). False by default: a language without such rules
  /// only has words spelled the same.
  bool areWordForms(String a, String b) => false;

  /// Whether a word's reading is also a way of writing it, as kana is for
  /// Japanese: then a word written in its reading (すし) is matched with a
  /// word read that way (寿司, read すし), and a typed reading finds it.
  bool get readingIsWritten => false;

  /// Keys that group [text], a way a word is written, with its other forms
  /// ([areWordForms]) when looking for likely duplicates: two words are only
  /// compared there when they share a key, so forms of one word must share
  /// one. [text] is in lowercase. By default, its first two characters.
  Iterable<String> wordFormKeys(String text) =>
      text.isEmpty ? const [] : [String.fromCharCodes(text.runes.take(2))];

  /// Whether cards show the optional romanization and IPA lines.
  bool get hasPronunciationLine => false;

  /// Lines describing this language's reading and form fields, for the AI
  /// prompt that lists a lesson's words from its text. Empty when it has
  /// none.
  String get aiLessonWordFields => '';

  /// Lines describing this language's reading and form fields, for the AI
  /// prompt that reads a lesson's `## Vocabulary` section. Empty when it has
  /// none.
  String get aiSectionWordFields => '';

  /// What the AI is told about this language's fields when it suggests
  /// vocabulary YAML for a lesson in [language] (with its region): an
  /// instruction for the prose, and the field's line in the YAML example.
  ({String instruction, String yaml}) aiVocabularyYamlFields(String language) =>
      (instruction: '', yaml: '');

  /// What the AI is told about this language's fields when it suggests a
  /// word's other sense as a new word (#377), beside `reading`: an
  /// instruction for the prose, and the field's line in the YAML example
  /// (indented for `new_word:`) and its key in the JSON example.
  ({String instruction, String yaml, Map<String, String> json})
  get aiNewWordFields => (instruction: '', yaml: '', json: const {});

  /// The reading and forms an AI chat may fill in for [word], of a lesson in
  /// [language] (with its region), when they are empty, by the name `VocabSource.formFields` gives them, each with when a
  /// word has it and how it is written. Empty by default: an empty reading
  /// is not a gap in a language whose spelling shows it.
  Map<String, String> aiEntryFields(String word, String language) => const {};

  /// A pair of words that are easy to confuse, shown as an example in the
  /// AI prompt for similar meanings, such as `크다 "big" versus 넓다 "wide"`.
  /// Null when the language has none.
  String? get aiSimilarMeaningExample => null;

  /// The follow-up questions the AI chats offer about this language's words
  /// besides those every language gets, and what the AI is told about it.
  /// Null for a language without its own: it gets the neutral ones
  /// (`NeutralAiQuestions`).
  LanguageAiQuestions? get aiQuestions => null;

  /// The roots [word] shares with its other forms, each with what was taken
  /// off to get it ('' for the word itself), for pointing out an AI-suggested
  /// word that is another form of one the learner has (공부 for 공부하다).
  /// [word] has no spaces. Empty for a language without such forms.
  Iterable<(String root, String suffix)> wordRoots(String word) => const [];

  /// Whether two different words that share a root, taken off as [a] and [b]
  /// ([wordRoots]), are forms of each other.
  bool formsOfEachOther(String a, String b) => false;

  /// Every language with rules of its own.
  static List<LanguageSupport> get all => _languages;
}

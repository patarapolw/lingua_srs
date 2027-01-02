import '../../models/vocab_item.dart';
import '../../services/dictionary/tag_dictionary.dart';
import '../language_ai_questions.dart';
import '../language_support.dart';
import '../word_characters.dart';
import '../word_in_sentence.dart';
import 'japanese_ai_questions.dart';
import 'japanese_conjugation.dart';
import 'japanese_sentence_forms.dart';
import 'jmdict/jmdict_view.dart';
import 'romaji_input.dart';
import '../reading_input.dart';

/// Japanese: kana readings of words written in kanji, and the kanji of words
/// written in kana.
class JapaneseSupport extends LanguageSupport {
  const JapaneseSupport() : super.withCode('ja');

  /// Whether [text] has hiragana or katakana in it.
  static bool isWrittenIn(String text) => Scripts.kana.hasMatch(text);

  /// Romaji typed in a reading card's answer turns into kana as it is
  /// typed (`taberu` is `たべる`).
  @override
  ReadingInput get readingInput => const RomajiInput();

  /// A typed reading is compared in hiragana, so katakana typed for it is
  /// right too (しょく for ショク), and without the dot that marks where a
  /// kun'yomi's okurigana starts (のむ for の.む), as well as without case,
  /// spaces and punctuation.
  @override
  String normalizeReading(String reading) =>
      super.normalizeReading(toHiragana(reading));

  /// A kun'yomi with a dot before its okurigana is right typed whole or as
  /// the part the kanji is read (た.べる as たべる or た).
  @override
  Iterable<String> readingForms(String reading) => [
    reading,
    if (reading.contains('.')) reading.substring(0, reading.indexOf('.')),
  ];

  /// [text] with its katakana as hiragana (ショク as しょく); the long vowel
  /// mark ー and everything else as it is.
  static String toHiragana(String text) => String.fromCharCodes(
    text.runes.map(
      (rune) => rune >= 0x30a1 && rune <= 0x30f6 ? rune - 0x60 : rune,
    ),
  );

  /// Words all in kanji read as Chinese.
  @override
  LessonExample lessonExample(String language) => const LessonExample(
    school: '学校 (がっこう)',
    schoolSentence: '学校に行きます。',
    student: '学生 (がくせい)',
    go: '行く (いく)',
    goSentence: '公園に行きます。',
    kanji: '食 (ショク, た.べる) - eat, food',
  );

  @override
  Set<String> get detectedAs => const {'ja', 'zh'};

  @override
  TagDictionary wordDictionary(String language) => JmdictDictionary();

  /// JMdict makes lessons of the words that have the tags picked
  /// ([JmdictView]).
  @override
  List<ImportFormat> importFormats(String language) => const [
    ImportFormat.dictionary(name: 'JMdict', generate: JmdictView.open),
  ];

  @override
  Set<WordForm> get formFields => const {WordForm.reading, WordForm.kanji};

  @override
  String get hanCharactersForm => 'kanji';

  @override
  bool get hasCharacters => true;

  @override
  Set<String> get oldCharacterSections => const {'kanji', '漢字'};

  @override
  bool get hasKanjiReadings => true;

  @override
  String get characterName => 'kanji';

  /// The kanji of a word and of its kanji forms. A word doesn't say whether
  /// it reads a kanji by its on'yomi or kun'yomi, except a verb or
  /// い-adjective of one kanji and its ending: 食べる (たべる) gives た.べる.
  /// Those like 愛する, 感じる and 訳す are left out, as most have the
  /// on'yomi.
  @override
  List<WordCharacter> wordCharacters({
    required String word,
    String reading = '',
    String simplified = '',
    String traditional = '',
    String hanja = '',
    String kanji = '',
  }) => WordCharacter.distinct([
    for (final character in WordCharacter.hanOf(word))
      WordCharacter(character, kunyomi: _kunyomiOf(word, reading)),
    for (final form in VocabItem.variantsOf(kanji))
      for (final character in WordCharacter.hanOf(form))
        WordCharacter(character, kunyomi: _kunyomiOf(form, word)),
  ]);

  static String _kunyomiOf(String written, String reading) {
    final word = written.trim();
    final read = VocabItem.variantsOf(reading).firstOrNull ?? '';
    final ending = _oneKanji.firstMatch(word)?[1];
    if (ending == null ||
        _oftenOnyomi.hasMatch(read) ||
        !const JapaneseAiQuestions().looksLikeVerbOrAdjective(word) ||
        !read.endsWith(ending) ||
        read.length == ending.length) {
      return '';
    }
    return '${read.substring(0, read.length - ending.length)}.$ending';
  }

  /// One kanji and the ending of a verb or い-adjective of its own: 書く,
  /// 食べる, 集まる, 新しい, 捕まえる. A longer one, or another before it,
  /// is mostly a phrase or a word added on (丸くなる, 皮をはぐ).
  static final _oneKanji = RegExp(
    r'^\p{Script=Han}('
    '[うくぐすつぬぶむるい]'
    '|(?![をと])[ぁ-ん][うくぐすつぶむるい]'
    '|[かがこさざたばまやらわ][えめれ]る'
    r')$',
    unicode: true,
  );

  /// Readings whose stem is often the on'yomi: 感じる, 訳す (やく), 対す
  /// (たい), 課す (か); and what is added to a noun: 汗ばむ, 通ぶる. Some
  /// kun'yomi end so too (隠す), and are left out with them.
  static final _oftenOnyomi = RegExp(
    r'[すずじ]る$|[いうくつっゃゅょん]す$|^[^おけさただほま]す$|です$|ばむ$|ぶる$',
  );

  @override
  String get ttsHint => 'e.g. みっつ for 3つ';

  @override
  String get aiLessonWordFields =>
      '- "reading": the kana reading of a word written in kanji.\n'
      '- "kanji": for a word usually written in kana, its most common '
      'kanji form, when it has one.\n';

  @override
  String get aiSectionWordFields =>
      '- "reading": the kana reading, when the section gives it.\n'
      '- "kanji": the kanji of a word written in kana, when the section '
      'gives them.\n';

  /// How a word is written: in kanji with its kana `reading`, or in kana,
  /// as it is usually written, with its most common kanji form (#357).
  static const _aiWriting =
      'Write each word as it is usually written: in kanji, with its kana '
      '`reading`, or in kana when it is usually written in kana, with its '
      'most common kanji form as `kanji` when it has one. ';

  @override
  ({String instruction, String yaml}) aiVocabularyYamlFields(String language) =>
      (
        instruction: _aiWriting,
        yaml: '      reading: "..."\n      kanji: "..."\n',
      );

  @override
  ({String instruction, String yaml, Map<String, String> json})
  get aiNewWordFields => (
    instruction: '$_aiWriting`kanji` is for a word written in kana only. ',
    yaml: '  kanji: "..."\n',
    json: const {'kanji': '...'},
  );

  /// The kana of a word with kanji in it, or the kanji of one in kana.
  @override
  Map<String, String> aiEntryFields(String word, String language) =>
      Scripts.han.hasMatch(word)
      ? const {'reading': 'the kana reading of the whole word'}
      : const {
          'kanji':
              'its most common kanji form, when learners meet it, also if kana '
              'is as common or more so (寿司 for すし, 可愛い for かわいい). '
              'Only a form hardly seen today is left out (其処 for そこ), '
              'and that of a loanword',
        };

  @override
  LanguageAiQuestions get aiQuestions => const JapaneseAiQuestions();

  /// Verbs (godan, ichidan, する, 来る) and い-adjectives in their
  /// conjugated forms ([JapaneseConjugation]).
  @override
  RegExp? inflectedForms(String word) => JapaneseConjugation.patternOf(word);

  /// By its plain text or conjugated, and a short word in kana only where it
  /// looks like a word of its own ([JapaneseSentenceForms]).
  @override
  Iterable<WordInSentence> findInSentences(String form) =>
      JapaneseSentenceForms.of(form);

  /// A verb or い-adjective and one of its conjugated forms ([JapaneseConjugation]),
  /// written alike: 食べる and 食べました, たべる and たべました.
  @override
  bool areWordForms(String a, String b) =>
      JapaneseConjugation.isFormOf(a, b) || JapaneseConjugation.isFormOf(b, a);

  /// Kana is how a word is read and also a way to write it.
  @override
  bool get readingIsWritten => true;

  /// A word in kanji to its kana `reading` (食べる to たべる), or a word
  /// written in kana that has its `kanji`, from the kanji to the word
  /// (寿司 to すし).
  @override
  ({String front, String answer})? readingCardOf({
    required String word,
    required String reading,
    String kanji = '',
    String hanja = '',
  }) =>
      super.readingCardOf(word: word, reading: reading) ??
      super.readingCardOf(word: kanji, reading: word);

  /// Besides the first two characters, a word that starts with kanji and
  /// goes on in kana is grouped by those kanji, the part its conjugated forms
  /// keep: 食べる and 食べました by 食, 見る and 見ました by 見.
  @override
  Iterable<String> wordFormKeys(String text) => {
    ...super.wordFormKeys(text),
    if (_leadingKanji.firstMatch(text) case final match?) match.group(1)!,
  };

  static final _leadingKanji = RegExp(
    r'^([\p{Script=Han}々]+)\p{Script=Hiragana}',
    unicode: true,
  );

  /// As dictionaries write them: on'yomi in katakana, kun'yomi in hiragana,
  /// with a dot or hyphen at the okurigana (`ショク, た.べる`).
  @override
  ({String onyomi, String kunyomi})? kanjiReadings(String text) {
    final readings = [
      for (final part in text.split(RegExp(r'[/／;；、,，]')))
        if (part.trim().isNotEmpty) part.trim(),
    ];
    if (readings.isEmpty || !readings.every(_kanjiReading.hasMatch)) {
      return null;
    }
    String join(Iterable<String> readings) =>
        readings.join(VocabItem.variantsSeparator);
    return (
      onyomi: join(readings.where((r) => !_hiragana.hasMatch(r))),
      kunyomi: join(readings.where(_hiragana.hasMatch)),
    );
  }

  static final _kanjiReading = RegExp(
    r'^[\p{Script=Hiragana}\p{Script=Katakana}ー.・-]+$',
    unicode: true,
  );
  static final _hiragana = RegExp(r'\p{Script=Hiragana}', unicode: true);

  /// Kana alone is the reading of a word (`寿司 (すし)`); kanji after a word
  /// written in kana are its kanji (`すし (寿司)`).
  @override
  MapEntry<String, String>? classifyBracket(
    String group,
    String word,
    String language,
  ) {
    final latin = Scripts.latin.hasMatch(group);
    if (Scripts.kana.hasMatch(group) && !Scripts.han.hasMatch(group)) {
      return latin ? null : MapEntry('reading', group);
    }
    if (!Scripts.han.hasMatch(word) && Scripts.han.hasMatch(group) && !latin) {
      return MapEntry('kanji', group);
    }
    return null;
  }
}

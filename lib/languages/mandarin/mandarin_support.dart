import '../../models/vocab_item.dart';
import '../../services/dictionary/wiktionary/wiktionary_dictionary.dart';
import '../language_ai_questions.dart';
import '../language_support.dart';
import '../pleco/pleco_variety.dart';
import '../reading_check.dart';
import '../reading_style.dart';
import '../word_characters.dart';
import '../word_in_sentence.dart';
import 'chinese_ai_questions.dart';
import 'pinyin.dart';
import 'pinyin_check.dart';
import 'tone_colors.dart';
import 'wiktionary/mandarin_wiktionary_lessons.dart';

/// Mandarin Chinese: pinyin readings, and Simplified and Traditional forms.
class MandarinSupport extends LanguageSupport {
  const MandarinSupport() : super.withCode('zh');

  /// Support for a language that builds on Mandarin's ([CantoneseSupport]).
  const MandarinSupport.withCode(super.code) : super.withCode();

  /// `zh` is Chinese, and so is `cmn`, Mandarin.
  @override
  Set<String> get aliases => const {'cmn'};

  /// Mandarin is a language to switch to per region: `zh-cn` for the
  /// Mainland, `zh-tw` for Taiwan, `zh-sg` for Singapore (`zh-Hans-SG`,
  /// `cmn-SG`). Without a region, Traditional characters (`zh-Hant`) are
  /// Taiwan's and the rest (plain `zh`, `zh-Hans`, `cmn`) the Mainland's.
  /// Cantonese ([isCantonese]) is a language of its own, `yue`.
  @override
  String switchKey(String language) {
    if (isCantonese(language)) return 'yue';
    final subtags = language.trim().toLowerCase().split(RegExp(r'[-_]'));
    final region = subtags.skip(1).where(_region.hasMatch).firstOrNull;
    if (region != null) return 'zh-$region';
    return subtags.contains('hant') ? 'zh-tw' : 'zh-cn';
  }

  /// Mandarin's regions share one text of AI instructions, `zh`: how the
  /// learner wants characters and tones explained fits every region.
  /// Cantonese (`yue`) keeps its own.
  @override
  String aiInstructionsKey(String switchKey) =>
      switchKey == 'yue' ? switchKey : code;

  /// A region subtag: two letters (`tw`) or three digits (`419`).
  static final _region = RegExp(r'^([a-z]{2}|\d{3})$');

  /// Whether [language], a `zh` tag, is Cantonese: `zh-yue`, or the
  /// Chinese of Hong Kong or Macau (`zh-HK`, `zh-Hant-MO`), whose voices are
  /// Cantonese.
  static bool isCantonese(String language) {
    final subtags = language.trim().toLowerCase().split(RegExp(r'[-_]'));
    return subtags
        .skip(1)
        .any((tag) => const {'yue', 'hk', 'mo'}.contains(tag));
  }

  /// Whether [text] has Han characters in it.
  static bool isWrittenIn(String text) => Scripts.han.hasMatch(text);

  /// Whether [language] is written in Traditional characters by default:
  /// `zh-TW`, `zh-HK`, `zh-MO` and `zh-Hant`.
  static bool isTraditional(String language) =>
      RegExp(r'^zh[-_](tw|hk|mo|hant)').hasMatch(language.toLowerCase());

  /// Pinyin is the reading; a word's Jyutping and Zhuyin (Bopomofo) are
  /// other forms, offered but not shown until they have text (#566).
  @override
  Set<WordForm> get formFields => const {
    WordForm.reading,
    WordForm.simplified,
    WordForm.traditional,
    WordForm.jyutping,
    WordForm.zhuyin,
  };

  /// Its pinyin, and its characters in the script the region doesn't use.
  @override
  Map<String, String> aiEntryFields(String word, String language) => {
    'reading':
        'its pinyin, with tone marks, as this whole word is read (音乐 is '
        'yīnyuè, not yīnlè)',
    if (isTraditional(language))
      'simplified': aiSimplifiedField
    else
      'traditional':
          'how it is written in Traditional characters, whenever that '
          'differs from the word as saved (學生 for 学生)',
  };

  /// What the AI is told of the `simplified` of a word in Traditional
  /// characters ([aiEntryFields]), in Mandarin and Cantonese.
  static const aiSimplifiedField =
      'how it is written in Simplified characters, whenever that differs '
      'from the word as saved (学生 for 學生)';

  @override
  LessonExample lessonExample(String language) => isTraditional(language)
      ? const LessonExample(
          school: '學校 (xuéxiào)',
          schoolSentence: '我去學校。',
          student: '學生 (xuésheng)',
          go: '去 (qù)',
          goSentence: '我去公園。',
        )
      : const LessonExample(
          school: '学校 (xuéxiào)',
          schoolSentence: '我去学校。',
          student: '学生 (xuésheng)',
          go: '去 (qù)',
          goSentence: '我去公园。',
        );

  @override
  Set<String> get detectedAs => const {'zh'};

  @override
  String get readingLabel => 'Pinyin';

  @override
  String get readingHint => 'e.g. xuésheng';

  @override
  String get ttsHint => 'e.g. 三个 for 3个';

  @override
  String get readingKey => 'pinyin';

  @override
  WiktionaryDictionary wordDictionary(String language) => WiktionaryDictionary(
    MandarinWiktionaryLessons(switchKey(language)),
    readings: 'pinyin',
    examples: 'foods, medicine or chengyu',
  );

  /// Pleco's flashcard exports ([PlecoVariety]), and Wiktionary, which makes
  /// lessons of the words that have the tags picked ([WiktionaryDictionary]),
  /// in the characters of the region.
  @override
  List<ImportFormat> importFormats(String language) => [
    ...PlecoVariety.of(language).importFormats,
    wordDictionary(language).importFormat,
  ];

  /// The key a Cantonese reading is written under in a Mandarin lesson: it
  /// is kept as the word's Jyutping, not its reading.
  @override
  String get otherReadingKey => 'jyutping';

  /// Pinyin written with tone numbers (`xue2sheng5`, as Pleco and
  /// CC-CEDICT write it) is shown with tone marks (`xuésheng`). A reading
  /// with Han characters in it is shown as it is.
  @override
  String displayReading(String reading, String language) =>
      isWrittenIn(reading) ? reading : Pinyin.toToneMarks(reading);

  /// Pinyin with tone marks, or with tone numbers.
  @override
  ReadingOptions? get readingOptions => const ReadingOptions(
    tones: (example: 'xué', name: 'Tone marks'),
    otherTones: (example: 'xue2', name: 'Tone numbers'),
    toneColors: ToneColors.mandarin,
  );

  /// Pinyin's syllables ([Pinyin.parts]). A reading with Han characters in it
  /// is shown as it is.
  @override
  List<ReadingPart> readingParts(
    String reading,
    String language,
    ReadingStyle style,
  ) => isWrittenIn(reading)
      ? [(text: reading, tone: null)]
      : Pinyin.parts(reading, numbers: style.otherTones);

  /// Pinyin, typed with tone numbers, is checked syllable by syllable
  /// ([PinyinCheck.check]). A reading with Han characters in it is compared
  /// whole, as in any language.
  @override
  ReadingCheck? checkReading(
    String typed,
    String answer, {
    required String language,
    String word = '',
  }) => isWrittenIn(answer)
      ? super.checkReading(typed, answer, language: language)
      : PinyinCheck.check(typed, answer, word: word);

  /// Tone numbers typed in pinyin show as tone marks.
  @override
  String? typedReadingPreview(String typed, String language) =>
      PinyinCheck.preview(typed);

  @override
  LanguageAiQuestions? get aiQuestions => const ChineseAiQuestions();

  /// A word and its reduplication ([reduplicates]), written in characters
  /// or in pinyin without tones: 看 and 看看, kàn and kànkan.
  @override
  bool areWordForms(String a, String b) {
    final x = _plain(a), y = _plain(b);
    return x.isNotEmpty &&
        y.isNotEmpty &&
        x != y &&
        (reduplicates(x, y) || reduplicates(y, x));
  }

  /// Besides the first two characters, a reduplicated word is grouped by
  /// the word it repeats: 看看, 看一看 and 看了看 with 看, 高高兴兴 with 高兴,
  /// 研究研究 with 研究.
  @override
  Iterable<String> wordFormKeys(String text) => {
    ...super.wordFormKeys(text),
    ..._bases(text.replaceAll(RegExp(r'\s+'), '')),
  };

  /// Whether [form] is [word] reduplicated: AA (看看), ABAB (研究研究), AABB
  /// (高高兴兴), A一A (看一看) and A了A (看了看); in pinyin, with `yi` and
  /// `le` between. A particle alone after the word (看了, 看过, 看着) is
  /// not: too many other words end in the same character.
  static bool reduplicates(String word, String form) {
    if (word.isEmpty || form.length <= word.length) return false;
    if (form == word + word) return true;
    final middles = isWrittenIn(word) ? const ['一', '了'] : const ['yi', 'le'];
    for (final middle in middles) {
      if (form == '$word$middle$word') return true;
    }
    final chars = word.runes.toList();
    for (var i = 1; i < chars.length; i++) {
      final a = String.fromCharCodes(chars.take(i));
      final b = String.fromCharCodes(chars.skip(i));
      if (form == '$a$a$b$b') return true;
    }
    return false;
  }

  /// The words [form], in characters, may repeat ([reduplicates]).
  static Iterable<String> _bases(String form) sync* {
    final chars = form.runes.map(String.fromCharCode).toList();
    final n = chars.length;
    if (n >= 2 && n.isEven) {
      final half = chars.sublist(0, n ~/ 2).join();
      if (half == chars.sublist(n ~/ 2).join()) yield half;
    }
    if (n >= 3 && n.isOdd && const {'一', '了'}.contains(chars[n ~/ 2])) {
      final side = chars.sublist(0, n ~/ 2).join();
      if (side == chars.sublist(n ~/ 2 + 1).join()) yield side;
    }
    if (n == 4 && chars[0] == chars[1] && chars[2] == chars[3]) {
      yield '${chars[0]}${chars[2]}';
    }
  }

  /// [text] as [areWordForms] compares it: characters without spaces, or
  /// pinyin without tones ([Pinyin.toneless]).
  static String _plain(String text) => isWrittenIn(text)
      ? text.replaceAll(RegExp(r'\s+'), '')
      : Pinyin.toneless(text);

  /// Han characters alone are the word's other form: Traditional in a
  /// Simplified lesson, Simplified in a Traditional one ([isTraditional]).
  /// Latin letters with tone marks or tone numbers are its pinyin.
  @override
  MapEntry<String, String>? classifyBracket(
    String group,
    String word,
    String language,
  ) {
    if (_onlyHan.hasMatch(group)) {
      return MapEntry(
        isTraditional(language) ? 'simplified' : 'traditional',
        group,
      );
    }
    if (_pinyin.hasMatch(group) && _tone.hasMatch(group)) {
      return MapEntry('reading', group);
    }
    return null;
  }

  @override
  String get aiLessonWordFields =>
      '- "reading": the pinyin, with tone marks.\n'
      '- "simplified" and "traditional": the word\'s Simplified and '
      'Traditional Chinese forms.\n';

  @override
  String get aiSectionWordFields =>
      '- "reading": the pinyin, with tone marks, when the section gives '
      'it.\n'
      '- "simplified" and "traditional": the word\'s Simplified and '
      'Traditional Chinese forms, when the section gives them.\n';

  @override
  ({String instruction, String yaml}) aiVocabularyYamlFields(String language) =>
      (
        instruction:
            'Give every word its `pinyin` with tone marks, written in the '
            '${_aiScript(language)} characters the lesson uses. ',
        yaml: '      pinyin: "..."\n',
      );

  @override
  bool get hasCharacters => true;

  /// `漢字` too: Taiwan and Hong Kong write it so, where the Mainland writes
  /// `汉字`.
  @override
  Set<String> get oldCharacterSections => const {'hanzi', '汉字', '漢字'};

  @override
  String get characterName => 'Hanzi';

  @override
  bool get charactersAreWords => true;

  /// The characters of a word of several, each with its syllable of the
  /// reading and its other form.
  @override
  List<WordCharacter> wordCharacters({
    required String word,
    String reading = '',
    String simplified = '',
    String traditional = '',
    String hanja = '',
    String kanji = '',
  }) {
    final characters = WordCharacter.hanOf(word);
    if (characters.length < 2) return const [];
    List<String>? matching(List<String>? parts) =>
        parts?.length == characters.length ? parts : null;
    List<String>? formOf(String form) => matching(
      WordCharacter.hanOf(VocabItem.variantsOf(form).firstOrNull ?? ''),
    );
    final syllables = matching(
      readingSyllables(VocabItem.variantsOf(reading).firstOrNull ?? ''),
    );
    final simple = formOf(simplified);
    final full = formOf(traditional);
    String other(List<String>? form, int at) =>
        form == null || form[at] == characters[at] ? '' : form[at];
    return WordCharacter.distinct([
      for (final (at, character) in characters.indexed)
        WordCharacter(
          character,
          reading: syllables?[at] ?? '',
          simplified: other(simple, at),
          traditional: other(full, at),
        ),
    ]);
  }

  /// The syllables of [reading], a word's, or null when it doesn't split into
  /// them. One in the neutral tone is empty: 生 in xuésheng is shēng by
  /// itself, which the word doesn't say.
  List<String>? readingSyllables(String reading) {
    final syllables = <String>[];
    for (final part in Pinyin.toToneMarks(reading).split(_notPinyin)) {
      if (part.isEmpty) continue;
      final split = Pinyin.syllables(part);
      if (split == null) return null;
      syllables.addAll([
        for (final syllable in split)
          Pinyin.toneOf(syllable) == 5 ? '' : syllable.toLowerCase(),
      ]);
    }
    return syllables;
  }

  static final _notPinyin = RegExp(r'[^\p{L}\p{M}]+', unicode: true);

  /// The Han characters of [forms], a word's simplified and traditional
  /// forms among them: a learner knows a character once a word with it was
  /// reviewed, so new words of known characters come first.
  @override
  bool get hasKnownPieces => true;

  @override
  String get knownPiecesName => 'characters';

  @override
  Set<String> knownPieces(Iterable<String> forms) => {
    for (final form in forms)
      for (final match in Scripts.han.allMatches(form)) match[0]!,
  };

  /// By its plain text, as Chinese has no spaces or inflection. A word of one
  /// character is not looked for: most of the time the character is only
  /// part of another word, as 人 is in 人民.
  @override
  Iterable<WordInSentence> findInSentences(String form) => [
    if (form.trim().runes.length > 1) WordInSentence.text(form),
  ];

  /// Which characters a Chinese lesson is written in, from any subtag of
  /// its language tag: traditional for Taiwan, Hong Kong, Macau and `Hant`,
  /// else simplified.
  static String _aiScript(String language) {
    final parts = language.toLowerCase().split(RegExp(r'[-_]')).skip(1);
    return parts.any(const {'tw', 'hk', 'mo', 'hant'}.contains)
        ? 'traditional'
        : 'simplified';
  }

  static final _onlyHan = RegExp(r'^[\p{Script=Han}\s]+$', unicode: true);

  // Pinyin has tone marks or tone numbers: `xuésheng`, `xue2sheng5`.
  static final _pinyin = RegExp(
    r"^[a-zA-ZāáǎàēéěèīíǐìōóǒòūúǔùǖǘǚǜüĀÁǍÀĒÉĚÈĪÍǏÌŌÓǑÒŪÚǓÙÜ1-5\s'·-]+$",
  );
  static final _tone = RegExp(
    r'[āáǎàēéěèīíǐìōóǒòūúǔùǖǘǚǜĀÁǍÀĒÉĚÈĪÍǏÌŌÓǑÒŪÚǓÙ]|[a-zü][1-5]',
  );
}

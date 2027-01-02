import 'package:unorm_dart/unorm_dart.dart' as unorm;

import '../../models/vocab_item.dart';
import '../language_ai_questions.dart';
import '../../services/dictionary/tag_dictionary.dart';
import '../language_support.dart';
import '../word_characters.dart';
import '../word_in_sentence.dart';
import 'korean_ai_questions.dart';
import 'korean_sentence_forms.dart';
import 'korean_text_search.dart';
import 'korean_word_forms.dart';
import 'krdict/krdict_lessons.dart';
import 'krdict/krdict_view.dart';

/// Korean: a word's Hangul is how it is read, and its Hanja how a
/// Sino-Korean word is written.
class KoreanSupport extends LanguageSupport {
  const KoreanSupport() : super.withCode('ko');

  /// Whether [text] has Hangul in it.
  static bool isWrittenIn(String text) => Scripts.hangul.hasMatch(text);

  @override
  TagDictionary wordDictionary(String language) => KrdictDictionary();

  /// The Korean Basic Dictionary makes lessons of the words that have the
  /// tags picked ([KrdictView]).
  @override
  List<ImportFormat> importFormats(String language) => const [
    ImportFormat.dictionary(
      name: KrdictLessons.folder,
      generate: KrdictView.open,
    ),
  ];

  @override
  LessonExample lessonExample(String language) => const LessonExample(
    school: '학교',
    schoolSentence: '저는 학교에 가요.',
    student: '학생 (學生)',
    go: '가다',
    goSentence: '공원에 가요.',
  );

  @override
  Set<String> get detectedAs => const {'ko'};

  @override
  Set<WordForm> get formFields => const {WordForm.hanja};

  /// Hangul is its own reading; a word with Hanja, Latin letters or digits
  /// in it has another (學生 is 학생, 3개 is 세 개).
  @override
  bool hasReading(String word) =>
      _hanja.hasMatch(word) ||
      Scripts.latin.hasMatch(word) ||
      _digits.hasMatch(word);

  /// The Hangul of a word that has another reading ([hasReading]), and the
  /// Hanja of one written without.
  @override
  Map<String, String> aiEntryFields(String word, String language) => {
    if (hasReading(word)) 'reading': 'how it is read, in Hangul',
    if (!_hanja.hasMatch(word))
      'hanja':
          'the Hanja of a Sino-Korean word, for the sense of its meaning. '
          'Write the whole word, with any native part in Hangul (運動하다 '
          'for 운동하다, 父母님 for 부모님). Each character must be read as '
          'the word is. Native words and loanwords have none: give no '
          'character of the same meaning (水 for 물) and no folk spelling',
  };

  static final _digits = RegExp(r'\p{Nd}', unicode: true);

  /// A Korean reading is written in Hangul; one in Latin letters alone is a
  /// romanization.
  @override
  bool isRomanized(String reading) =>
      Scripts.latin.hasMatch(reading) && !isWrittenIn(reading);

  /// A Korean word's Hanja to the word itself, its Hangul reading (學生 to
  /// 학생): the reverse of a Japanese word in kanji, since the word is
  /// written in Hangul and its Hanja is a form. A word written in Hanja
  /// with a `hangul` reading is asked as other languages ask theirs.
  @override
  ({String front, String answer})? readingCardOf({
    required String word,
    required String reading,
    String kanji = '',
    String hanja = '',
  }) =>
      super.readingCardOf(word: hanja, reading: word) ??
      super.readingCardOf(word: word, reading: reading);

  /// A Korean word's Hangul is how it is read, and its Hanja how it is
  /// written. The `hangul` field ([reading]) is always its reading; the word
  /// as written in a lesson ([word]) is its reading too unless it has Hanja
  /// in it, and then it is its form, as the `hanja` field is. It is compared
  /// under its reading, or its form if it has none.
  @override
  ({String key, String form, String reading}) wordIdentity({
    required String word,
    required String reading,
    required String hanja,
  }) {
    final wordIsForm = _hanja.hasMatch(word);
    final form = hanja.isNotEmpty
        ? hanja
        : wordIsForm
        ? word
        : '';
    final read = reading.isNotEmpty
        ? reading
        : wordIsForm
        ? ''
        : word;
    return (key: read.isNotEmpty ? read : form, form: form, reading: read);
  }

  /// Hanja (CJK ideographs).
  static final _hanja = RegExp(r'[\u3400-\u4DBF\u4E00-\u9FFF\uF900-\uFAFF]');

  @override
  String get hanCharactersForm => 'hanja';

  @override
  bool get hasCharacters => true;

  /// `漢字` too: 한자 written in Hanja, as a bare `漢字` label is Hanja
  /// ([hanCharactersForm]).
  @override
  Set<String> get oldCharacterSections => const {'hanja', '한자', '漢字'};

  @override
  String get characterName => 'Hanja';

  /// The Hanja of a word, each with its syllable of the Hangul: 學 in 학생
  /// (學生) is 학. The Hanja may stop at the root (`工夫` for 공부하다). A
  /// character is read as in this word, so 女 of 여자 is 여, not 녀.
  @override
  List<WordCharacter> wordCharacters({
    required String word,
    String reading = '',
    String simplified = '',
    String traditional = '',
    String hanja = '',
    String kanji = '',
  }) {
    if (WordCharacter.hanOf(word).isNotEmpty) {
      // Written in Hanja, with its Hangul as the reading.
      if (word.trim().runes.length < 2) return const [];
      return _hanjaOf(word, reading);
    }
    return WordCharacter.distinct([
      for (final form in VocabItem.variantsOf(hanja)) ..._hanjaOf(form, word),
    ]);
  }

  static List<WordCharacter> _hanjaOf(String form, String hangul) {
    final written = <String>[];
    // The Korean Basic Dictionary marks a character read unlike itself:
    // 諾 of 허락 (許諾▽) is 낙.
    final irregular = <int>{};
    for (final character in _charactersOf(form)) {
      if (character == '▽') {
        irregular.add(written.length - 1);
      } else {
        written.add(character);
      }
    }
    final read = _charactersOf(VocabItem.variantsOf(hangul).firstOrNull ?? '');
    final matches =
        written.length == read.length ||
        (written.length < read.length &&
            _afterRoot.hasMatch(read.skip(written.length).join()));
    return WordCharacter.distinct([
      for (final (at, character) in written.indexed)
        if (WordCharacter.hanOf(character).isNotEmpty)
          WordCharacter(
            character,
            reading:
                matches &&
                    !irregular.contains(at) &&
                    Scripts.hangul.hasMatch(read[at])
                ? _withoutLinkingS(read[at])
                : '',
          ),
    ]);
  }

  /// [text] without spaces, or the hyphen of an affix (`-권`).
  static List<String> _charactersOf(String text) => [
    for (final rune in text.runes)
      if (rune != 0x20 && rune != 0x2d) String.fromCharCode(rune),
  ];

  /// [syllable] without the ㅅ that joins it to the next word: 水 is 수, also
  /// in 호숫가. No Hanja's own reading ends in ㅅ.
  static String _withoutLinkingS(String syllable) {
    const firstSyllable = 0xac00, finals = 28, finalS = 19;
    final code = syllable.runes.first;
    return (code - firstSyllable) % finals == finalS
        ? String.fromCharCode(code - finalS)
        : syllable;
  }

  /// What a word adds to a root in Hanja, which its `hanja` can leave out.
  static final _afterRoot = RegExp(r'^(?:하다|되다|시키다|히)$');

  @override
  String get ttsHint => 'e.g. 세 개 for 3개';

  /// Han characters with no Latin letters, after a word: its Hanja.
  @override
  MapEntry<String, String>? classifyBracket(
    String group,
    String word,
    String language,
  ) {
    if (Scripts.han.hasMatch(group) && !Scripts.latin.hasMatch(group)) {
      return MapEntry('hanja', group);
    }
    return null;
  }

  /// The Hanja of [forms], a word's `hanja` field among them. Most have one
  /// Sino-Korean reading, so a reviewed 학생 (學生) teaches 學 as 학 in 학교
  /// (學校); the few with more (樂, 金) count as one piece. A native Korean
  /// word or a loanword has none.
  @override
  bool get hasKnownPieces => true;

  @override
  String get knownPiecesName => 'Hanja';

  @override
  bool get someWordsLackPieces => true;

  /// Korean keyboards type a character with several readings as a different
  /// code point for each (金 is U+91D1 as 김, U+F90A as 금), which NFC makes
  /// one again.
  @override
  Set<String> knownPieces(Iterable<String> forms) => {
    for (final form in forms)
      for (final match in Scripts.han.allMatches(form)) unorm.nfc(match[0]!),
  };

  /// The stem of a `-다` word (`먹` for `먹다`, found in `먹어요`), and the
  /// part before `하다` of a `-하다` verb (`공부` for `공부하다`).
  @override
  Iterable<String> wordStems(String word) => [
    if (word.endsWith('하다') && word.length > 2)
      word.substring(0, word.length - 2),
    if (word.endsWith('다') && word.length > 1)
      word.substring(0, word.length - 1),
  ];

  /// The first of [wordStems] with the Hangul after it.
  @override
  RegExp? inflectedForms(String word) {
    final stem = wordStems(word).firstOrNull;
    if (stem == null || stem.isEmpty) return null;
    return RegExp('${RegExp.escape(stem)}[가-힣]*');
  }

  /// From the start of a spaced word, with the particles or endings the word
  /// can take ([KoreanSentenceForms]): 가다 in 가요, not in 가방.
  @override
  Iterable<WordInSentence> findInSentences(String form) =>
      KoreanSentenceForms.of(form);

  @override
  Set<String> searchVariants(String word, {bool inDocument = false}) =>
      KoreanTextSearch.variants(word, expandIrregular: inDocument);

  /// Forms of one stem, with endings, particles and irregular conjugation
  /// taken off ([KoreanTextSearch.areVariants]).
  @override
  bool areWordForms(String a, String b) => KoreanTextSearch.areVariants(a, b);

  /// A word starting in Hangul is grouped by its first syllable without a
  /// final consonant, which keeps 듣다 with 들어; any other by its first two
  /// characters.
  @override
  Iterable<String> wordFormKeys(String text) {
    if (text.isEmpty) return const [];
    final first = text.runes.first;
    if (first < 0xAC00 || first > 0xD7A3) return super.wordFormKeys(text);
    final offset = first - 0xAC00;
    return [String.fromCharCode(0xAC00 + offset - offset % 28)];
  }

  @override
  bool get hasPronunciationLine => true;

  @override
  LanguageAiQuestions get aiQuestions => const KoreanAiQuestions();

  @override
  Iterable<(String root, String suffix)> wordRoots(String word) =>
      KoreanWordForms.roots(word);

  @override
  bool formsOfEachOther(String a, String b) =>
      KoreanWordForms.formsOfEachOther(a, b);

  @override
  String get aiLessonWordFields =>
      '- "hanja": the Hanja of a Sino-Korean word.\n';

  @override
  String get aiSectionWordFields =>
      '- "hanja": the Hanja of a Sino-Korean word, when the section '
      'gives it.\n';

  @override
  ({String instruction, String yaml}) aiVocabularyYamlFields(String language) =>
      (
        instruction:
            'Give a Sino-Korean word its `hanja`, and leave `hanja` out for a '
            'native Korean word. ',
        yaml: '      hanja: "..."\n',
      );

  @override
  String get aiSimilarMeaningExample => '크다 "big" versus 넓다 "wide"';
}

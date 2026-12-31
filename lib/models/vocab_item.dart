import 'package:uuid/uuid.dart';

import '../languages/language_support.dart';
import '../languages/word_characters.dart';

import 'sentence.dart';
import 'shared_vocab.dart';
import '../services/audio/tts_text.dart';
import 'srs_card.dart';

/// What a word's lesson file said about it when the file was last imported,
/// or when the word was last written to the file. Importing the file again
/// compares the file with this, to tell an edit made in the file from one
/// made in the app: only what changed in the file is taken from it.
class VocabSource {
  final String targetWord;
  final String translation;

  /// The entry's reading and other forms ([VocabItem.reading] and the
  /// rest), empty where the file had none.
  final String reading;
  final String simplified;
  final String traditional;
  final String hanja;
  final String kanji;
  final String variants;
  final String onyomi;
  final String kunyomi;
  final String pinyin;
  final String jyutping;
  final String zhuyin;
  final List<String> sectionPath;

  static const readingField = 'reading';
  static const simplifiedField = 'simplified';
  static const traditionalField = 'traditional';
  static const hanjaField = 'hanja';
  static const kanjiField = 'kanji';
  static const variantsField = 'variants';
  static const onyomiField = 'onyomi';
  static const kunyomiField = 'kunyomi';
  static const pinyinField = 'pinyin';
  static const jyutpingField = 'jyutping';
  static const zhuyinField = 'zhuyin';

  /// The names of the reading and form fields, as saved.
  static const formFields = [
    readingField,
    simplifiedField,
    traditionalField,
    hanjaField,
    kanjiField,
    variantsField,
    onyomiField,
    kunyomiField,
    pinyinField,
    jyutpingField,
    zhuyinField,
  ];

  /// The word's examples in the file, as [VocabItem.exampleKey] names them.
  final List<String> examples;

  /// Whether the file only named the word, and a dictionary gave the rest
  /// when it was imported. A meaning written in the file later is then an
  /// edit of this word, though the dictionary gave it an `id`.
  final bool fromDictionary;

  const VocabSource({
    required this.targetWord,
    required this.translation,
    this.reading = '',
    this.simplified = '',
    this.traditional = '',
    this.hanja = '',
    this.kanji = '',
    this.variants = '',
    this.onyomi = '',
    this.kunyomi = '',
    this.pinyin = '',
    this.jyutping = '',
    this.zhuyin = '',
    this.sectionPath = const [],
    this.examples = const [],
    this.fromDictionary = false,
  });

  Map<String, dynamic> toJson() => {
    'targetWord': targetWord,
    'translation': translation,
    if (fromDictionary) 'fromDictionary': true,
    if (reading.isNotEmpty) readingField: reading,
    if (simplified.isNotEmpty) simplifiedField: simplified,
    if (traditional.isNotEmpty) traditionalField: traditional,
    if (hanja.isNotEmpty) hanjaField: hanja,
    if (kanji.isNotEmpty) kanjiField: kanji,
    if (variants.isNotEmpty) variantsField: variants,
    if (onyomi.isNotEmpty) onyomiField: onyomi,
    if (kunyomi.isNotEmpty) kunyomiField: kunyomi,
    if (pinyin.isNotEmpty) pinyinField: pinyin,
    if (jyutping.isNotEmpty) jyutpingField: jyutping,
    if (zhuyin.isNotEmpty) zhuyinField: zhuyin,
    'sectionPath': sectionPath,
    'examples': examples,
  };

  static VocabSource? fromJson(Object? json) {
    if (json is! Map) return null;
    List<String> strings(Object? value) => [
      if (value is List)
        for (final item in value) item.toString(),
    ];
    return VocabSource(
      targetWord: json['targetWord'] as String? ?? '',
      translation: json['translation'] as String? ?? '',
      reading: json[readingField] as String? ?? '',
      simplified: json[simplifiedField] as String? ?? '',
      traditional: json[traditionalField] as String? ?? '',
      hanja: json[hanjaField] as String? ?? '',
      kanji: json[kanjiField] as String? ?? '',
      variants: json[variantsField] as String? ?? '',
      onyomi: json[onyomiField] as String? ?? '',
      kunyomi: json[kunyomiField] as String? ?? '',
      pinyin: json[pinyinField] as String? ?? '',
      jyutping: json[jyutpingField] as String? ?? '',
      zhuyin: json[zhuyinField] as String? ?? '',
      sectionPath: strings(json['sectionPath']),
      examples: strings(json['examples']),
      fromDictionary: json['fromDictionary'] == true,
    );
  }
}

class VocabItem {
  String id;
  bool idIsExplicit;
  String targetWord;
  String translation;

  /// How [targetWord] is read when its writing does not show it: the pinyin
  /// of a Chinese word, the kana of a Japanese one. Empty when not given.
  String reading;

  /// The simplified and traditional forms of a Chinese word, whichever of
  /// them [targetWord] is written in. Empty when not given.
  String simplified;
  String traditional;

  /// The Hanja a Korean word is written with (학생 is 學生). Empty when not
  /// given, as for a native Korean word.
  String hanja;

  /// The kanji a Japanese word written in kana is written with (すし is
  /// 寿司). Empty when not given.
  String kanji;

  /// Other ways the word is written, in any language: another spelling
  /// (colour for color, 자장면 for 짜장면) or a variant character (鮨 for
  /// 寿司). Empty when not given.
  String variants;

  /// The on'yomi and kun'yomi of a kanji entry ([isKanjiEntry]): its
  /// Chinese-derived readings in katakana (ショク) and its native Japanese
  /// ones in hiragana (た.べる), each with its alternatives. Empty when not
  /// given, as for every other word.
  String onyomi;
  String kunyomi;

  /// A reading in another system than the lesson's own [reading] (#566):
  /// the pinyin of a word in a Cantonese lesson, the Jyutping of one in a
  /// Mandarin lesson, and the Zhuyin (Bopomofo, ㄒㄩㄝˊ ㄕㄥ˙) of a Mandarin
  /// word. Each is read as its system is, whatever the lesson's language:
  /// pinyin's tone numbers as tone marks, Jyutping as written. Empty when
  /// not given.
  String pinyin;
  String jyutping;
  String zhuyin;
  String pos; // Part of speech or category (e.g. nouns, verbs, adjectives)
  List<String> sectionPath;
  List<String> sentenceIds; // Reference to sentences in the pool

  /// This word's own `**` marking of its pool sentences, by sentence id. The
  /// pool keeps sentences as plain text because one sentence can serve several
  /// words, each of which stresses a different part of it. A sentence with no
  /// entry here is shown as the pool has it.
  Map<String, SentenceEmphasis> sentenceEmphasis;

  /// What the lesson file said about this word when it was last imported.
  /// Null for a word added in the app, or imported before this was kept.
  VocabSource? source;

  /// Details and SRS cards shared by every VocabItem with the same [id].
  SharedVocab shared;

  /// The ids this entry had before it was merged into another word, so that
  /// importing its file again finds it by the id the file still gives it
  /// (#501), instead of bringing the merged word back.
  List<String> mergedFromIds;

  VocabItem({
    String? id,
    this.idIsExplicit = false,
    required this.targetWord,
    required this.translation,
    this.reading = '',
    this.simplified = '',
    this.traditional = '',
    this.hanja = '',
    this.kanji = '',
    this.variants = '',
    this.onyomi = '',
    this.kunyomi = '',
    this.pinyin = '',
    this.jyutping = '',
    this.zhuyin = '',
    required this.pos,
    List<String>? sectionPath,
    String? audioUrl,
    bool useAudio = true,
    String? ttsText,
    String notes = '',
    String disambiguation = '',
    List<String>? sentenceIds,
    Map<String, SentenceEmphasis>? sentenceEmphasis,
    this.source,
    SrsCard? cardTargetToNative,
    SrsCard? cardNativeToTarget,
    Map<CardDirection, SrsCard>? readingCards,
    List<String>? mergedFromIds,
  }) : id = id ?? const Uuid().v4(),
       mergedFromIds = mergedFromIds ?? [],
       sectionPath = sectionPath ?? (pos.isEmpty ? [] : [pos]),
       sentenceIds = sentenceIds ?? [],
       sentenceEmphasis = sentenceEmphasis ?? {},
       shared = SharedVocab(
         audioUrl: audioUrl,
         useAudio: useAudio,
         ttsText: ttsText,
         notes: notes,
         disambiguation: disambiguation,
         cardTargetToNative:
             cardTargetToNative ??
             SrsCard(
               direction: CardDirection.targetToNative,
               isEnabled: !isVerbOrAdjective(pos),
             ),
         cardNativeToTarget:
             cardNativeToTarget ??
             SrsCard(
               direction: CardDirection.nativeToTarget,
               isEnabled: isVerbOrAdjective(pos),
             ),
         readingCards: readingCards,
       );

  String? get audioUrl => shared.audioUrl;
  set audioUrl(String? v) {
    shared.setManual(SharedVocab.audioField, v);
  }

  bool get useAudio => shared.useAudio;
  set useAudio(bool v) => shared.useAudio = v;

  /// The recording to play, or null when there is none or it is switched off.
  String? get playableAudioUrl {
    final url = audioUrl?.trim();
    return useAudio && url != null && url.isNotEmpty ? url : null;
  }

  String? get ttsText => shared.ttsText;
  set ttsText(String? v) {
    shared.setManual(SharedVocab.ttsField, v);
  }

  /// What text-to-speech should say: [ttsText] when set, else [targetWord].
  /// A [ttsText] that is only a locale prefix (`zh-TW:`) says [targetWord]
  /// in that locale.
  String get speechText => TtsText.speechOf(ttsText, targetWord);

  String get notes => shared.notes;
  set notes(String v) {
    shared.setManual(SharedVocab.notesField, v);
  }

  String get disambiguation => shared.disambiguation;
  set disambiguation(String v) {
    shared.setManual(SharedVocab.disambiguationField, v);
  }

  SrsCard get cardTargetToNative => shared.cardTargetToNative;
  set cardTargetToNative(SrsCard v) => shared.cardTargetToNative = v;
  SrsCard get cardNativeToTarget => shared.cardNativeToTarget;
  set cardNativeToTarget(SrsCard v) => shared.cardNativeToTarget = v;

  /// Every card of the word: both directions, then its reading cards.
  Iterable<SrsCard> get cards => shared.cards;

  /// Reviews of all the word's cards, reading cards included.
  int get repetitions => cards.fold(0, (sum, card) => sum + card.repetitions);

  /// Whether any card of the word was ever reviewed, even one turned off.
  bool get isReviewed => cards.any((card) => card.status != SrsStatus.isNew);

  /// The card for [direction]; null for a reading card not made yet.
  SrsCard? cardOf(CardDirection direction) => shared.cardOf(direction);

  /// Whether a review can ask [card] of this word in a lesson of the
  /// language of [support]: always, except a reading card with nothing to
  /// ask ([readingPrompts]).
  bool canAsk(SrsCard card, LanguageSupport support) =>
      !card.direction.isReading ||
      readingPrompts(support).containsKey(card.direction);

  /// The reading cards [support], the lesson's language, can ask of this
  /// word, each with the text its front shows and the answer it asks for
  /// (#470). A kanji entry asks for its on'yomi and for its kun'yomi, each
  /// from the character and from its meaning. A word asks for its reading
  /// ([LanguageSupport.readingCardOf]) from the word as written, and from
  /// its meaning when it has one and the reading is not the word itself (a
  /// Korean word's Hangul is: its meaning card already asks for it). A card
  /// with nothing to ask is left out, whether or not it was turned on. Its
  /// readings in other systems than the lesson's own, its pinyin, Jyutping
  /// and Zhuyin, are asked by cards of their own (#566).
  Map<CardDirection, ({String front, String answer})> readingPrompts(
    LanguageSupport support,
  ) {
    if (isKanjiEntry) {
      final character = targetWord.trim();
      final meaning = translation.trim();
      return {
        for (final (fromWord, fromMeaning, answer) in [
          (CardDirection.wordToOnyomi, CardDirection.meaningToOnyomi, onyomi),
          (
            CardDirection.wordToKunyomi,
            CardDirection.meaningToKunyomi,
            kunyomi,
          ),
        ])
          if (answer.trim().isNotEmpty) ...{
            fromWord: (front: character, answer: answer),
            if (meaning.isNotEmpty)
              fromMeaning: (front: meaning, answer: answer),
          },
      };
    }
    final prompt = support.readingCardOf(
      word: targetWord,
      reading: reading,
      kanji: kanji,
      hanja: hanja,
    );
    final word = targetWord.trim();
    final meaning = translation.trim();
    return {
      if (prompt != null) ...{
        CardDirection.wordToReading: prompt,
        if (meaning.isNotEmpty && prompt.answer.trim() != word)
          CardDirection.meaningToReading: (
            front: meaning,
            answer: prompt.answer,
          ),
      },
      // Its readings in other systems (#566), each asked from the word
      // and from its meaning. Not the system that is the lesson's own
      // reading: a Mandarin lesson's `pinyin:` is its reading.
      if (word.isNotEmpty)
        for (final (fromWord, fromMeaning, field, answer) in [
          (
            CardDirection.wordToPinyin,
            CardDirection.meaningToPinyin,
            VocabSource.pinyinField,
            pinyin,
          ),
          (
            CardDirection.wordToJyutping,
            CardDirection.meaningToJyutping,
            VocabSource.jyutpingField,
            jyutping,
          ),
          (
            CardDirection.wordToZhuyin,
            CardDirection.meaningToZhuyin,
            VocabSource.zhuyinField,
            zhuyin,
          ),
        ])
          if (answer.trim().isNotEmpty && support.readingKey != field) ...{
            fromWord: (front: word, answer: answer),
            if (meaning.isNotEmpty)
              fromMeaning: (front: meaning, answer: answer),
          },
    };
  }

  /// The language a reading card that asks for [answer] reads it in, in a
  /// lesson of [language]: its own for the word's reading and a kanji's;
  /// Mandarin for pinyin and Cantonese for Jyutping, whatever the lesson's
  /// language (#566); and none of its own for Zhuyin, which is checked as
  /// written.
  static String answerLanguage(CardAnswer answer, String language) =>
      switch (answer) {
        CardAnswer.pinyin => 'zh',
        CardAnswer.jyutping => 'yue',
        CardAnswer.zhuyin => '',
        _ => language,
      };

  /// What a reading card that asks for [answer] is called, in a lesson of
  /// [language]: `Reading`, `Pinyin`, `Jyutping`, `Zhuyin`, `On'yomi` or
  /// `Kun'yomi`.
  static String answerLabel(CardAnswer answer, String? language) =>
      switch (answer) {
        CardAnswer.onyomi => "On'yomi",
        CardAnswer.kunyomi => "Kun'yomi",
        CardAnswer.zhuyin => 'Zhuyin',
        _ => LanguageSupport.of(
          answerLanguage(answer, language ?? ''),
        ).readingLabel,
      };

  /// Hint for the front of [direction]'s card: its own hint, else that of
  /// the card with the same front ([CardDirection.front]) that asks for the
  /// meaning or the word, else the general one. A reading card shows the
  /// same front as one of those, so it needs the same cue.
  String frontHintFor(CardDirection direction) {
    final own = cardOf(direction)?.frontHint.trim() ?? '';
    if (own.isNotEmpty) return own;
    final sameFront = switch (direction.front) {
      CardFront.word => cardTargetToNative,
      CardFront.meaning => cardNativeToTarget,
    };
    final shared = sameFront.frontHint.trim();
    return shared.isNotEmpty ? shared : disambiguation;
  }

  /// [sentence] in the target language, with this word's `**` emphasis. When
  /// the sentence was edited after the emphasis was set, the emphasis that
  /// still fits is kept ([Sentence.carryEmphasis]); otherwise the plain text.
  String targetTextFor(Sentence sentence) =>
      _emphasized(sentence.targetText, sentenceEmphasis[sentence.id]?.target);

  /// The translation of [sentence] with this word's `**` emphasis.
  String translationTextFor(Sentence sentence) => _emphasized(
    sentence.translationText,
    sentenceEmphasis[sentence.id]?.translation,
  );

  /// [sentence] with this word's emphasis blanked out for a review card.
  /// [target] is the lesson's language, whose rules find the word
  /// conjugated ([LanguageSupport.inflectedForms]).
  String clozeFor(Sentence sentence, {LanguageSupport? target}) =>
      Sentence.clozeOf(
        targetTextFor(sentence),
        targetWord: targetWord,
        target: target,
      );

  /// Names [sentence] as this word shows it, `**` marking included, so an
  /// example can be told from the same sentence marked another way.
  String exampleKey(Sentence sentence) {
    String normalize(String text) =>
        text.trim().replaceAll(RegExp(r'\s+'), ' ');
    return '${normalize(targetTextFor(sentence))}\u0000'
        '${normalize(translationTextFor(sentence))}';
  }

  static String _emphasized(String plain, String? marked) =>
      (marked == null ? null : Sentence.carryEmphasis(marked, plain)) ?? plain;

  /// Whether [category] says the word is a verb or adjective, as `verbs`,
  /// `Adjectives` and `passive verbs` do. "Adverbs" and "verbal nouns" have
  /// "verb" in them but are not verbs.
  static bool isVerbOrAdjective(String category) {
    final lower = category.toLowerCase().replaceAll(
      RegExp(r'adverb\w*|verbal nouns?'),
      '',
    );
    return lower.contains('verb') || lower.contains('adjective');
  }

  /// Whether [category] says the word is a verb, as `verbs`, `Verb` and
  /// `passive verbs` do, but not `adverbs` or `verbal nouns`.
  static bool isVerbCategory(String category) => _verb.hasMatch(category);

  static final _verb = RegExp(r'\bverbs?\b', caseSensitive: false);

  /// This word's reading and other forms by [VocabSource.formFields] name.
  String formOf(String field) => switch (field) {
    VocabSource.readingField => reading,
    VocabSource.simplifiedField => simplified,
    VocabSource.traditionalField => traditional,
    VocabSource.hanjaField => hanja,
    VocabSource.kanjiField => kanji,
    VocabSource.variantsField => variants,
    VocabSource.onyomiField => onyomi,
    VocabSource.kunyomiField => kunyomi,
    VocabSource.pinyinField => pinyin,
    VocabSource.jyutpingField => jyutping,
    VocabSource.zhuyinField => zhuyin,
    _ => throw ArgumentError.value(field, 'field'),
  };

  /// Sets the reading or form [field] (a [VocabSource.formFields] name) to
  /// [value].
  void setForm(String field, String value) {
    switch (field) {
      case VocabSource.readingField:
        reading = value;
      case VocabSource.simplifiedField:
        simplified = value;
      case VocabSource.traditionalField:
        traditional = value;
      case VocabSource.hanjaField:
        hanja = value;
      case VocabSource.kanjiField:
        kanji = value;
      case VocabSource.variantsField:
        variants = value;
      case VocabSource.onyomiField:
        onyomi = value;
      case VocabSource.kunyomiField:
        kunyomi = value;
      case VocabSource.pinyinField:
        pinyin = value;
      case VocabSource.jyutpingField:
        jyutping = value;
      case VocabSource.zhuyinField:
        zhuyin = value;
      default:
        throw ArgumentError.value(field, 'field');
    }
  }

  /// What separates the alternatives of a reading or form saved as one
  /// string: `/`, `;` or `、`, in their half- or full-width shapes, with any
  /// spaces around them. A YAML list is saved joined by
  /// [variantsSeparator] (docs/lesson-format/readings.md).
  static final _variantSeparator = RegExp(r'\s*[/／;；、]\s*');

  /// How the alternatives of a reading or form read from a YAML list are
  /// joined into the one string a word saves.
  static const variantsSeparator = ' / ';

  /// The alternatives in a reading or form [value]: `臺 / 台` is 臺 and 台,
  /// `shéi; shuí` is shéi and shuí. Each is trimmed, and empty and repeated
  /// ones are left out.
  static List<String> variantsOf(String value) => [
    ...{
      for (final part in value.split(_variantSeparator))
        if (part.trim().isNotEmpty) part.trim(),
    },
  ];

  /// The ways [reading] says the word is read, alternatives of one another
  /// (誰 is shéi or shuí). Empty when there is no reading.
  List<String> get readings => variantsOf(reading);

  /// The section names that make an entry a kanji entry: a card for one
  /// character, with its meaning and its on'yomi and kun'yomi (#357).
  static const kanjiSections = {'kanji', '漢字'};

  /// The section names that make an entry a single Han character in any
  /// language: those of `LanguageSupport.characterSections`.
  static const characterSections = {
    ...kanjiSections,
    'hanzi',
    '汉字',
    'hanja',
    '한자',
  };

  /// Whether this entry is a Han character on its own, a kanji
  /// ([isKanjiEntry]), a Chinese character or a Hanja: the back of its card
  /// shows the words written with it.
  bool get isCharacterEntry => categoryLabels.any(
    (label) => characterSections.contains(label.trim().toLowerCase()),
  );

  /// The Han characters of this word that can have cards of their own, with
  /// what the word says of each; none for an entry that is one itself.
  List<WordCharacter> charactersIn(LanguageSupport language) => isCharacterEntry
      ? const []
      : language.wordCharacters(
          word: targetWord,
          reading: reading,
          simplified: simplified,
          traditional: traditional,
          hanja: hanja,
          kanji: kanji,
        );

  /// Whether this entry is a kanji, not a word: it is under a `kanji:`
  /// section of the vocabulary. Its card asks for the kanji's meaning, and
  /// its back shows [kanjiReadings] and the words that use it.
  bool get isKanjiEntry => categoryLabels.any(
    (label) => kanjiSections.contains(label.trim().toLowerCase()),
  );

  /// The on'yomi and kun'yomi, labelled, for the back of a kanji's card
  /// and the character zoom: each with its alternatives, and left out
  /// when empty.
  List<({String label, List<String> readings})> get kanjiReadings => [
    for (final (label, value) in [('On', onyomi), ('Kun', kunyomi)])
      if (variantsOf(value) case final readings when readings.isNotEmpty)
        (label: label, readings: readings),
  ];

  /// The other ways this word is written, labelled, for the back of a card:
  /// its simplified and traditional forms, its Hanja or kanji, the
  /// other ways it is written (*Also written*), and its readings in other
  /// systems (*Pinyin*, *Jyutping*, *Zhuyin*), each with every
  /// variant it has (*Traditional:* 臺灣, 台灣). A variant that is the same
  /// as [targetWord] is left out, since the card already shows it, and so is
  /// a form left with none.
  List<({String label, List<String> forms})> get otherForms => [
    for (final (label, value) in [
      ('Simplified', simplified),
      ('Traditional', traditional),
      ('Hanja', hanja),
      ('Kanji', kanji),
      ('Also written', variants),
      // Readings in another system (#566), each read as its system is.
      ('Pinyin', _pinyinShown),
      ('Jyutping', jyutping),
      ('Zhuyin', zhuyin),
    ])
      if ([
            for (final form in variantsOf(value))
              if (form != targetWord.trim()) form,
          ]
          case final forms when forms.isNotEmpty)
        (label: label, forms: forms),
  ];

  /// [pinyin] with tone marks, whatever the lesson's language.
  String get _pinyinShown =>
      LanguageSupport.of('zh').displayReading(pinyin, 'zh');

  /// A new word made from this one, to be edited into another entry (one
  /// more sense of a dictionary word, say): every field and example is
  /// copied, but it has an id of its own, cards with no progress, and no
  /// lesson file entry it came from. Its cards keep which directions are
  /// studied, their hints and their notes.
  VocabItem copyAsNewWord() {
    SrsCard freshCard(SrsCard card) => SrsCard(
      direction: card.direction,
      isEnabled: card.isEnabled,
      frontHint: card.frontHint,
      backNotes: card.backNotes,
    );
    return VocabItem(
      targetWord: targetWord,
      translation: translation,
      reading: reading,
      simplified: simplified,
      traditional: traditional,
      hanja: hanja,
      kanji: kanji,
      variants: variants,
      onyomi: onyomi,
      kunyomi: kunyomi,
      pinyin: pinyin,
      jyutping: jyutping,
      zhuyin: zhuyin,
      pos: pos,
      sectionPath: [...sectionPath],
      audioUrl: audioUrl,
      useAudio: useAudio,
      ttsText: ttsText,
      notes: notes,
      disambiguation: disambiguation,
      sentenceIds: [...sentenceIds],
      sentenceEmphasis: {...sentenceEmphasis},
      cardTargetToNative: freshCard(cardTargetToNative),
      cardNativeToTarget: freshCard(cardNativeToTarget),
      readingCards: {
        for (final card in shared.readingCards.values)
          card.direction: freshCard(card),
      },
    );
  }

  List<String> get effectiveSectionPath =>
      sectionPath.isEmpty ? (pos.isEmpty ? const [] : [pos]) : sectionPath;

  /// What says what kind of word this is: [pos] and the sections the word is
  /// under. Either can be a category such as "food" instead of a part of
  /// speech, so a word is not known to be a verb from one of them alone.
  List<String> get categoryLabels => [
    for (final label in {pos, ...effectiveSectionPath})
      if (label.trim().isNotEmpty) label,
  ];

  /// Whether one of [categoryLabels] says this word is a verb.
  bool get isVerb => categoryLabels.any(isVerbCategory);

  Map<String, dynamic> toJson() => {
    'id': id,
    'idIsExplicit': idIsExplicit,
    'targetWord': targetWord,
    'translation': translation,
    // Left out when empty, so words without them are saved as before.
    if (reading.isNotEmpty) 'reading': reading,
    if (simplified.isNotEmpty) 'simplified': simplified,
    if (traditional.isNotEmpty) 'traditional': traditional,
    if (hanja.isNotEmpty) 'hanja': hanja,
    if (kanji.isNotEmpty) 'kanji': kanji,
    if (variants.isNotEmpty) 'variants': variants,
    if (onyomi.isNotEmpty) 'onyomi': onyomi,
    if (kunyomi.isNotEmpty) 'kunyomi': kunyomi,
    if (pinyin.isNotEmpty) 'pinyin': pinyin,
    if (jyutping.isNotEmpty) 'jyutping': jyutping,
    if (zhuyin.isNotEmpty) 'zhuyin': zhuyin,
    'pos': pos,
    'sectionPath': sectionPath,
    'audioUrl': audioUrl,
    'useAudio': useAudio,
    SharedVocab.ttsField: ttsText,
    'notes': notes,
    'disambiguation': disambiguation,
    'sentenceIds': sentenceIds,
    'sentenceEmphasis': {
      for (final entry in sentenceEmphasis.entries)
        entry.key: entry.value.toJson(),
    },
    'source': ?source?.toJson(),
    'cardTargetToNative': cardTargetToNative.toJson(),
    'cardNativeToTarget': cardNativeToTarget.toJson(),
    if (shared.readingCards.isNotEmpty)
      SharedVocab.readingCardsField: {
        for (final card in shared.readingCards.values)
          card.direction.name: card.toJson(),
      },
    if (mergedFromIds.isNotEmpty) 'mergedFromIds': mergedFromIds,
  };

  factory VocabItem.fromJson(Map<String, dynamic> json) => VocabItem(
    id: json['id'] as String?,
    idIsExplicit: json['idIsExplicit'] as bool? ?? false,
    targetWord: json['targetWord'] as String? ?? '',
    translation: json['translation'] as String? ?? '',
    reading: json['reading'] as String? ?? '',
    simplified: json['simplified'] as String? ?? '',
    traditional: json['traditional'] as String? ?? '',
    hanja: json['hanja'] as String? ?? '',
    kanji: json['kanji'] as String? ?? '',
    variants: json['variants'] as String? ?? '',
    onyomi: json['onyomi'] as String? ?? '',
    kunyomi: json['kunyomi'] as String? ?? '',
    pinyin: json['pinyin'] as String? ?? '',
    jyutping: json['jyutping'] as String? ?? '',
    zhuyin: json['zhuyin'] as String? ?? '',
    pos: json['pos'] as String? ?? 'general',
    sectionPath: (json['sectionPath'] as List<dynamic>?)
        ?.map((e) => e.toString())
        .toList(),
    audioUrl: json['audioUrl'] as String?,
    useAudio: json['useAudio'] as bool? ?? true,
    ttsText: SharedVocab.ttsFromJson(json),
    notes: json['notes'] as String? ?? '',
    disambiguation: json['disambiguation'] as String? ?? '',
    sentenceIds:
        (json['sentenceIds'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [],
    sentenceEmphasis: _emphasisFromJson(json['sentenceEmphasis']),
    source: VocabSource.fromJson(json['source']),
    cardTargetToNative: json['cardTargetToNative'] != null
        ? SrsCard.fromJson(
            Map<String, dynamic>.from(json['cardTargetToNative'] as Map),
          )
        : null,
    cardNativeToTarget: json['cardNativeToTarget'] != null
        ? SrsCard.fromJson(
            Map<String, dynamic>.from(json['cardNativeToTarget'] as Map),
          )
        : null,
    readingCards: SharedVocab.readingCardsFromJson(
      json[SharedVocab.readingCardsField],
    ),
    mergedFromIds: (json['mergedFromIds'] as List<dynamic>?)
        ?.map((e) => e.toString())
        .toList(),
  );

  static Map<String, SentenceEmphasis> _emphasisFromJson(Object? json) => {
    if (json is Map)
      for (final entry in json.entries)
        if (entry.value is Map)
          entry.key.toString(): SentenceEmphasis.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          ),
  };
}

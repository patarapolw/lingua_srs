import 'dart:convert';

import '../../models/ai_discussion_message.dart';
import '../../languages/language_ai_questions.dart';
import '../../languages/language_support.dart';
import '../locale_names.dart';
import 'suggested_question_taps.dart';
import '../../models/lesson.dart';
import '../../models/suggested_question_tap.dart';
import '../../models/typed_question.dart';
import '../../models/vocab_item.dart';

/// The questions the AI chats offer as buttons.
///
/// Every language gets the same word questions, which work whatever the
/// language: a mnemonic from the word's etymology, other words for the same
/// idea, words that sound alike, other uses, and for a card with a sentence
/// its grammar and the phrases it has to reuse. A language with its own set
/// ([LanguageSupport.aiQuestions]) words the grammar question for itself and
/// adds follow-ups of its own after the shared ones; Korean, Japanese,
/// Mandarin Chinese and French have one, in their folders under `lib/languages/`. It can
/// also have others for some kinds of entry, by their categories
/// ([LanguageAiQuestions.forCategories]), as Japanese does. To add one,
/// extend [LanguageAiQuestions] there and return it from its
/// `LanguageSupport`. Any other language gets [NeutralAiQuestions], named
/// from its code.
///
/// After an answer, a few of the fixed questions are swapped for questions the
/// AI suggests from that answer, and the result never has more than
/// [maxQuestions]. Questions the learner typed before (`TypedQuestions`) come
/// first, up to [maxTypedQuestions] of them.
class AiQuestionSuggestions {
  /// Most questions shown at once.
  static const maxQuestions = 4;

  /// Most questions taken from the AI. The rest are fixed ones.
  static const maxAiQuestions = 2;

  /// Most questions taken from those the learner typed before.
  static const maxTypedQuestions = 2;

  /// Most fixed questions shown at once. With the AI's suggestions in the
  /// list there is room for [maxQuestions] - their count.
  static const maxFixedQuestions = 3;

  /// What the AI is told to keep its questions to, so that a chip stays short.
  static const maxAiQuestionWords = 8;

  /// Longest AI question that is shown, in case it did not keep to that.
  static const maxAiQuestionLength = 80;

  /// Whether there are questions for [language], a code like `ko` (a region
  /// as in `ko-KR` and the English name are accepted too). Every language has
  /// them; only a lesson with no language has none.
  static bool supports(String language) => _forLanguage(language) != null;

  /// [language] as a lowercase code without a region: `ko` for `ko-KR` and
  /// for `Korean`, `zh` for `zh-TW` and for `Chinese`. A language that is not
  /// [supports]ed keeps what comes before its region.
  static String languageCode(String language) {
    final code = language.trim().toLowerCase().split(RegExp(r'[-_]')).first;
    for (final support in LanguageSupport.all) {
      final questions = support.aiQuestions;
      if (questions == null) continue;
      if (support.code == code || questions.names.contains(code)) {
        return support.code;
      }
    }
    return code;
  }

  /// The key under which what the learner keeps per language is kept, their
  /// AI instructions and the questions they typed: [Lesson.aiInstructionsKeyOf]
  /// of [language], a code (`zh-TW`), a key (`zh-tw`) or an English name
  /// (`Korean`). Mandarin's regions share `zh`; Cantonese is `yue`.
  static String learnerKey(String language) {
    final code = languageCode(language);
    // A name ('Korean') is taken as its code; a code keeps its region.
    final named = code != Lesson.languageCodeOf(language);
    return Lesson.aiInstructionsKeyOf(named ? code : language);
  }

  /// Whether [text] has words written in [language], such as a word or phrase
  /// it asks about. False for a language that is not [supports]ed, and for one
  /// whose script does not tell it apart.
  static bool hasTargetText({required String language, required String text}) =>
      _forLanguage(language)?.hasTargetText(text) ?? false;

  /// Two questions with the same key are the same question: they differ only
  /// in case, spacing or punctuation.
  static String questionKey(String question) => _key(question);

  /// Whether a word is a verb or adjective, which decides if its forms are
  /// asked about. [categories] are what the data says about the word: its part
  /// of speech and its sections. Any of them can be a category such as "food"
  /// instead of a part of speech, so:
  /// - one that says verb or adjective, as `verbs` and `passive verbs` do,
  ///   makes it one;
  /// - otherwise one that names another part of speech, as `nouns` does, makes
  ///   it not one;
  /// - otherwise nothing tells, and the word itself is looked at.
  static bool isVerbOrAdjective({
    required String language,
    required String word,
    required Iterable<String> categories,
  }) {
    final questions = _forLanguage(language);
    if (questions == null) return false;
    final labels = [
      for (final category in categories)
        if (category.trim().isNotEmpty) category.trim().toLowerCase(),
    ];
    if (labels.any(VocabItem.isVerbOrAdjective)) return true;
    if (labels.any(_otherPartOfSpeech.hasMatch)) return false;
    return questions.looksLikeVerbOrAdjective(word);
  }

  /// Parts of speech that a category can name instead of a verb or adjective.
  static final _otherPartOfSpeech = RegExp(
    r'\b(noun|adverb|number|numeral|pronoun|particle|determiner|conjunction|'
    r'interjection|counter)',
  );

  /// Questions for a word chat that has no messages yet, the same in every
  /// language but for the wording of the grammar question, unless the
  /// language has its own for an entry with [categories]
  /// ([LanguageAiQuestions.ownFirstQuestions]). Nothing is asked of the AI to
  /// show them. None for a language that is not [supports]ed.
  ///
  /// The ones the learner tapped most often in [language] lately come first,
  /// by [taps] (`AppProvider.suggestedQuestionTaps`, #481, see
  /// `SuggestedQuestionTaps.mostTappedFirst`); with none, they keep the order
  /// below.
  static List<String> wordFirstQuestions({
    required String language,
    required String word,
    required bool hasSentence,
    required bool verbOrAdjective,
    Iterable<String> categories = const [],
    Map<String, SuggestedQuestionTap> taps = const {},
  }) {
    final questions = _forLanguage(language)?.forCategories(categories);
    if (questions == null) return const [];
    // A language's own first questions can be too few to fill the screen, so
    // its follow-ups come after them.
    if (questions.ownFirstQuestions(word) != null) {
      return wordQuestions(
        language: language,
        word: word,
        hasSentence: hasSentence,
        verbOrAdjective: verbOrAdjective,
        categories: categories,
        taps: taps,
      ).take(maxQuestions).toList();
    }
    return _mostTappedFirst(
      _sharedFirst(questions, word: word, hasSentence: hasSentence),
      taps,
      language: language,
      word: word,
    ).take(maxQuestions).toList();
  }

  /// The questions of a new word chat in their order before any tap.
  static List<String> _sharedFirst(
    LanguageAiQuestions questions, {
    required String word,
    required bool hasSentence,
  }) {
    final own = questions.ownFirstQuestions(word);
    return [
      ...own ?? [mnemonic(word)],
      if (hasSentence) questions.sentenceGrammar,
      if (hasSentence) sentenceExpressions,
      if (own == null) ...[similarIdea, soundAlike(word), otherUses(word)],
    ];
  }

  /// Word chat [questions], the ones tapped most lately in [language] first.
  static List<String> _mostTappedFirst(
    List<String> questions,
    Map<String, SuggestedQuestionTap> taps, {
    required String language,
    required String word,
  }) => SuggestedQuestionTaps.mostTappedFirst(
    questions,
    taps,
    subject: word,
    language: language,
    scope: TypedQuestionScope.word,
  );

  /// Every fixed question of a word chat, for the list of all questions
  /// (#482): the first ones, none cut by [maxQuestions], then the language's
  /// own follow-ups, ranked together by [taps] as [wordFirstQuestions] ranks
  /// the first ones: a language's question tapped often comes before shared
  /// ones that are not. None for a language that is not [supports]ed.
  static List<String> wordQuestions({
    required String language,
    required String word,
    required bool hasSentence,
    required bool verbOrAdjective,
    Iterable<String> categories = const [],
    Map<String, SuggestedQuestionTap> taps = const {},
  }) {
    final questions = _forLanguage(language)?.forCategories(categories);
    if (questions == null) return const [];
    return _mostTappedFirst(
      [
        ..._sharedFirst(questions, word: word, hasSentence: hasSentence),
        ...questions.languageFollowUps(
          word: word,
          hasSentence: hasSentence,
          verbOrAdjective: verbOrAdjective,
        ),
      ],
      taps,
      language: language,
      word: word,
    );
  }

  /// Questions for a word chat that has messages, most useful first: the ones
  /// every language has, or the language's own in their place, then its
  /// follow-ups. Those already asked are left out by [followUps]. None for a
  /// language that is not [supports]ed.
  static List<String> wordFollowUps({
    required String language,
    required String word,
    required bool hasSentence,
    required bool verbOrAdjective,
    Iterable<String> categories = const [],
  }) {
    final questions = _forLanguage(language)?.forCategories(categories);
    if (questions == null) return const [];
    final own = questions.ownFirstQuestions(word);
    return [
      ...?own,
      if (hasSentence) sentenceExpressions,
      if (own == null) ...[
        similarIdea,
        soundAlike(word),
        otherUses(word),
        mnemonic(word),
      ],
      ...questions.languageFollowUps(
        word: word,
        hasSentence: hasSentence,
        verbOrAdjective: verbOrAdjective,
      ),
    ];
  }

  /// Asks for a way to remember [word] from where it comes from, which works
  /// in any language, with or without Chinese characters.
  static String mnemonic(String word) =>
      'Give me a mnemonic for "$word" based on its etymology.';

  /// Asks for other words for the idea of the chat's word.
  static const similarIdea = 'Which other words express a similar idea?';

  /// Asks for words that are easy to mix up with [word] by their sound.
  static String soundAlike(String word) =>
      'Which words sound like "$word", and how do I tell them apart?';

  /// Asks how else [word] is used.
  static String otherUses(String word) => 'What other ways can I use "$word"?';

  /// Asks for the phrases of the card's sentence worth learning.
  static const sentenceExpressions =
      'Which useful phrases from this sentence can I reuse?';

  /// What an entry with [categories] is called: `word`, unless [language]
  /// has another name for its kind ([LanguageAiQuestions.entryKind]).
  static String entryKind({
    required String language,
    required Iterable<String> categories,
  }) => _forLanguage(language)?.forCategories(categories).entryKind ?? 'word';

  /// What a chat's system prompt says about [word] when it isn't a word
  /// ([LanguageAiQuestions.entryInstructions]).
  static String? entryInstructions({
    required String language,
    required String word,
    required Iterable<String> categories,
  }) =>
      _forLanguage(language)?.forCategories(categories).entryInstructions(word);

  /// What the AI is asked about when it suggests questions about a word. A verb
  /// or adjective is on the card in its dictionary form, and the AI is told.
  /// So is an entry that isn't a word ([LanguageAiQuestions.entryKind]).
  static String wordSubject({
    required String language,
    required String word,
    required String translation,
    bool verbOrAdjective = false,
    Iterable<String> categories = const [],
  }) {
    final questions = _require(language).forCategories(categories);
    final name = questions.name;
    final meaning = translation.trim();
    final entryKind = questions.entryKind;
    final inflects = verbOrAdjective && entryKind == null;
    final kind = entryKind ?? (inflects ? 'verb or adjective' : 'word');
    return 'the $name $kind "$word"'
        '${meaning.isEmpty ? '' : ' ($meaning)'}'
        '${inflects ? ', given in its dictionary form' : ''}';
  }

  /// What the AI is asked about when it suggests questions about a lesson.
  static String lessonSubject({
    required String language,
    required String title,
  }) => 'the ${_require(language).name} lesson "$title"';

  /// What to show in a chat with no messages: up to [maxTypedQuestions] of
  /// [typed], the questions the learner typed before, then [fixed] ones, at
  /// most [maxQuestions] together.
  static List<String> firstQuestions({
    required List<String> fixed,
    Iterable<String> typed = const [],
  }) {
    final keys = <String>{};
    final mine = _distinct(typed, keys).take(maxTypedQuestions).toList();
    return [...mine, ..._distinct(fixed, keys)].take(maxQuestions).toList();
  }

  /// What to show after an answer: up to [maxTypedQuestions] of [typed], the
  /// questions the learner typed before, and fixed questions, both not asked
  /// yet, then up to [maxAiQuestions] from [ai], at most [maxQuestions]
  /// together. The AI's questions come last, so that the others do not move
  /// when they arrive. At most [maxFixedQuestions] fixed ones are shown.
  static List<String> followUps({
    required List<String> hardcoded,
    required Iterable<String> asked,
    Iterable<String> ai = const [],
    Iterable<String> typed = const [],
  }) {
    final askedKeys = {for (final question in asked) _key(question)};

    final mine = _distinct(typed, {
      ...askedKeys,
    }).take(maxTypedQuestions).toList();
    // The fixed and AI questions leave out the typed ones too.
    final fixedKeys = {for (final question in mine) _key(question)};

    final fixed = <String>[];
    for (final question in hardcoded) {
      final key = _key(question);
      if (askedKeys.contains(key) || !fixedKeys.add(key)) continue;
      fixed.add(question);
    }

    final suggested = <String>[];
    final suggestedKeys = <String>{};
    for (final question in ai) {
      final key = _key(question);
      if (key.isEmpty ||
          askedKeys.contains(key) ||
          fixedKeys.contains(key) ||
          !suggestedKeys.add(key)) {
        continue;
      }
      suggested.add(question);
      if (suggested.length == maxAiQuestions) break;
    }

    final room = maxQuestions - mine.length - suggested.length;
    return [
      ...mine,
      ...fixed.take(room < maxFixedQuestions ? room : maxFixedQuestions),
      ...suggested,
    ];
  }

  /// Every question that fits a chat, for the list the "More…" chip opens
  /// (#482): [typed], the questions the learner typed before, most used
  /// first, then [fixed] ones, then [ai] ones, each once and none of those
  /// [asked] already. Not cut to [maxQuestions].
  static List<String> allQuestions({
    required Iterable<String> fixed,
    Iterable<String> asked = const [],
    Iterable<String> ai = const [],
    Iterable<String> typed = const [],
  }) {
    final keys = {for (final question in asked) _key(question)};
    return [
      ..._distinct(typed, keys),
      ..._distinct(fixed, keys),
      ..._distinct(ai, keys),
    ];
  }

  /// Whether [all] has a question that [shown] does not, so that the
  /// "More…" chip has something to add.
  static bool hasMore({
    required Iterable<String> all,
    required Iterable<String> shown,
  }) {
    final keys = {for (final question in shown) _key(question)};
    return all.any((question) => !keys.contains(_key(question)));
  }

  /// [questions] that are not empty and whose keys are not in [keys] yet,
  /// each once. Their keys are added to [keys].
  static Iterable<String> _distinct(
    Iterable<String> questions,
    Set<String> keys,
  ) sync* {
    for (final question in questions) {
      final key = _key(question);
      if (key.isEmpty || !keys.add(key)) continue;
      yield question;
    }
  }

  /// The request for the AI's questions. It only gets the last exchange, which
  /// keeps it small and cheap.
  static List<AiDiscussionMessage> aiRequest({
    required String language,
    required String subject,
    required String meaningLanguage,
    required String question,
    required String answer,
    required Iterable<String> asked,
    Iterable<String> shown = const [],
    Iterable<String> categories = const [],
    String? sentenceTarget,
    String? sentenceTranslation,
  }) {
    final questions = _require(language).forCategories(categories);
    final sentence = sentenceTarget?.trim();
    final sentenceMeaning = sentenceTranslation?.trim();
    final earlier = asked
        .map((q) => _clip(q, 120))
        .toList()
        .reversed
        .take(12)
        .toList()
        .reversed;
    return [
      AiDiscussionMessage(
        role: 'system',
        content: [
          'You suggest follow-up questions for a learner of ${questions.name}.',
          'Reply with JSON only: {"questions": ["...", "..."]}',
          'Suggest $maxAiQuestions questions the learner would likely ask '
              'next about $subject.',
          'Each is one short question of at most $maxAiQuestionWords words '
              '(about 50 characters).',
          questions.practicalFocus,
          if (sentence != null && sentence.isNotEmpty)
            'At least one question must focus on a short, specific phrase '
                'from the example sentence, not just the target word or the '
                'whole sentence. Quote that phrase and ask what it means '
                'here or how else to say it. Do not invent a phrase.',
          'Write them in the language the learner\'s meanings are in '
              '($meaningLanguage), as the learner would type them.',
          'Each question must make sense on its own. '
              'Say "this sentence" only if an example sentence is given.',
          'Never repeat or reword a question that was already asked '
              'or is already on screen.',
          'Examples of the style, not to be copied: '
              '${questions.exampleQuestions.map((q) => '"$q"').join(', ')}',
        ].join('\n'),
      ),
      AiDiscussionMessage(
        role: 'user',
        content: [
          'Subject: $subject',
          if (sentence != null && sentence.isNotEmpty)
            'Example sentence on the card: "$sentence"'
                '${sentenceMeaning != null && sentenceMeaning.isNotEmpty ? ' (translation: "$sentenceMeaning")' : ''}',
          'Last question: ${_clip(question, 300)}',
          'Last answer (may be cut off): ${_clip(answer, 1500)}',
          if (earlier.isNotEmpty) ...[
            'Already asked:',
            for (final q in earlier) '- $q',
          ],
          if (shown.isNotEmpty) ...[
            'Already on screen:',
            for (final q in shown) '- ${_clip(q, 120)}',
          ],
        ].join('\n'),
      ),
    ];
  }

  /// The questions in the AI's reply. Anything that is not the expected JSON
  /// gives none, so the fixed questions are shown alone.
  static List<String> parseAiQuestions(String? reply) {
    var text = reply?.trim() ?? '';
    final fenced = RegExp(r'^```(?:json)?\s*([\s\S]*?)\s*```$');
    if (fenced.firstMatch(text) case final match?) text = match.group(1)!;

    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      return const [];
    }
    final list = decoded is Map ? decoded['questions'] : decoded;
    if (list is! List) return const [];

    final questions = <String>[];
    final keys = <String>{};
    for (final item in list) {
      if (item is! String) continue;
      final question = item.trim();
      if (question.isEmpty || question.length > maxAiQuestionLength) continue;
      if (keys.add(_key(question))) questions.add(question);
    }
    return questions;
  }

  /// The questions for [language]: its own, or else the neutral ones named
  /// after it. Null for a lesson with no language.
  static LanguageAiQuestions? _forLanguage(String language) {
    final code = languageCode(language);
    if (code.isEmpty) return null;
    return LanguageSupport.of(code).aiQuestions ??
        NeutralAiQuestions(LocaleNames.of(code));
  }

  static LanguageAiQuestions _require(String language) =>
      _forLanguage(language) ??
      (throw ArgumentError.value(language, 'language', 'Not supported.'));

  /// Two questions that differ only in case, spacing or punctuation are the
  /// same question.
  static String _key(String question) => question.toLowerCase().replaceAll(
    RegExp(r'[^\p{L}\p{N}]+', unicode: true),
    '',
  );

  static String _clip(String text, int length) {
    final trimmed = text.trim();
    return trimmed.length <= length
        ? trimmed
        : '${trimmed.substring(0, length)}…';
  }
}

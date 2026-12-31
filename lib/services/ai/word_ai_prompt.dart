import '../../models/ai_discussion_message.dart';
import '../../models/vocab_split_record.dart';
import 'lesson_ai_prompt.dart';
import 'new_word_suggestions.dart';
import '../yaml_parser_service.dart';

/// Builds the prompts for AI chats about a vocabulary word.
///
/// A word has one chat shared by all of its example sentences, so the sentence
/// on the card can change between two questions. A system prompt alone does not
/// survive that: the earlier answers pull the AI back to the sentence it was
/// first asked about. The current sentence is therefore also attached to the
/// newest question.
class WordAiPrompt {
  /// The system prompt of a word's chat. With [savedExamples], the word's
  /// saved example sentences as written, the AI may also suggest another
  /// sense of the word as a new word ([NewWordSuggestions]); it is left
  /// null when the chat cannot add one, as when the word is not known.
  ///
  /// [reading] is the word's saved reading (pinyin, kana), so the AI knows
  /// which reading the meaning is for (#479). With [firstAnswer], the answer
  /// is the chat's first, and it also mentions the word's other common
  /// meanings and readings ([otherSensesInstructions]); later answers only
  /// do when asked, so a long chat doesn't repeat them.
  ///
  /// [translation] is given as the saved meaning, which may be the wrong
  /// sense: the example sentence decides ([savedMeaningInstructions]).
  /// [splitSenses] are the word's senses that are already words of their
  /// own, not suggested as new words again (#478). [entryInstructions] say
  /// what the entry is when it isn't a word
  /// (`LanguageAiQuestions.entryInstructions`). [entryChanges] are the
  /// instructions on suggesting changes to the entry
  /// (`EntryChangeSuggestions.instructions`), null when the chat cannot
  /// change it.
  static String systemPrompt({
    required String targetLanguage,
    required String meaningLanguage,
    required String targetWord,
    required String translation,
    String reading = '',
    String? entryInstructions,
    bool firstAnswer = false,
    String? sentenceTarget,
    String? sentenceTranslation,
    int? sentenceCount,
    List<String>? savedExamples,
    List<SplitSense> splitSenses = const [],
    String? entryChanges,
  }) {
    final sentence = _clean(sentenceTarget);
    final sentenceMeaning = _clean(sentenceTranslation);
    final hasSavedExamples = savedExamples?.isNotEmpty == true;
    return [
      'You are a helpful language-learning tutor.',
      'The learner is studying $targetLanguage with $meaningLanguage support.',
      'Vocabulary: "$targetWord"${_reading(reading)} is saved with the '
          'meaning "$translation".',
      ?entryInstructions,
      if (sentence != null)
        'Example sentence: "$sentence"${_translation(sentenceMeaning)}.',
      savedMeaningInstructions(
        targetWord: targetWord,
        hasSentence: sentence != null,
        hasSavedExamples: hasSavedExamples,
      ),
      if (sentence != null) ...[
        'Earlier messages in this conversation may be about other example sentences of this vocabulary. "This sentence" means the one above.',
        'The latest question starts with a "$contextLabel" note. If it differs from earlier messages, the learner has moved on to that sentence: answer about it, not about an earlier one.',
        'Answer questions about this vocabulary and example sentence clearly. Explain nuances and usage when useful.',
      ] else ...[
        'Answer questions about this vocabulary clearly. Explain nuances and usage when useful.',
        if (hasSavedExamples)
          'The learner is not looking at an example sentence. The saved '
              'example sentences listed below are for reference: none of '
              'them is "this sentence".',
      ],
      otherSensesInstructions(
        targetWord: targetWord,
        translation: translation,
        firstAnswer: firstAnswer,
      ),
      'Format your answer using Markdown.',
      examplesYamlInstructions(
        targetLanguage: targetLanguage,
        meaningLanguage: meaningLanguage,
        targetWord: targetWord,
        sentenceCount: sentenceCount,
      ),
      if (savedExamples != null) ...[
        if (savedExamples.isNotEmpty)
          NewWordSuggestions.savedExamplesList(targetWord, savedExamples),
        NewWordSuggestions.instructions(
          targetLanguage: targetLanguage,
          meaningLanguage: meaningLanguage,
          targetWord: targetWord,
          translation: translation,
          otherSenses: firstAnswer,
          splitSenses: splitSenses,
        ),
      ],
      ?entryChanges,
    ].join('\n');
  }

  /// How far the AI trusts the word's saved meaning (#340), in every
  /// language. A meaning may be the wrong sense, however it was saved: a
  /// Pleco import, for one, keeps the senses of the entry's first part of
  /// speech, while its example sentences can come from any sense, and a
  /// meaning typed in or picked from a dictionary can miss the sense of the
  /// sentences just as well. So the example sentence the learner
  /// is looking at, or else the saved ones, decide which sense an answer is
  /// about, and the AI says so in one line when it isn't the saved meaning.
  static String savedMeaningInstructions({
    required String targetWord,
    required bool hasSentence,
    bool hasSavedExamples = false,
  }) => [
    'The saved meaning may be the wrong sense of "$targetWord": whether '
        'imported, picked from a dictionary entry with several senses or '
        'typed by the learner, it may be a sense that the example sentences '
        'do not use.',
    if (hasSentence)
      'Trust the example sentence over the saved meaning: answer about the '
          'sense "$targetWord" has in that sentence. When that sense is not '
          'the saved meaning, say so in one short line near the start, with a '
          'short gloss of the sense the sentence uses. When the saved meaning '
          'fits, say nothing about it: no line that it matches.'
    else if (hasSavedExamples)
      'When most saved example sentences below use "$targetWord" in a sense '
          'that is not the saved meaning, trust them over the saved meaning, '
          'and say so in one short line near the start, with a short gloss of '
          'the sense they use. When the saved meaning fits them, say nothing '
          'about it: no line that it matches.',
  ].join(' ');

  /// When the AI mentions the meanings and readings of [targetWord] that its
  /// saved meaning, [translation], doesn't cover (#479): in the
  /// [firstAnswer] of a chat, in one short line, only the common ones; in
  /// later answers, only when the learner asks.
  static String otherSensesInstructions({
    required String targetWord,
    required String translation,
    required bool firstAnswer,
  }) => firstAnswer
      ? 'This is the first answer about "$targetWord" in this conversation. '
            'At its end, in one short line, also mention the other meanings '
            'and readings of "$targetWord" that "$translation" does not '
            'cover, if they are common enough: in everyday use, or in '
            'standard learner dictionaries. For example, for Chinese 行 '
            'saved as "to walk": "行 is also háng, *row; profession*, as in '
            '银行". Leave out rare, literary and dialect senses, and leave the '
            'line out when there are none.'
      : 'Mention other meanings or readings of "$targetWord" only when the '
            'learner asks about them: the first answer already did.';

  /// A word with this many example sentences or fewer gets new ones in every
  /// answer, so the learner has more to practise with.
  static const fewSentences = 2;

  /// How the AI writes example sentences for the word, so that an answer can
  /// add them to the word ([examplesYaml]), under `target` and `meaning` as
  /// in a lesson (#352).
  static String examplesYamlInstructions({
    required String targetLanguage,
    required String meaningLanguage,
    required String targetWord,
    int? sentenceCount,
  }) {
    final few = sentenceCount != null && sentenceCount <= fewSentences;
    return [
      if (few)
        '"$targetWord" has only ${_sentences(sentenceCount)} so far. In '
            'every answer, even when the question does not ask for them, '
            'also suggest two or three new sentences in $targetLanguage that '
            'use "$targetWord", different from its example sentences, so the '
            'learner has more to practise with.'
      else
        'Only give sentences in $targetLanguage when the question calls for '
            'them (the learner asks for examples, other ways to use the word '
            'or sentences to practise with, or a sentence helps explain); '
            'most answers need none.',
      'When your answer does have sentences that use '
          '"$targetWord", write them in the answer as usual, each with its '
          'translation, never only as YAML. Then, at the very end of the '
          'answer, repeat those same sentences in YAML inside a collapsed '
          '`<details>` block, exactly in this format, with the blank lines. '
          'The YAML only repeats sentences written in the answer above: never '
          'put a sentence in it that is not in the answer. Leave out of it the '
          'example sentence above and any sentence that does not use the '
          'word; if none is left, or the answer has no sentences, leave the '
          'block out. Write each sentence the way the word is written here. '
          'In every sentence, wrap the word (in the form it takes '
          'there) in **bold**. In the translation, also wrap in **bold** the '
          'words that translate it; if no words in the translation match it, '
          'leave the translation without bold. `notes` is optional. Quote '
          'every value.',
      '$examplesSummaryTag\n'
          '\n'
          '```yaml\n'
          'examples:\n'
          '  - target: "... **...** ..."\n'
          '    meaning: "... **...** ..."\n'
          '    notes: "..."\n'
          '```\n'
          '\n'
          '</details>',
      'The learner can choose which of them to add to the word.',
    ].join('\n');
  }

  /// How the collapsed block of example sentences in YAML opens.
  static const examplesSummaryTag =
      '<details>\n<summary>New sentences</summary>';

  /// The example sentences in an AI [answer]: those of the first fenced code
  /// block whose root is `examples:`. Empty if there is none, or if it cannot
  /// be read.
  static List<ExampleSentence> examplesYaml(String answer) {
    final yaml = LessonAiPrompt.yamlBlock(answer, root: 'examples');
    if (yaml == null) return const [];
    try {
      return YamlParserService.parseExampleSentences(yaml);
    } on FormatException {
      return const [];
    }
  }

  /// The label of the note put in front of the latest question.
  static const contextLabel = 'Current example sentence';

  /// [history] for the AI, with the example sentence the learner is looking at
  /// put in front of the newest question, and after it [entryNote]
  /// (`EntryChangeSuggestions.reminder`). The saved conversation is not
  /// changed, so the learner still sees the question as they typed it.
  static List<AiDiscussionMessage> withCurrentSentence(
    List<AiDiscussionMessage> history, {
    String? sentenceTarget,
    String? sentenceTranslation,
    String? entryNote,
  }) {
    final sentence = _clean(sentenceTarget);
    final latest = history.lastIndexWhere((m) => m.role == 'user');
    if ((sentence == null && entryNote == null) || latest < 0) {
      return history;
    }
    final sentenceMeaning = _clean(sentenceTranslation);
    final notes = [
      if (sentence != null)
        '[$contextLabel: "$sentence"${_translation(sentenceMeaning)}]',
      ?entryNote,
    ].join('\n');
    final question = history[latest];
    return [
      ...history.take(latest),
      AiDiscussionMessage(
        role: question.role,
        content: '$notes\n\n${question.content}',
        createdAt: question.createdAt,
      ),
      ...history.skip(latest + 1),
    ];
  }

  static String _sentences(int count) => switch (count) {
    0 => 'no example sentences',
    1 => 'one example sentence',
    _ => '$count example sentences',
  };

  static String _reading(String reading) {
    final trimmed = reading.trim();
    return trimmed.isEmpty ? '' : ' (reading: "$trimmed")';
  }

  static String _translation(String? text) =>
      text == null ? '' : ' (translation: "$text")';

  static String? _clean(String? text) {
    final trimmed = text?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}

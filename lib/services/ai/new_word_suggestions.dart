import '../../models/sentence.dart';
import '../../models/srs_card.dart';
import '../../models/vocab_item.dart';
import '../../languages/language_support.dart';
import '../yaml_parser_service.dart';
import 'lesson_ai_prompt.dart';
import 'word_ai_prompt.dart';

/// Another sense of a word, suggested in the word's AI chat to be learned as
/// a word of its own (#377): how the AI is asked to write it, how it is read
/// out of an answer, and the new word it makes, ready for the word editor.
class NewWordSuggestions {
  /// How the collapsed block of a suggested new word opens.
  static const summaryTag = '<details>\n<summary>New word</summary>';

  /// At most this many of the word's saved examples are listed to the AI, to
  /// choose those of the new sense from.
  static const maxSavedExamples = 20;

  /// The word's saved examples as the system prompt lists them, numbered
  /// from 1 for `examples_of_this_word`. Empty when there are none.
  static String savedExamplesList(String targetWord, List<String> examples) {
    if (examples.isEmpty) return '';
    final listed = examples.take(maxSavedExamples).toList();
    return [
      'Saved example sentences of "$targetWord", numbered:',
      for (var i = 0; i < listed.length; i++) '${i + 1}. ${listed[i]}',
    ].join('\n');
  }

  /// The system prompt's part on suggesting a new word: when to, and the
  /// YAML to write it in, with the keys the lesson format reads.
  static String instructions({
    required String targetLanguage,
    required String nativeLanguage,
    required String targetWord,
    required String translation,
  }) {
    final (target, native) = WordAiPrompt.exampleKeys(
      targetLanguage: targetLanguage,
      nativeLanguage: nativeLanguage,
    );
    return [
      'The learner studies "$targetWord" as "$translation". If the question '
          'or your answer is about a sense of "$targetWord" that this meaning '
          'does not cover, and that sense is different enough to be learned '
          'as a word of its own (another meaning, often with another reading '
          'or part of speech, not a nuance or an extended use of the same '
          'meaning), you may suggest adding it as a new word. Say so in the '
          'answer, in one sentence. Suggest at most one new word per answer, '
          'and none when the saved meaning already covers the sense; most '
          'answers suggest none.',
      'To suggest one, put at the very end of the answer, after any other '
          'block, this collapsed block in exactly this format, with the blank '
          'lines. `$target` is the new word as written (often the same as '
          '"$targetWord"); `$native` its meaning in $nativeLanguage, short, '
          'like a dictionary gloss; `reading` only when its reading differs '
          'from that of "$targetWord" (pinyin with tone numbers for Chinese); '
          '`notes` is optional. `examples_of_this_word` lists the numbers of '
          'the saved example sentences above that use the new sense, or is '
          'empty. `examples` holds one to three new sentences in '
          '$targetLanguage that use the new sense, written in the answer '
          'too, with the word wrapped in **bold** as for new sentences. '
          'Quote every text value.',
      '$summaryTag\n'
          '\n'
          '```yaml\n'
          'new_word:\n'
          '  $target: "..."\n'
          '  $native: "..."\n'
          '  reading: "..."\n'
          '  notes: "..."\n'
          '  examples_of_this_word: [1, 3]\n'
          '  examples:\n'
          '    - $target: "... **...** ..."\n'
          '      $native: "... **...** ..."\n'
          '```\n'
          '\n'
          '</details>',
      'The learner can then add it as a new word, after editing it.',
    ].join('\n');
  }

  /// The new word suggested in an AI [answer]: that of the first fenced code
  /// block whose root is `new_word:`. Null if there is none, or if it cannot
  /// be read.
  static NewWordSuggestion? fromAnswer(String answer) {
    final yaml = LessonAiPrompt.yamlBlock(answer, root: 'new_word');
    if (yaml == null) return null;
    try {
      return YamlParserService.parseNewWordSuggestion(yaml);
    } on FormatException {
      return null;
    }
  }

  /// A new word made from [vocab] as [suggestion] says, to be edited and
  /// saved in the word editor as a copy of [vocab]
  /// ([VocabItem.copyAsNewWord]): it has the suggested word, meaning,
  /// reading and notes, and of [vocab]'s examples only those the suggestion
  /// picked from [savedExamples], the ids of the examples listed to the AI,
  /// in that order. The hints and back notes of its cards, and its
  /// disambiguation, are cleared: they tell [vocab]'s own sense apart. Which
  /// directions are studied is kept.
  static VocabItem newWord(
    VocabItem vocab,
    NewWordSuggestion suggestion, {
    required List<String> savedExamples,
  }) {
    final sameWord = suggestion.word.trim() == vocab.targetWord.trim();
    final kept = [
      for (final index in suggestion.savedExamples)
        if (index < savedExamples.length &&
            vocab.sentenceIds.contains(savedExamples[index]))
          savedExamples[index],
    ];
    SrsCard plain(SrsCard card) =>
        SrsCard(direction: card.direction, isEnabled: card.isEnabled);
    final word = vocab.copyAsNewWord()
      ..targetWord = suggestion.word.trim()
      ..translation = suggestion.meaning.trim()
      ..sentenceIds = kept.toSet().toList()
      ..sentenceEmphasis = {
        // The marking is of the word in [vocab]: it only fits the same word.
        if (sameWord)
          for (final id in kept) id: ?vocab.sentenceEmphasis[id],
      };
    word
      ..notes = LessonAiPrompt.withNote(
        suggestion.notes,
        LessonAiPrompt.aiWordNote,
      )
      ..disambiguation = ''
      ..cardTargetToNative = plain(word.cardTargetToNative)
      ..cardNativeToTarget = plain(word.cardNativeToTarget);
    if (suggestion.reading case final reading?) word.reading = reading;
    if (!sameWord) {
      // Forms of [vocab]'s word are not forms of another word.
      word
        ..simplified = ''
        ..traditional = ''
        ..hanja = ''
        ..kanji = ''
        ..variants = ''
        ..ttsText = null;
    }
    return word;
  }

  /// The new example sentences of [suggestion], as drafts for the word
  /// editor to add to the Sentence Pool on Save: their text keeps the
  /// word's `**` marking, suggested when the AI left it out, and their
  /// notes say an AI suggested them.
  static List<Sentence> draftExamples(
    NewWordSuggestion suggestion, {
    required String targetLanguage,
    String? lessonId,
  }) {
    final language = LanguageSupport.of(targetLanguage);
    return [
      for (final (:sentence, :emphasis) in suggestion.newExamples)
        Sentence(
          targetText: Sentence.hasEmphasis(emphasis.target)
              ? emphasis.target
              : Sentence.suggestEmphasis(
                  sentence.targetText,
                  suggestion.word,
                  target: language,
                ),
          translationText: Sentence.hasEmphasis(emphasis.target)
              ? emphasis.translation
              : Sentence.suggestEmphasis(
                  sentence.translationText,
                  suggestion.meaning,
                ),
          audioUrl: sentence.audioUrl,
          ttsText: sentence.ttsText,
          notes: LessonAiPrompt.withNote(
            sentence.notes,
            LessonAiPrompt.aiSentenceNote,
          ),
          lessonId: lessonId,
        ),
    ];
  }
}

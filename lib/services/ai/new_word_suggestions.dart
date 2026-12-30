import 'dart:convert';

import '../../models/ai_discussion_message.dart';
import '../../models/sentence.dart';
import '../../models/srs_card.dart';
import '../../models/vocab_item.dart';
import '../../models/vocab_split_record.dart';
import '../../languages/language_support.dart';
import '../yaml_parser_service.dart';
import 'lesson_ai_prompt.dart';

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

  /// What the AI is told of the senses of [targetWord] the learner already
  /// split into words of their own, [splitSenses] (#478), so that it doesn't
  /// suggest one again. Empty when there are none.
  static String splitSensesInstructions(
    String targetWord,
    List<SplitSense> splitSenses,
  ) {
    if (splitSenses.isEmpty) return '';
    return [
      'The learner already has these other senses of "$targetWord" as words '
          'of their own:',
      for (final sense in splitSenses)
        '- "${sense.word}"'
            '${sense.reading.isEmpty ? '' : ' (${sense.reading})'}: '
            '"${sense.meaning}"',
      'Never suggest one of them as a new word again, in these or other '
          'words, nor adding its meaning to "$targetWord".',
    ].join('\n');
  }

  /// The system prompt's part on suggesting a new word: when to, and the
  /// YAML to write it in, with the keys the lesson format reads. With
  /// [otherSenses], the answer mentions the word's other common senses
  /// (`WordAiPrompt.otherSensesInstructions`), and one of them may be
  /// suggested even when the question is not about it (#479).
  /// [splitSenses] are left out of what it suggests
  /// ([splitSensesInstructions]).
  static String instructions({
    required String targetLanguage,
    required String meaningLanguage,
    required String targetWord,
    required String translation,
    bool otherSenses = false,
    List<SplitSense> splitSenses = const [],
  }) {
    const target = 'target';
    const meaning = 'meaning';
    final language = LanguageSupport.of(targetLanguage);
    final extra = language.aiNewWordFields;
    final hasReading = language.hasReading(targetWord);
    return [
      'The learner studies "$targetWord" as "$translation". If the question '
          'or your answer is about a sense of "$targetWord" that this meaning '
          'does not cover${otherSenses ? ', or you mention one as another '
                    'common meaning or reading' : ''}, and that sense is different enough to be learned '
          'as a word of its own (another meaning, often with another reading '
          'or part of speech, not a nuance or an extended use of the same '
          'meaning), you may suggest adding it as a new word. Say so in the '
          'answer, in one sentence. Suggest at most one new word per answer, '
          'and none when the saved meaning already covers the sense; most '
          'answers suggest none. When the saved meaning looks like a wrong '
          'sense for the example sentences, not a second sense of the word, '
          'suggest no new word for the sense they use: say in the answer that '
          'the saved meaning may need correcting, and to what. An answer that '
          'says the saved meaning needs correcting has no new word block for '
          'the sense it should be corrected to; when the saved meaning is a '
          'real sense that some example sentences use and others use another, '
          'a new word for the other sense is still allowed.',
      if (splitSenses.isNotEmpty)
        splitSensesInstructions(targetWord, splitSenses),
      'To suggest one, put at the very end of the answer, after any other '
          'block, this collapsed block in exactly this format, with the blank '
          'lines. `$target` is the new word as written (often the same as '
          '"$targetWord"); `$meaning` its meaning in $meaningLanguage, short, '
          'like a dictionary gloss; '
          '${hasReading ? '`reading` only when its reading differs from that '
                    'of "$targetWord" (pinyin with tone numbers for '
                    'Chinese); ' : ''}'
          '${extra.instruction}'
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
          '  $meaning: "..."\n'
          '${hasReading ? '  reading: "..."\n' : ''}'
          '${extra.yaml}'
          '  notes: "..."\n'
          '  examples_of_this_word: [1, 3]\n'
          '  examples:\n'
          '    - $target: "... **...** ..."\n'
          '      $meaning: "... **...** ..."\n'
          '```\n'
          '\n'
          '</details>',
      'The learner can then add it as a new word, after editing it.',
    ].join('\n');
  }

  /// At most this many other senses are asked for by [otherSensesMessages].
  static const maxOtherSenses = 4;

  /// The ids of [vocab]'s saved examples that are listed to the AI, in their
  /// order, for it to pick those of a new sense by number
  /// ([savedExamplesList]): those [sentenceById] still finds.
  static List<String> savedExampleIds(
    VocabItem vocab,
    Sentence? Function(String id) sentenceById,
  ) => [
    for (final id in vocab.sentenceIds)
      if (sentenceById(id) != null) id,
  ].take(maxSavedExamples).toList();

  /// A request for the senses of [targetWord] that its saved meaning,
  /// [translation], does not cover and that are different enough to learn
  /// as words of their own, for *Split off another sense…* in the word
  /// editor. The reply is a JSON object with a `new_words` list, each item
  /// with the keys of a `new_word:` block ([instructions]), or an empty
  /// list. [savedExamples] are the word's saved examples, with its marking
  /// ([savedExamplesList]). [splitSenses] are those already split off
  /// ([splitSensesInstructions]).
  static List<AiDiscussionMessage> otherSensesMessages({
    required String targetLanguage,
    required String meaningLanguage,
    required String targetWord,
    required String translation,
    String reading = '',
    required List<String> savedExamples,
    List<SplitSense> splitSenses = const [],
  }) {
    const target = 'target';
    const meaning = 'meaning';
    final language = LanguageSupport.of(targetLanguage);
    final extra = language.aiNewWordFields;
    final hasReading = language.hasReading(targetWord);
    final example = jsonEncode({
      'new_words': [
        {
          target: '...',
          meaning: '...',
          if (hasReading) 'reading': '...',
          ...extra.json,
          'notes': '...',
          'examples_of_this_word': [1, 3],
          'examples': [
            {target: '... **...** ...', meaning: '... **...** ...'},
          ],
        },
      ],
    });
    final listed = savedExamplesList(targetWord, savedExamples);
    return [
      AiDiscussionMessage(
        role: 'system',
        content: [
          'You help a learner of $targetLanguage, whose language is '
              '$meaningLanguage, split the senses of a word into words of '
              'their own.',
          'Reply with only a JSON object, in exactly this format: $example',
          'List at most $maxOtherSenses senses of the word that its saved '
              'meaning does not cover and that are different enough to be '
              'learned as words of their own (another meaning, often with '
              'another reading or part of speech, not a nuance or an '
              'extended use of the same meaning), most useful first. When '
              'there are none, reply {"new_words": []}.',
          '`$target` is the word as written (often the same word); '
              '`$meaning` its meaning in $meaningLanguage, short, like a '
              'dictionary gloss; '
              '${hasReading ? '`reading` only when its reading differs from '
                        'the saved one (pinyin with tone numbers for '
                        'Chinese); ' : ''}'
              '${extra.instruction}'
              '`notes` is optional and short. `examples_of_this_word` lists '
              'the numbers of the saved example sentences that use that '
              'sense, or is empty. `examples` holds one or two new sentences '
              'in $targetLanguage that use that sense, with the word wrapped '
              'in **bold**.',
          if (splitSenses.isNotEmpty)
            splitSensesInstructions(targetWord, splitSenses),
        ].join('\n\n'),
      ),
      AiDiscussionMessage(
        role: 'user',
        content: [
          'The word: "$targetWord"'
              '${reading.trim().isEmpty ? '' : ' ($reading)'}, saved as '
              '"$translation".',
          if (listed.isNotEmpty) listed,
        ].join('\n\n'),
      ),
    ];
  }

  /// The senses in a reply to [otherSensesMessages], in its order. Items
  /// that cannot be read, or that repeat the saved [translation], are left
  /// out. Throws a [FormatException] for a reply that is not such an
  /// object. A word of [targetLanguage] that has no reading gets none.
  static List<NewWordSuggestion> parseOtherSenses(
    String reply, {
    required String targetLanguage,
    required String translation,
  }) {
    final decoded = jsonDecode(reply);
    final items = decoded is Map ? decoded['new_words'] : null;
    if (items is! List) {
      throw const FormatException('Expected a "new_words" list.');
    }
    final saved = translation.trim().toLowerCase();
    return [
      for (final item in items.whereType<Map>().take(maxOtherSenses))
        if (_tryOtherSense(item, targetLanguage) case final sense?
            when sense.meaning.trim().toLowerCase() != saved)
          sense,
    ];
  }

  static NewWordSuggestion? _tryOtherSense(Map item, String targetLanguage) {
    try {
      return _withReadingOnlyIfAny(
        YamlParserService.parseNewWordSuggestionMap(item),
        targetLanguage,
      );
    } on FormatException {
      return null;
    }
  }

  /// The new word suggested in an AI [answer]: that of the first fenced code
  /// block whose root is `new_word:`. Null if there is none, or if it cannot
  /// be read. A word of [targetLanguage] that has no reading gets none.
  static NewWordSuggestion? fromAnswer(
    String answer, {
    required String targetLanguage,
  }) {
    final yaml = LessonAiPrompt.yamlBlock(answer, root: 'new_word');
    if (yaml == null) return null;
    try {
      return _withReadingOnlyIfAny(
        YamlParserService.parseNewWordSuggestion(yaml),
        targetLanguage,
      );
    } on FormatException {
      return null;
    }
  }

  /// [suggestion] with an empty reading when its word has none
  /// ([LanguageSupport.hasReading]): the AI may give a romanization anyway
  /// (들다 "deulda", #586). Empty, not null, so that [newWord] doesn't keep
  /// the reading of the word split from either. A romanization of a word
  /// that does have a reading (學生 "haksaeng") counts as none given.
  static NewWordSuggestion _withReadingOnlyIfAny(
    NewWordSuggestion suggestion,
    String targetLanguage,
  ) {
    final language = LanguageSupport.of(targetLanguage);
    final hasReading = language.hasReading(suggestion.word);
    if (hasReading && !language.isRomanized(suggestion.reading ?? '')) {
      return suggestion;
    }
    return (
      word: suggestion.word,
      meaning: suggestion.meaning,
      reading: hasReading ? null : '',
      kanji: suggestion.kanji,
      notes: suggestion.notes,
      savedExamples: suggestion.savedExamples,
      newExamples: suggestion.newExamples,
    );
  }

  /// A new word made from [vocab] as [suggestion] says, to be edited and
  /// saved in the word editor as a copy of [vocab]
  /// ([VocabItem.copyAsNewWord]): it has the suggested word, meaning,
  /// reading, kanji and notes, and of [vocab]'s examples only those the suggestion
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
    for (final card in [...word.shared.readingCards.values]) {
      word.shared.setCard(plain(card));
    }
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
    if (suggestion.kanji case final kanji?) word.kanji = kanji;
    return word;
  }

  /// The new example sentences of [suggestion], as drafts for the word
  /// editor to add to the Sentence Pool on Save: their text keeps the
  /// word's `**` marking, suggested when the AI left it out, and their
  /// notes say an AI suggested them. [isVerb] is whether the new word is a
  /// verb ([VocabItem.isVerb]).
  static List<Sentence> draftExamples(
    NewWordSuggestion suggestion, {
    required String targetLanguage,
    required String meaningLanguage,
    required bool isVerb,
    String? lessonId,
  }) {
    final language = LanguageSupport.of(targetLanguage);
    final meaning = LanguageSupport.of(meaningLanguage);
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
                  meaning: meaning,
                  isVerb: isVerb,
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

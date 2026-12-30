import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/models/vocab_split_record.dart';
import 'package:lingua_srs/services/ai/lesson_ai_prompt.dart';
import 'package:lingua_srs/services/ai/new_word_suggestions.dart';
import 'package:lingua_srs/services/ai/word_ai_prompt.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

import '../../support/unit_test_storage.dart';

void main() {
  setUpUnitTestStorage();

  const answer =
      'In 银行, 行 is read **háng** and means "row; firm", another word.\n\n'
      '1. 我在**银行**工作。 — I work at a **bank**.\n\n'
      '${NewWordSuggestions.summaryTag}\n\n'
      '```yaml\n'
      'new_word:\n'
      '  zh: "行"\n'
      '  en: "row; line of business"\n'
      '  pinyin: "hang2"\n'
      '  notes: "As in 银行 and 行业."\n'
      '  examples_of_this_word: [2, 2, 9, 0]\n'
      '  examples:\n'
      '    - zh: "我在银**行**工作。"\n'
      '      en: "I work at a bank."\n'
      '```\n\n'
      '</details>\n';

  group('NewWordSuggestions.fromAnswer', () {
    test('reads the block at the end of an answer', () {
      final suggestion = NewWordSuggestions.fromAnswer(
        answer,
        targetLanguage: 'zh-CN',
      )!;

      expect(suggestion.word, '行');
      expect(suggestion.meaning, 'row; line of business');
      expect(suggestion.reading, 'hang2');
      expect(suggestion.notes, 'As in 银行 and 行业.');
      // Numbered from 1: repeats and 0 are dropped.
      expect(suggestion.savedExamples, [1, 8]);
      final example = suggestion.newExamples.single;
      expect(example.sentence.targetText, '我在银行工作。');
      expect(example.emphasis.target, '我在银**行**工作。');
    });

    test('is not confused with the block of new sentences', () {
      // The nested `examples:` is not a sentences block of its own.
      expect(WordAiPrompt.examplesYaml(answer), isEmpty);
      expect(
        NewWordSuggestions.fromAnswer(
          targetLanguage: 'zh-CN',
          '```yaml\nexamples:\n  - zh: "**行**。"\n    en: "OK."\n```\n',
        ),
        isNull,
      );
    });

    test('finds nothing in a block without a word or a meaning', () {
      expect(
        NewWordSuggestions.fromAnswer(
          targetLanguage: 'zh-CN',
          '行 means to walk.',
        ),
        isNull,
      );
      expect(
        NewWordSuggestions.fromAnswer(
          targetLanguage: 'zh-CN',
          '```yaml\nnew_word:\n  zh: "行"\n```\n',
        ),
        isNull,
      );
      expect(
        NewWordSuggestions.fromAnswer(
          targetLanguage: 'zh-CN',
          '```yaml\nnew_word: "行"\n```\n',
        ),
        isNull,
      );
    });

    test('takes a word without reading, notes or examples', () {
      final suggestion = YamlParserService.parseNewWordSuggestion(
        'new_word:\n  ko: "배"\n  en: "ship"\n',
      );

      expect(suggestion.word, '배');
      expect(suggestion.reading, isNull);
      expect(suggestion.notes, isEmpty);
      expect(suggestion.savedExamples, isEmpty);
      expect(suggestion.newExamples, isEmpty);
    });
  });

  group('NewWordSuggestions.instructions', () {
    test('asks for the keys the lesson format reads', () {
      final text = NewWordSuggestions.instructions(
        targetLanguage: 'zh-CN',
        meaningLanguage: 'en',
        targetWord: '行',
        translation: 'to walk',
      );

      expect(text, contains(NewWordSuggestions.summaryTag));
      expect(text, contains('new_word:\n  target: "..."\n  meaning: "..."'));
      expect(text, contains('examples_of_this_word'));
      expect(text, contains('"to walk"'));
    });

    test('let a sense mentioned as another common one be suggested', () {
      String text({bool otherSenses = false}) =>
          NewWordSuggestions.instructions(
            targetLanguage: 'zh-CN',
            meaningLanguage: 'en',
            targetWord: '行',
            translation: 'to walk',
            otherSenses: otherSenses,
          );

      const mentioned = 'or you mention one as another common meaning';
      expect(text(otherSenses: true), contains(mentioned));
      expect(text(), isNot(contains(mentioned)));
      // Still at most one.
      expect(text(otherSenses: true), contains('at most one new word'));
    });

    test('a wrong saved meaning is corrected, not split off (#340)', () {
      final text = NewWordSuggestions.instructions(
        targetLanguage: 'zh-CN',
        meaningLanguage: 'en',
        targetWord: '虚拟',
        translation: 'make up; fabricate',
      );

      expect(text, contains('looks like a wrong sense for the example'));
      expect(text, contains('suggest no new word for the sense they use'));
      expect(text, contains('the saved meaning may need correcting'));
      // 征 and 五官 got a new word for the sense their meaning should be
      // corrected to; 若, whose meaning is one of two senses, may still.
      expect(text, contains('has no new word block for the sense it should'));
      expect(text, contains('a new word for the other sense is still'));
    });

    test('are told about other senses in the first answer only', () {
      String prompt({required bool first}) => WordAiPrompt.systemPrompt(
        targetLanguage: 'zh-CN',
        meaningLanguage: 'en',
        targetWord: '行',
        translation: 'to walk',
        savedExamples: const [],
        firstAnswer: first,
      );

      const mentioned = 'or you mention one as another common meaning';
      expect(prompt(first: true), contains(mentioned));
      expect(prompt(first: false), isNot(contains(mentioned)));
    });

    test('are told which senses are already split off (#478)', () {
      const split = [
        SplitSense(word: '行', meaning: 'row; firm', reading: 'hang2'),
      ];
      const listed = '- "行" (hang2): "row; firm"';
      String prompt(List<String>? saved, List<SplitSense> splitSenses) =>
          WordAiPrompt.systemPrompt(
            targetLanguage: 'zh-CN',
            meaningLanguage: 'en',
            targetWord: '行',
            translation: 'to walk',
            savedExamples: saved,
            splitSenses: splitSenses,
          );
      expect(prompt(const [], split), contains(listed));
      expect(prompt(const [], const []), isNot(contains('already has these')));
      // No new word can be added: nothing to leave out.
      expect(prompt(null, split), isNot(contains(listed)));

      String senses(List<SplitSense> splitSenses) =>
          NewWordSuggestions.otherSensesMessages(
            targetLanguage: 'zh-CN',
            meaningLanguage: 'en',
            targetWord: '行',
            translation: 'to walk',
            savedExamples: const [],
            splitSenses: splitSenses,
          ).first.content;
      expect(senses(split), contains(listed));
      expect(senses(const []), isNot(contains('already has these')));
    });

    test('numbers the saved examples from 1', () {
      expect(
        NewWordSuggestions.savedExamplesList('行', ['**行**。', '不**行**。']),
        'Saved example sentences of "行", numbered:\n1. **行**。\n2. 不**行**。',
      );
      expect(NewWordSuggestions.savedExamplesList('行', []), isEmpty);
    });

    test('are in a word chat prompt only when a word can be added', () {
      String prompt(List<String>? saved) => WordAiPrompt.systemPrompt(
        targetLanguage: 'zh-CN',
        meaningLanguage: 'en',
        targetWord: '行',
        translation: 'to walk',
        savedExamples: saved,
      );

      expect(prompt(null), isNot(contains('new_word:')));
      expect(prompt(const []), contains('new_word:'));
      expect(prompt(const []), isNot(contains('Saved example sentences')));
      expect(prompt(['**行**。']), contains('1. **行**。'));
    });
  });

  group('NewWordSuggestions.newWord', () {
    VocabItem walk() {
      final word = VocabItem(
        targetWord: '行',
        translation: 'to walk',
        reading: 'xing2',
        traditional: '行',
        pos: 'verbs',
        notes: 'Movement.',
        disambiguation: 'on foot',
        ttsText: '行走',
        sentenceIds: ['s1', 's2', 's3'],
        sentenceEmphasis: {
          's2': const SentenceEmphasis(target: '银**行**', translation: 'bank'),
        },
      );
      word.cardTargetToNative
        ..isEnabled = true
        ..frontHint = 'move'
        ..backNotes = 'Back';
      word.cardNativeToTarget.isEnabled = false;
      return word;
    }

    test('keeps only the picked examples and clears what tells senses '
        'apart', () {
      final word = walk();
      final suggestion = NewWordSuggestions.fromAnswer(
        answer,
        targetLanguage: 'zh-CN',
      )!;

      final split = NewWordSuggestions.newWord(
        word,
        suggestion,
        savedExamples: ['s1', 's2', 's3'],
      );

      expect(split.id, isNot(word.id));
      expect(split.targetWord, '行');
      expect(split.translation, 'row; line of business');
      expect(split.reading, 'hang2');
      // Number 9 is past the list, so only s2 is kept, with its marking.
      expect(split.sentenceIds, ['s2']);
      expect(split.sentenceEmphasis.keys, ['s2']);
      expect(split.notes, startsWith('As in 银行 and 行业.'));
      expect(split.notes, contains(LessonAiPrompt.aiWordNote));
      expect(split.disambiguation, isEmpty);
      expect(split.cardTargetToNative.frontHint, isEmpty);
      expect(split.cardTargetToNative.backNotes, isEmpty);
      // Which directions are studied is kept, and so are the same word's
      // forms.
      expect(split.cardTargetToNative.isEnabled, isTrue);
      expect(split.cardNativeToTarget.isEnabled, isFalse);
      expect(split.traditional, '行');
      expect(split.ttsText, '行走');
      // The original is untouched.
      expect(word.sentenceIds, ['s1', 's2', 's3']);
      expect(word.cardTargetToNative.frontHint, 'move');
      expect(word.notes, 'Movement.');
    });

    test('drops the forms and marking of another word', () {
      final suggestion = YamlParserService.parseNewWordSuggestion(
        'new_word:\n'
        '  zh: "银行"\n'
        '  en: "bank"\n'
        '  examples_of_this_word: [2]\n',
      );

      final split = NewWordSuggestions.newWord(
        walk(),
        suggestion,
        savedExamples: ['s1', 's2', 's3'],
      );

      expect(split.targetWord, '银行');
      // No reading given: the original's is kept, to be checked.
      expect(split.reading, 'xing2');
      expect(split.traditional, isEmpty);
      expect(split.ttsText, isNull);
      expect(split.sentenceIds, ['s2']);
      expect(split.sentenceEmphasis, isEmpty);
    });

    test('drafts the new sentences with their marking and an AI note', () {
      final suggestion = YamlParserService.parseNewWordSuggestion(
        'new_word:\n'
        '  zh: "行"\n'
        '  en: "row"\n'
        '  examples:\n'
        '    - zh: "第三**行**"\n'
        '      en: "the third **row**"\n'
        '    - zh: "两行字"\n'
        '      en: "two rows of characters"\n',
      );

      final drafts = NewWordSuggestions.draftExamples(
        suggestion,
        targetLanguage: 'zh-CN',
        meaningLanguage: 'en',
        isVerb: false,
        lessonId: 'l1',
      );

      expect(drafts.first.targetText, '第三**行**');
      expect(drafts.first.translationText, 'the third **row**');
      expect(drafts.first.notes, LessonAiPrompt.aiSentenceNote);
      expect(drafts.first.lessonId, 'l1');
      // Left unmarked by the AI: the word is marked as the editor would.
      expect(drafts.last.targetText, contains('**'));
    });

    test('an unmarked translation is marked by the meaning language', () {
      final suggestion = YamlParserService.parseNewWordSuggestion(
        'new_word:\n'
        '  ja: "行く"\n'
        '  en: "to go"\n'
        '  examples:\n'
        '    - ja: "家に行きました"\n'
        '      en: "I went home"\n',
      );
      String translation(String meaningLanguage) =>
          NewWordSuggestions.draftExamples(
            suggestion,
            targetLanguage: 'ja',
            meaningLanguage: meaningLanguage,
            isVerb: true,
          ).single.translationText;

      expect(translation('en'), 'I **went** home');
      expect(translation(''), 'I went home');
    });
  });

  group('NewWordSuggestions for Split off another sense', () {
    test('asks for a JSON list, with the lesson keys and saved examples', () {
      final messages = NewWordSuggestions.otherSensesMessages(
        targetLanguage: 'zh-CN',
        meaningLanguage: 'en',
        targetWord: '行',
        translation: 'to walk; to go',
        reading: 'xing2',
        savedExamples: ['我们**行**走了很久。', '我在银**行**工作。'],
      );
      expect(messages.map((m) => m.role), ['system', 'user']);
      final system = messages.first.content;
      expect(system, contains('"new_words"'));
      expect(system, contains('"target":'));
      expect(system, contains('"meaning":'));
      expect(system, contains('examples_of_this_word'));
      expect(system, contains('{"new_words": []}'));
      final user = messages.last.content;
      expect(user, contains('"行" (xing2), saved as "to walk; to go"'));
      expect(user, contains('2. 我在银**行**工作。'));
    });

    test('reads each sense of the reply, as a new_word block reads', () {
      final senses = NewWordSuggestions.parseOtherSenses(
        targetLanguage: 'zh-CN',
        '{"new_words": [{"zh": "行", "en": "row; firm", "reading": "hang2", '
        '"notes": "Read háng.", "examples_of_this_word": [2], '
        '"examples": [{"zh": "这家银**行**很大。", "en": "This **bank** is '
        'big."}]}, {"zh": "行", "en": ""}, "not a map"]}',
        translation: 'to walk; to go',
      );
      expect(senses, hasLength(1));
      final sense = senses.single;
      expect(sense.word, '行');
      expect(sense.meaning, 'row; firm');
      expect(sense.reading, 'hang2');
      expect(sense.notes, 'Read háng.');
      expect(sense.savedExamples, [1]);
      expect(sense.newExamples.single.emphasis.target, '这家银**行**很大。');
    });

    test('leaves out the saved meaning, and takes at most four', () {
      final senses = NewWordSuggestions.parseOtherSenses(
        targetLanguage: 'zh-CN',
        '{"new_words": ['
        '{"zh": "行", "en": "To walk; to go"}, '
        '{"zh": "行", "en": "a"}, {"zh": "行", "en": "b"}, '
        '{"zh": "行", "en": "c"}, {"zh": "行", "en": "d"}]}',
        translation: 'to walk; to go',
      );
      expect(senses.map((s) => s.meaning), ['a', 'b', 'c']);
    });

    test('no senses is an empty list; another reply is an error', () {
      expect(
        NewWordSuggestions.parseOtherSenses(
          targetLanguage: 'zh-CN',
          '{"new_words": []}',
          translation: 'x',
        ),
        isEmpty,
      );
      expect(
        () => NewWordSuggestions.parseOtherSenses(
          targetLanguage: 'zh-CN',
          '{"words": 1}',
          translation: 'x',
        ),
        throwsFormatException,
      );
    });

    test('lists only the saved examples that still exist', () {
      final word = VocabItem(
        targetWord: '行',
        translation: 'to walk',
        pos: 'verbs',
        sentenceIds: ['a', 'gone', 'b'],
      );
      final ids = NewWordSuggestions.savedExampleIds(
        word,
        (id) => id == 'gone'
            ? null
            : Sentence(id: id, targetText: id, translationText: id),
      );
      expect(ids, ['a', 'b']);
    });
  });
}

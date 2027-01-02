import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/ai_discussion_message.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/services/ai/entry_change_suggestions.dart';
import 'package:lingua_srs/services/ai/new_word_suggestions.dart';
import 'package:lingua_srs/services/ai/word_ai_prompt.dart';

String _answer(String fields) =>
    'The saved meaning is a wrong sense.\n\n'
    '${EntryChangeSuggestions.summaryTag}\n\n'
    '```yaml\nentry_changes:\n$fields```\n\n</details>\n';

void main() {
  VocabItem nama() =>
      VocabItem(targetWord: '生', translation: 'to walk', pos: 'nouns');

  group('EntryChangeSuggestions.fromAnswer', () {
    test('reads the fields under their names', () {
      expect(
        EntryChangeSuggestions.fromAnswer(
          _answer(
            '  meaning: "raw; fresh"\n'
            '  reading: "なま"\n'
            '  kanji: ""\n'
            '  variants: ["a", "b"]\n'
            '  notes: "not a field to change"\n',
          ),
          language: 'ja',
        ),
        {'meaning': 'raw; fresh', 'reading': 'なま', 'variants': 'a / b'},
      );
    });

    test('a reading in the other system of Chinese is kept apart', () {
      final answer = _answer('  pinyin: "xíng"\n  jyutping: "hang4"\n');
      expect(EntryChangeSuggestions.fromAnswer(answer, language: 'zh-CN'), {
        'reading': 'xíng',
        'jyutping': 'hang4',
      });
      expect(EntryChangeSuggestions.fromAnswer(answer, language: 'yue'), {
        'pinyin': 'xíng',
        'reading': 'hang4',
      });
    });

    test('is empty without a block that can be read', () {
      for (final answer in [
        'No changes.',
        _answer(''),
        '```yaml\nentry_changes: "none"\n```\n',
        '```yaml\nentry_changes:\n  meaning: "raw\n```\n',
      ]) {
        expect(
          EntryChangeSuggestions.fromAnswer(answer, language: 'ja'),
          isEmpty,
          reason: answer,
        );
      }
    });

    test('is not confused with the other blocks', () {
      final answer = _answer('  meaning: "raw"\n');
      expect(WordAiPrompt.examplesYaml(answer), isEmpty);
      expect(
        NewWordSuggestions.fromAnswer(answer, targetLanguage: 'ja'),
        isNull,
      );
    });
  });

  test('EntryChangeSuggestions.areSaved follows the word', () {
    const changes = {'meaning': 'raw; fresh', 'reading': 'なま'};
    final word = nama();
    expect(EntryChangeSuggestions.areSaved(changes, word), isFalse);
    word.translation = 'raw; fresh';
    expect(EntryChangeSuggestions.areSaved(changes, word), isFalse);
    word.reading = 'なま';
    expect(EntryChangeSuggestions.areSaved(changes, word), isTrue);
  });

  group('EntryChangeSuggestions.usable', () {
    test('leaves out a form that repeats the word, or that it cannot have', () {
      expect(
        EntryChangeSuggestions.usable(
          const {'simplified': '行', 'traditional': '行', 'hanja': '行'},
          VocabItem(targetWord: '行', translation: 'to walk', pos: 'nouns'),
          language: 'zh-CN',
        ),
        isEmpty,
      );
    });

    test('leaves out a form the word has in another field', () {
      Map<String, String> of(
        Map<String, String> changes, {
        String word = '学生',
        String traditional = '',
        String variants = '',
        String kanji = '',
        String language = 'zh-CN',
      }) => EntryChangeSuggestions.usable(
        changes,
        VocabItem(
          targetWord: word,
          translation: 'x',
          traditional: traditional,
          variants: variants,
          kanji: kanji,
          pos: 'nouns',
        ),
        language: language,
      );

      expect(of(const {'variants': '學生'}, traditional: '學生'), isEmpty);
      expect(of(const {'traditional': '學生'}, variants: '學生'), isEmpty);
      expect(of(const {'variants': '學生'}), {'variants': '學生'});
      // Each alternative counts, and what is suggested beside it.
      expect(of(const {'variants': '学生 / 學生 / 斈生'}, traditional: '學生'), {
        'variants': '斈生',
      });
      expect(of(const {'traditional': '學生', 'variants': '學生'}), {
        'traditional': '學生',
      });
      expect(of(const {'traditional': '行 / 行'}, word: '行'), isEmpty);
      // A Traditional form can have the word among its alternatives.
      expect(of(const {'traditional': '臺灣 / 台灣'}, word: '台灣'), {
        'traditional': '臺灣 / 台灣',
      });
      // One that replaces a wrong form is a fix, wherever else it is.
      expect(
        of(const {'traditional': '學生'}, traditional: '學性', variants: '學生'),
        {'traditional': '學生'},
      );
      // In any language.
      expect(
        of(
          const {'variants': '寿司 / 鮨'},
          word: 'すし',
          kanji: '寿司',
          language: 'ja',
        ),
        {'variants': '鮨'},
      );
    });

    test('leaves out the romanization of a Korean word', () {
      expect(
        EntryChangeSuggestions.usable(
          const {'reading': 'haksaeng', 'hanja': '學生'},
          VocabItem(targetWord: '학생', translation: 'student', pos: 'nouns'),
          language: 'ko',
        ),
        {'hanja': '學生'},
      );
      expect(
        EntryChangeSuggestions.usable(
          const {'reading': 'haksaeng'},
          VocabItem(targetWord: '學生', translation: 'student', pos: 'nouns'),
          language: 'ko',
        ),
        isEmpty,
      );
    });
  });

  group('EntryChangeSuggestions.reminder', () {
    String? of(
      VocabItem vocab, [
      List<AiDiscussionMessage> history = const [],
    ]) => EntryChangeSuggestions.reminder(
      vocab,
      language: 'ja',
      history: history,
    );

    test('names an empty field, until it is filled or was suggested', () {
      expect(of(nama()), contains('`reading`'));
      expect(of(nama()..reading = 'なま'), isNull);
      AiDiscussionMessage answer(String field) => AiDiscussionMessage(
        role: 'assistant',
        content: _answer('  $field: "なま"\n'),
      );
      expect(of(nama(), [answer('reading')]), isNull);
      expect(of(nama(), [answer('meaning')]), contains('`reading`'));
    });

    test('asks about the Hanja or kanji it has, but not a reading', () {
      final doctor = VocabItem(
        targetWord: '의사',
        translation: 'doctor',
        hanja: '意思',
        pos: 'nouns',
      );
      String? ofDoctor(List<AiDiscussionMessage> history) =>
          EntryChangeSuggestions.reminder(
            doctor,
            language: 'ko',
            history: history,
          );
      expect(ofDoctor(const []), contains('`hanja` "意思"'));
      expect(ofDoctor(const []), contains('for the meaning "doctor"'));
      expect(ofDoctor(const []), isNot(contains('has no')));
      // Once suggested, it is the learner's to change.
      expect(
        ofDoctor([
          AiDiscussionMessage(
            role: 'assistant',
            content: _answer('  hanja: "醫師"\n'),
          ),
        ]),
        isNull,
      );

      final chinese = EntryChangeSuggestions.reminder(
        VocabItem(
          targetWord: '银行',
          translation: 'bank',
          reading: 'yínháng',
          traditional: '銀行',
          pos: 'nouns',
        ),
        language: 'zh-CN',
        history: const [],
      );
      expect(chinese, contains('`traditional` "銀行"'));
      expect(chinese, isNot(contains('`reading`')));
    });

    test('goes after the sentence, on the newest question only', () {
      const history = [
        AiDiscussionMessage(role: 'user', content: 'First?'),
        AiDiscussionMessage(role: 'assistant', content: 'Yes.'),
        AiDiscussionMessage(role: 'user', content: 'Second?'),
      ];
      final sent = WordAiPrompt.withCurrentSentence(
        history,
        sentenceTarget: '生の魚',
        entryNote: '[note]',
      );
      expect(sent.first.content, 'First?');
      expect(
        sent.last.content,
        '[Current example sentence: "生の魚"]\n[note]\n\nSecond?',
      );
      expect(
        WordAiPrompt.withCurrentSentence(
          history,
          entryNote: '[note]',
        ).last.content,
        '[note]\n\nSecond?',
      );
    });
  });

  group('EntryChangeSuggestions.instructions', () {
    String of(VocabItem vocab, String language) =>
        EntryChangeSuggestions.instructions(vocab, language: language);

    test('name the empty fields a word of the language can have', () {
      final kanji = of(nama(), 'ja');
      expect(kanji, contains('"meaning":"to walk","reading":""'));
      expect(kanji, contains('- `reading`: the kana reading'));
      expect(kanji, isNot(contains('`kanji`')));

      final kana = of(
        VocabItem(targetWord: 'すし', translation: 'x', pos: 'nouns'),
        'ja',
      );
      expect(kana, contains('- `kanji`:'));
      expect(kana, isNot(contains('- `reading`:')));

      final chinese = of(
        VocabItem(targetWord: '学生', translation: 'x', pos: 'nouns'),
        'zh',
      );
      expect(chinese, contains('- `reading`: its pinyin'));
      expect(chinese, contains('- `traditional`:'));
      expect(chinese, isNot(contains('- `simplified`:')));
      expect(chinese, isNot(contains('zhuyin')));

      // A region in Traditional characters lacks the other script.
      for (final language in ['zh-TW', 'yue']) {
        final text = of(
          VocabItem(targetWord: '學生', translation: 'x', pos: 'nouns'),
          language,
        );
        expect(text, contains('- `simplified`:'), reason: language);
        expect(text, isNot(contains('- `traditional`:')), reason: language);
      }

      final korean = of(
        VocabItem(targetWord: '학생', translation: 'x', pos: 'nouns'),
        'ko',
      );
      expect(korean, contains('- `hanja`:'));
      expect(korean, isNot(contains('reading:')));
    });

    test('a filled field is sent, and not listed as empty', () {
      final text = of(nama()..reading = 'なま', 'ja');
      expect(text, contains('"reading":"なま"'));
      expect(text, isNot(contains('Each empty field')));
    });

    test('a kanji entry has its own readings', () {
      final text = of(
        VocabItem(
          targetWord: '行',
          translation: 'go',
          pos: 'character',
          isCharacter: true,
        ),
        'ja',
      );
      expect(text, contains('- `onyomi`:'));
      expect(text, contains('- `kunyomi`:'));
      expect(text, isNot(contains('`reading`:')));
    });

    test('a language without readings of its own has nothing to fill in', () {
      for (final language in ['fr', 'es', '']) {
        final text = of(
          VocabItem(targetWord: 'mot', translation: 'word', pos: 'nouns'),
          language,
        );
        expect(text, isNot(contains('Each empty field')));
        expect(text, contains('entry_changes:\n  meaning: "..."'));
      }
    });

    test('are in a word chat prompt only when the word can be edited', () {
      String prompt(String? changes) => WordAiPrompt.systemPrompt(
        targetLanguage: 'ja',
        meaningLanguage: 'en',
        targetWord: '生',
        translation: 'to walk',
        entryChanges: changes,
      );
      expect(prompt(null), isNot(contains('entry_changes:')));
      expect(prompt(of(nama(), 'ja')), contains('entry_changes:'));
    });
  });
}

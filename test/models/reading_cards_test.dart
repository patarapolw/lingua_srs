import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/shared_vocab.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';

/// The reading cards of a word (#470): which a word can ask, how they are
/// saved, named and imported. Japanese first (AGENTS.md); Chinese, Korean
/// and a language with no rules of its own where their rules differ.
void main() {
  Map<CardDirection, ({String front, String answer})> prompts(
    VocabItem word,
    String language,
  ) => word.readingPrompts(LanguageSupport.of(language));

  group('CardDirection', () {
    test('names a card by its front and what it asks for', () {
      expect(CardDirection.targetToNative.front, CardFront.word);
      expect(CardDirection.targetToNative.answer, CardAnswer.meaning);
      expect(CardDirection.nativeToTarget.front, CardFront.meaning);
      expect(CardDirection.nativeToTarget.answer, CardAnswer.word);
      expect(CardDirection.wordToReading.front, CardFront.word);
      expect(CardDirection.meaningToReading.front, CardFront.meaning);
      expect(CardDirection.wordToOnyomi.answer, CardAnswer.onyomi);
      expect(CardDirection.wordToKunyomi.answer, CardAnswer.kunyomi);
      expect({
        for (final d in CardDirection.values)
          if (d.isReading) d,
      }, CardDirection.readingCards.toSet());
    });
  });

  group('readingPrompts', () {
    test('a Japanese word in kanji: its reading, from the word and the '
        'meaning', () {
      final word = VocabItem(
        targetWord: '食べる',
        reading: 'たべる',
        translation: 'to eat',
        pos: 'verbs',
      );
      expect(prompts(word, 'ja'), {
        CardDirection.wordToReading: (front: '食べる', answer: 'たべる'),
        CardDirection.meaningToReading: (front: 'to eat', answer: 'たべる'),
      });
    });

    test('a Japanese word in kana: from its kanji only, since the meaning '
        'card already asks for the kana', () {
      final word = VocabItem(
        targetWord: 'すし',
        kanji: '寿司',
        translation: 'sushi',
        pos: 'nouns',
      );
      expect(prompts(word, 'ja'), {
        CardDirection.wordToReading: (front: '寿司', answer: 'すし'),
      });
    });

    test("a kanji entry: its on'yomi and its kun'yomi, each from the kanji "
        'and from its meaning', () {
      final kanji = VocabItem(
        targetWord: '食',
        onyomi: 'ショク',
        kunyomi: 'た.べる / く.う',
        translation: 'eat, food',
        pos: 'character',
        isCharacter: true,
      );
      expect(prompts(kanji, 'ja'), {
        CardDirection.wordToOnyomi: (front: '食', answer: 'ショク'),
        CardDirection.meaningToOnyomi: (front: 'eat, food', answer: 'ショク'),
        CardDirection.wordToKunyomi: (front: '食', answer: 'た.べる / く.う'),
        CardDirection.meaningToKunyomi: (
          front: 'eat, food',
          answer: 'た.べる / く.う',
        ),
      });
      kanji.kunyomi = '';
      expect(prompts(kanji, 'ja').keys, [
        CardDirection.wordToOnyomi,
        CardDirection.meaningToOnyomi,
      ]);
      expect(CardDirection.meaningToOnyomi.front, CardFront.meaning);
      expect(CardDirection.meaningToKunyomi.answer, CardAnswer.kunyomi);
    });

    test('a Chinese word: its pinyin', () {
      final word = VocabItem(
        targetWord: '学生',
        reading: 'xue2sheng5',
        translation: 'student',
        pos: 'nouns',
      );
      expect(prompts(word, 'zh-CN').keys, {
        CardDirection.wordToReading,
        CardDirection.meaningToReading,
      });
    });

    test('a Korean word: from its Hanja to the word, and none from the '
        'meaning', () {
      final word = VocabItem(
        targetWord: '학생',
        hanja: '學生',
        translation: 'student',
        pos: 'nouns',
      );
      expect(prompts(word, 'ko'), {
        CardDirection.wordToReading: (front: '學生', answer: '학생'),
      });
      // A native Korean word has none.
      expect(
        prompts(
          VocabItem(targetWord: '사과', translation: 'apple', pos: 'nouns'),
          'ko',
        ),
        isEmpty,
      );
    });

    test('any language with a reading that differs from the word', () {
      final word = VocabItem(
        targetWord: 'Worcestershire',
        reading: 'WUUS-tər-shər',
        translation: 'a county',
        pos: 'nouns',
      );
      expect(prompts(word, 'en').keys, {
        CardDirection.wordToReading,
        CardDirection.meaningToReading,
      });
      expect(prompts(word, 'xx').keys, hasLength(2));
      word.reading = 'Worcestershire';
      expect(prompts(word, 'en'), isEmpty);
    });
  });

  group('SharedVocab reading cards', () {
    VocabItem word() => VocabItem(
      targetWord: '食べる',
      reading: 'たべる',
      translation: 'to eat',
      pos: 'verbs',
    );

    test('a word has none until one is made, and then lists it last', () {
      final vocab = word();
      expect(vocab.cards, hasLength(2));
      expect(vocab.cardOf(CardDirection.wordToReading), isNull);
      final card = vocab.shared.ensureCard(CardDirection.wordToReading);
      expect(card.isEnabled, isFalse);
      expect(vocab.shared.ensureCard(CardDirection.wordToReading), same(card));
      expect(vocab.cards.last, same(card));
    });

    test('are saved and read back with their progress, and data from '
        'before has none', () {
      final vocab = word();
      vocab.shared.ensureCard(CardDirection.meaningToReading)
        ..isEnabled = true
        ..interval = 4;
      for (final json in [vocab.toJson(), vocab.shared.toJson()]) {
        final cards = SharedVocab.readingCardsFromJson(
          json[SharedVocab.readingCardsField],
        );
        expect(cards.keys, [CardDirection.meaningToReading]);
        expect(cards.values.single.interval, 4);
        expect(cards.values.single.isEnabled, isTrue);
      }
      final restored = VocabItem.fromJson(vocab.toJson());
      expect(restored.cardOf(CardDirection.meaningToReading)?.interval, 4);

      final before = word().toJson();
      expect(before.containsKey(SharedVocab.readingCardsField), isFalse);
      expect(VocabItem.fromJson(before).shared.readingCards, isEmpty);
    });

    test('a detached copy keeps which are on, with no progress', () {
      final vocab = word();
      vocab.shared.ensureCard(CardDirection.wordToReading)
        ..isEnabled = true
        ..repetitions = 3;
      final copy = vocab.shared.detachedCopy();
      final card = copy.cardOf(CardDirection.wordToReading)!;
      expect(card.isEnabled, isTrue);
      expect(card.repetitions, 0);
      expect(card.id, isNot(vocab.cardOf(CardDirection.wordToReading)!.id));
      expect(
        vocab.copyAsNewWord().cardOf(CardDirection.wordToReading),
        isNotNull,
      );
    });

    test('importing adds a card the file turns on only when the word has '
        'none: one turned off stays off', () {
      final saved = word();
      saved.shared.ensureCard(CardDirection.wordToReading).isEnabled = false;
      final file = word();
      file.shared.ensureCard(CardDirection.wordToReading).isEnabled = true;
      file.shared.ensureCard(CardDirection.meaningToReading).isEnabled = true;

      expect(saved.shared.addImportedCards(file.shared), isTrue);
      expect(saved.cardOf(CardDirection.wordToReading)!.isEnabled, isFalse);
      expect(saved.cardOf(CardDirection.meaningToReading)!.isEnabled, isTrue);
      expect(saved.shared.addImportedCards(file.shared), isFalse);
    });

    test('count in the word\'s reviews and its reviewed state', () {
      final vocab = word();
      expect(vocab.isReviewed, isFalse);
      vocab.shared.ensureCard(CardDirection.wordToReading)
        ..repetitions = 2
        ..status = SrsStatus.review;
      expect(vocab.repetitions, 2);
      expect(vocab.isReviewed, isTrue);
    });
  });

  test('a reading card shows the hint of the card with its front', () {
    final vocab = VocabItem(
      targetWord: '行',
      reading: 'xíng',
      translation: 'to go',
      pos: 'verbs',
      disambiguation: 'general',
    );
    vocab.cardTargetToNative.frontHint = 'verb';
    expect(vocab.frontHintFor(CardDirection.wordToReading), 'verb');
    expect(vocab.frontHintFor(CardDirection.meaningToReading), 'general');
    vocab.shared.ensureCard(CardDirection.wordToReading).frontHint = 'own';
    expect(vocab.frontHintFor(CardDirection.wordToReading), 'own');
  });

  group('Lesson.cardLabel', () {
    test('names a reading card by its front and what it asks for', () {
      final ja = Lesson(
        title: 'L',
        targetLanguage: 'ja',
        meaningLanguage: 'en',
      );
      expect(ja.cardLabel(CardDirection.targetToNative), 'JA ➔ EN');
      expect(ja.cardLabel(CardDirection.nativeToTarget), 'EN ➔ JA');
      expect(ja.cardLabel(CardDirection.wordToReading), 'JA ➔ Reading');
      expect(ja.cardLabel(CardDirection.meaningToReading), 'EN ➔ Reading');
      expect(ja.cardLabel(CardDirection.wordToOnyomi), "JA ➔ On'yomi");
      expect(ja.cardLabel(CardDirection.wordToKunyomi), "JA ➔ Kun'yomi");
      expect(ja.cardLabel(CardDirection.meaningToOnyomi), "EN ➔ On'yomi");
      expect(ja.cardLabel(CardDirection.meaningToKunyomi), "EN ➔ Kun'yomi");

      final zh = Lesson(title: 'L', targetLanguage: 'zh-CN');
      expect(zh.cardLabel(CardDirection.wordToReading), 'ZH-CN ➔ Pinyin');
      expect(zh.cardLabel(CardDirection.meaningToReading), 'Meaning ➔ Pinyin');
      expect(
        Lesson.cardLabelOf(null, CardDirection.wordToReading),
        'Word ➔ Reading',
      );
    });
  });
}

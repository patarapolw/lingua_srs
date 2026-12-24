import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/mandarin/pleco_flashcards.dart';
import 'package:lingua_srs/services/lesson/dictionary_lessons.dart';

void main() {
  group('shortMeaning', () {
    test('joins the glosses that fit, up to the limit', () {
      expect(DictionaryLessons.shortMeaning(const []), isEmpty);
      expect(
        DictionaryLessons.shortMeaning(['to eat', 'to live on', 'to consume']),
        'to eat; to live on; to consume',
      );
      // 39 + 2 + 39 is the limit; a letter more is over it.
      final half = 'a' * 39;
      expect(
        DictionaryLessons.shortMeaning([half, 'b' * 39]),
        hasLength(DictionaryLessons.meaningLength),
      );
      expect(DictionaryLessons.shortMeaning([half, 'b' * 40]), half);
    });

    test('stops at the first gloss that does not fit', () {
      expect(
        DictionaryLessons.shortMeaning(['to eat', 'x' * 80, 'to consume']),
        'to eat',
      );
    });

    test('keeps the first gloss whole, however long', () {
      final long = 'to eat ' * 20;
      expect(DictionaryLessons.shortMeaning([long, 'to live on']), long);
    });
  });

  test('Pleco lessons use the shared limits and section', () {
    expect(PlecoFlashcards.partSize, DictionaryLessons.partSize);
    expect(PlecoDefinition.meaningLength, DictionaryLessons.meaningLength);
    expect(
      PlecoDefinition.parse('calm', headwords: {'冷静'}).section,
      DictionaryLessons.fallbackSection,
    );
  });
}

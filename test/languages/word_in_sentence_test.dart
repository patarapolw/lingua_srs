import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/services/study/word_readiness.dart';

bool _found(String language, String word, String sentence) =>
    SentenceWords([sentence])
        .hasAny(LanguageSupport.of(language).findInSentences(word));

void main() {
  test('other languages find whole words, ignoring case', () {
    for (final (language, word, sentence) in [
      ('en', 'cat', 'The Cat sat.'),
      ('en', 'cat', "The cat's tail"),
      ('en', 'look up', 'Look up the word'),
      ('en', "don't", "I DON'T know"),
      ('fr', 'homme', "L'homme est là."),
      ('fr', 'École', 'une école'),
      ('de', 'Hund', 'Ein »Hund«'),
      ('ru', 'дом', 'Это Дом.'),
      ('es', 'qué', '¿Qué?'),
      ('', 'cat', 'a cat'),
    ]) {
      expect(
        _found(language, word, sentence),
        isTrue,
        reason: '$word in $sentence',
      );
    }
  });

  test('other languages do not find a word inside another', () {
    for (final (language, word, sentence) in [
      ('en', 'cat', 'concatenate'),
      ('en', 'cat', 'cats'),
      ('en', 'art', 'start, party'),
      ('en', 'don', "don't, don’t"),
      ('en', 'a', 'banana'),
      ('fr', 'cole', 'une école'),
      ('fr', 'caf', 'un café, un cafe\u0301'),
      ('fr', 'cafe', 'un cafe\u0301'),
      ('ru', 'дом', 'домой'),
      ('de', 'Hand', 'Handtuch'),
      ('en', ' ', 'a b'),
    ]) {
      expect(
        _found(language, word, sentence),
        isFalse,
        reason: '$word in $sentence',
      );
    }
  });

  test('a later whole word is found after a longer one', () {
    expect(_found('en', 'art', 'Start with art.'), isTrue);
  });
}

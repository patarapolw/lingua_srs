import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/languages/word_places.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

/// Where a word is marked and blanked in a sentence: never inside another.
void main() {
  // Every place, as the word editor and a card without marks have it.
  for (final (language, word, sentence, marked) in [
    ('fr', 'an', 'Dans un an, sans élan.', 'Dans un **an**, sans élan.'),
    ('fr', 'eau', "Le beau bateau est sur l'eau.", null),
    ('fr', 'homme', 'L’homme est là.', 'L’**homme** est là.'),
    ('fr', 'école', 'École ou école ?', '**École** ou **école** ?'),
    ('es', 'él', 'Aquél es él.', 'Aquél es **él**.'),
    ('ru', 'он', 'Вагон, а он тут.', 'Вагон, а **он** тут.'),
    // An accent that is a character of its own belongs to its letter.
    ('fr', 'cafe', 'un cafe\u0301', 'un cafe\u0301'),
    ('en', 'don', "I don't.", 'I don\'t.'),
    ('en', 'cat', "The cat's tail", "The **cat**'s tail"),
    // At the start of a longer word only when it isn't there whole.
    ('es', 'casa', 'Dos casas', 'Dos **casa**s'),
    // The whole of a form its language knows.
    ('fr', 'maison', 'Deux maisons', 'Deux **maisons**'),
    ('fr', 'maison', 'Maisons et maison', 'Maisons et **maison**'),
    ('fr', 'an', 'une année', 'une année'),
    ('fr', 'eau', 'beau', 'beau'),
    // No spaces, or endings on the word: found anywhere, as before.
    ('ja', 'すし', '今日はすしを食べた', '今日は**すし**を食べた'),
    ('ja', 'CD', '新しいCDを買う', '新しい**CD**を買う'),
    ('zh', '学生', '他是大学生', '他是大**学生**'),
    ('ko', '사과', '풋사과를', '풋**사과**를'),
  ]) {
    final expected = marked ?? "Le beau bateau est sur l'**eau**.";
    final support = LanguageSupport.of(language);
    test('$word in: $sentence', () {
      expect(
        Sentence.suggestEmphasis(sentence, word, target: support),
        expected,
      );
      expect(
        Sentence.clozeOf(sentence, targetWord: word, target: support),
        expected.replaceAll(RegExp(r'\*\*[^*]+\*\*'), '(___)'),
      );
    });
  }

  test('a translation is not marked inside another word', () {
    expect(
      Sentence.suggestEmphasis('She is in the morning train', 'in, he'),
      'She is **in** the morning train',
    );
  });

  test('a listed example has its word marked, not a part of another', () {
    String? mark(String sentence, String word, {String language = 'fr'}) =>
        YamlParserService.emphasizeWord(sentence, word, language: language);

    expect(mark('Dans un an', 'an'), 'Dans un **an**');
    expect(mark('Deux maisons', 'maison'), 'Deux **maisons**');
    expect(mark('Dos casas', 'casa', language: 'es'), 'Dos **casa**s');
    expect(mark('Il fait beau', 'eau'), isNull);
    expect(
      YamlParserService.emphasizeWord('밥을 먹어요', '먹다', language: 'ko'),
      '밥을 **먹**어요',
    );
  });

  test('a place that overlaps one inside another word is found', () {
    List<(int, int)> places(String text, String word) => [
      for (final match in WordPlaces.wholeIn(text, word))
        (match.start, match.end),
    ];
    // `a a` first starts at the end of `ba`.
    expect(places('ba a a', 'a a'), [(3, 6)]);
    // Characters of two UTF-16 units, before the word and in it.
    expect(places('😀a', 'a'), [(2, 3)]);
    expect(places('x𠮷𠮷', '𠮷'), [(1, 3), (3, 5)]);
  });

  test('marking the meanings of a large import stays quick', () {
    // A bound with a wide margin, to catch a pattern with whole scripts in it
    // compiled for each word (#686), which took over ten times as long.
    final english = LanguageSupport.of('en');
    final watch = Stopwatch()..start();
    for (var i = 0; i < 2000; i++) {
      expect(
        Sentence.suggestEmphasis(
          'The price of number$i has soared since then.',
          'to rise$i; to soar; to go up$i',
          meaning: english,
        ),
        'The price of number$i has **soared** since then.',
      );
    }
    expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
  });
}

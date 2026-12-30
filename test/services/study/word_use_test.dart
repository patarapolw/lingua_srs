import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/services/study/word_use.dart';

void main() {
  /// How much [word], whose id is itself, is used in [sentences], each with
  /// the words that have it.
  double use(
    String language,
    String word,
    Map<String, List<String>> sentences,
  ) => WordUse([
    for (final MapEntry(key: text, value: words) in sentences.entries)
      (text: text, words: words.toSet()),
  ]).of(word, LanguageSupport.of(language).findInSentences(word));

  test(
    'counts the sentences of other words, in any form the language finds',
    () {
      expect(
        use('ja', '食べる', {
          '寿司を食べました。': ['寿司'],
          '朝ごはんを食べない。': ['朝ごはん'],
          '本を読んだ。': ['本'],
        }),
        2,
      );
      expect(
        use('es', 'casa', {
          'La casa es grande.': ['grande'],
          'Se casaron ayer.': ['ayer'],
        }),
        1,
        reason: 'not inside another word',
      );
    },
  );

  test('a sentence of its own counts half, and one shared counts for both', () {
    expect(
      use('ja', '本', {
        '本を読んだ。': ['本'],
      }),
      0.5,
    );
    expect(
      use('ja', '図書館', {
        '図書館で本を読んだ。': ['図書館', '本'],
      }),
      1.5,
    );
  });

  test('a Chinese word of one character has only its own sentences', () {
    expect(
      use('zh-CN', '人', {
        '人民很安静。': ['安静'],
        '一个人': ['人'],
        '人很多': ['人'],
      }),
      1,
    );
  });

  test('nothing for a word in no sentence', () {
    expect(use('ja', '猫', {}), 0);
    expect(
      use('ja', '猫', {
        '犬がいる。': ['犬'],
      }),
      0,
    );
  });
}

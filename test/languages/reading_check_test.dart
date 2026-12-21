import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/japanese/japanese_support.dart';
import 'package:lingua_srs/languages/language_support.dart';

/// Typed readings checked in any language: whole answers, after the
/// language's own rules.
void main() {
  bool? right(
    String language,
    String typed,
    String answer, {
    bool all = false,
  }) =>
      LanguageSupport.of(language)
          .checkReading(typed, answer, language: language, all: all)
          ?.isRight;

  group('any language', () {
    test('case, spaces and punctuation don\'t count', () {
      expect(right('en', 'Ri-Kor-Dər', 'ˈrɪkɔːdə'), isFalse);
      expect(right('fr', 'Le Chat', 'le chat'), isTrue);
      expect(right('fr', 'lechat', 'le chat.'), isTrue);
      expect(right('fr', 'le chien', 'le chat'), isFalse);
    });

    test('any one alternative; several typed, each right', () {
      expect(right('fr', 'deux', 'deux / dö'), isTrue);
      expect(right('fr', 'dö', 'deux / dö'), isTrue);
      expect(right('fr', 'deux, dö', 'deux / dö'), isTrue);
      expect(right('fr', 'deux, trois', 'deux / dö'), isFalse);
    });

    test('nothing typed: no check', () {
      expect(right('fr', ' ', 'le chat'), isNull);
    });

    test('every alternative asked for: all must be typed, in any order', () {
      final check = LanguageSupport.of('ja')
          .checkReading('ジキ', 'ショク / ジキ', language: 'ja', all: true)!;
      expect(check.isRight, isFalse);
      expect(check.text, 'ジキ (+1 more)');
      expect(right('ja', 'じき、しょく', 'ショク / ジキ', all: true), isTrue);
    });
  });

  group('Korean', () {
    test('the Hangul, spaces aside', () {
      expect(right('ko', '학생', '학생'), isTrue);
      expect(right('ko', '학 생', '학생'), isTrue);
      expect(right('ko', '학상', '학생'), isFalse);
    });
  });

  group('Japanese', () {
    test('hiragana and katakana alike', () {
      expect(JapaneseSupport.toHiragana('ショク'), 'しょく');
      expect(right('ja', 'しょく', 'ショク'), isTrue);
      expect(right('ja', 'タベル', 'たべる'), isTrue);
      expect(right('ja', 'たべろ', 'たべる'), isFalse);
    });

    test('a kun\'yomi with okurigana: whole, with its dot, or its stem', () {
      expect(right('ja', 'たべる', 'た.べる'), isTrue);
      expect(right('ja', 'た.べる', 'た.べる'), isTrue);
      expect(right('ja', 'た', 'た.べる'), isTrue);
      expect(right('ja', 'べる', 'た.べる'), isFalse);
      // Either form counts once for a reading asked for with the others.
      expect(right('ja', 'た、く', 'た.べる / く.う', all: true), isTrue);
      expect(right('ja', 'た、たべる', 'た.べる / く.う', all: true), isFalse);
    });
  });
}

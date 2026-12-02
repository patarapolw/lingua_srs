import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/korean/korean_text_search.dart';
import 'package:lingua_srs/services/search/text_search.dart';

void main() {
  group('KoreanTextSearch.areVariants', () {
    bool v(String a, String b) => KoreanTextSearch.areVariants(a, b);

    test('identical forms', () {
      expect(v('아름답다', '아름답다'), isTrue);
      expect(v('  아름답다 ', '아름답다'), isTrue);
    });

    test('dictionary form and conjugated forms', () {
      expect(v('아름답다', '아름답고'), isTrue);
      expect(v('먹다', '먹었습니다'), isTrue);
      expect(v('공부하다', '공부해요'), isTrue);
      expect(v('크다', '크고'), isTrue);
      expect(v('가다', '가고'), isTrue);
    });

    test('is symmetric', () {
      expect(v('먹었습니다', '먹다'), isTrue);
      expect(v('아름답고', '아름답다'), isTrue);
    });

    test('nouns with particles', () {
      expect(v('사과', '사과를'), isTrue);
      expect(v('학교', '학교에'), isTrue);
    });

    test('ㅂ-irregular attributive forms (needs the optional gap fix)', () {
      expect(v('아름답다', '아름다운'), isTrue);
      expect(v('춥다', '추운'), isTrue);
    });

    test('different words are not variants', () {
      expect(v('크다', '작다'), isFalse);
      expect(v('배', '배우다'), isFalse);
      expect(v('가다', '가방'), isFalse);
      expect(v('아이', '아'), isFalse);
    });

    test('phrases need the same number of words', () {
      expect(v('잘 지내다', '잘 지내고'), isTrue);
      expect(v('잘 지내다', '지내다'), isFalse);
    });

    test('empty input is never a variant', () {
      expect(v('', ''), isFalse);
      expect(v('', '크다'), isFalse);
    });
  });

  group('Japanese and Chinese text (#293)', () {
    bool m(String query, String target, [String translation = '']) =>
        TextSearch.matches(
          query: query,
          targetText: target,
          translationText: translation,
        );

    test('a part of a word or sentence finds it', () {
      expect(m('学生', '学生们'), isTrue);
      expect(m('学生', '大学生'), isTrue);
      expect(m('食べ', '食べる'), isTrue);
      expect(m('すし', '今日はすしを食べました。'), isTrue);
    });

    test('every word of a query is looked for', () {
      expect(m('学生 先生', '他是学生，她是先生'), isTrue);
      expect(m('すし 食べる', 'すしを食べる'), isTrue);
      expect(m('学生 医生', '他是学生'), isFalse);
      expect(m('学校 食べる', 'すしを食べる', 'eat sushi'), isFalse);
    });

    test('tokens keep kana and Han characters', () {
      expect(TextSearch.tokenize('食べる'), containsAll(['食べる', '食べ']));
      expect(TextSearch.tokenize('学生们'), containsAll(['学生们', '学生']));
      // Scripts are words of their own.
      expect(TextSearch.tokenize('すしsushi'), containsAll(['すし', 'sushi']));
    });

    test('identical words are variants; parts of them are not', () {
      expect(KoreanTextSearch.areVariants('すし', 'すし'), isTrue);
      expect(KoreanTextSearch.areVariants('学生', '学生们'), isFalse);
    });

    test('Korean results do not change', () {
      expect(m('먹다', '저는 밥을 먹었습니다'), isTrue);
      expect(KoreanTextSearch.areVariants('먹다', '먹었습니다'), isTrue);
      expect(TextSearch.tokenize('학교에'), contains('학교'));
    });
  });
}

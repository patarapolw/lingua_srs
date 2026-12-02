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

  group('Sentence search', () {
    test('Sentence search tokenizes Korean words and common inflections', () {
      expect(
        TextSearch.matches(
          query: '목적지',
          targetText: '우리가 **목적지**에 거의 도착했어요',
          translationText: 'We have almost arrived at our destination',
        ),
        isTrue,
      );
      expect(
        TextSearch.matches(
          query: '도착하다',
          targetText: '기차가 곧 도착했어요',
          translationText: 'The train arrived soon',
        ),
        isTrue,
      );
      expect(
        TextSearch.matches(
          query: '보다',
          targetText: '이 영화를 봤어요',
          translationText: 'I watched this movie',
        ),
        isTrue,
      );
      expect(
        TextSearch.matches(
          query: '이용하다',
          targetText: '이 서비스를 이용합니다',
          translationText: 'Use this service',
        ),
        isTrue,
      );
      expect(
        TextSearch.matches(
          query: 'destination',
          targetText: '최종 목적지가 어디예요?',
          translationText: 'Where is your final destination?',
        ),
        isTrue,
      );
      expect(
        TextSearch.matches(
          query: '학교 복잡하다',
          targetText: '학교에서 공부해요',
          translationText: 'I study at school',
        ),
        isFalse,
      );
    });

    test('Sentence search detects Korean irregular verbs', () {
      bool m(String q, String target) =>
          TextSearch.matches(query: q, targetText: target, translationText: '');

      // ㄷ irregular
      expect(m('듣다', '음악을 들었어요'), isTrue);
      expect(m('듣다', '이 노래를 들으세요'), isTrue);
      expect(m('걷다', '공원에서 걸었다'), isTrue);
      // ㅂ irregular
      expect(m('돕다', '친구가 도와요'), isTrue);
      expect(m('춥다', '어제 날씨가 추웠어요'), isTrue);
      // 르 irregular
      expect(m('모르다', '저는 몰라요'), isTrue);
      // 으 drop
      expect(m('쓰다', '편지를 썼어요'), isTrue);
      // ㅎ irregular
      expect(m('그렇다', '네, 그래요'), isTrue);
      // vowel contraction (previously in the hardcoded table)
      expect(m('보다', '영화를 봤어요'), isTrue);
      expect(m('가다', '학교에 갔다'), isTrue);
      expect(m('오다', '친구가 왔어요'), isTrue);
      expect(m('주다', '책을 줘요'), isTrue);
      expect(m('되다', '의사가 돼요'), isTrue);
      expect(m('마시다', '커피를 마셔요'), isTrue);
    });

    test('Irregular verb expansion does not add false positives', () {
      bool m(String q, String target) =>
          TextSearch.matches(query: q, targetText: target, translationText: '');

      expect(m('가다', '그 사람은 학생이에요'), isFalse);
      expect(m('돕다', '학교에서 공부해요'), isFalse);
      expect(m('넣다', '내 친구'), isFalse);
      expect(m('듣다', '저는 학교에 가요'), isFalse);
    });
  });
}

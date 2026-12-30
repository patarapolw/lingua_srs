import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/services/study/word_readiness.dart';

void main() {
  Set<String> pieces(String text) => text.split('').toSet();

  test('knownShare is the share of pieces known, 0 without pieces', () {
    expect(knownShare(pieces('安静'), {'安'}), 0.5);
    expect(knownShare(pieces('安心'), {'安', '心'}), 1);
    expect(knownShare(const {}, {'安'}), 0);
  });

  test('hasKnownSentence needs one sentence known apart from the word', () {
    bool check(List<String> sentences) =>
        hasKnownSentence(pieces('小狗'), sentences.map(pieces), {'我', '有'});

    expect(check(['我有小狗']), isTrue);
    expect(check(['他有小狗', '我有小狗']), isTrue);
    expect(check(['他有小狗']), isFalse);
    expect(check([]), isFalse);
    expect(
      hasKnownSentence(pieces('小狗'), [const {}], {'我'}),
      isFalse,
      reason: 'a sentence without pieces does not count',
    );
  });

  test('SentenceWords finds a word in any of its forms, as its language '
      'does', () {
    bool has(SentenceWords words, String language, List<String> forms) => words
        .hasAny(forms.expand(LanguageSupport.of(language).findInSentences));
    final chinese = SentenceWords(['人民很安静。', '他們有小狗。', '静安', '买T恤']);

    expect(has(chinese, 'zh-CN', ['人民']), isTrue);
    expect(has(chinese, 'zh-CN', ['小猫', '小狗']), isTrue);
    expect(has(chinese, 'yue', ['小狗']), isTrue);
    expect(has(chinese, 'zh-CN', ['T恤']), isTrue);
    expect(has(chinese, 'zh-CN', ['人']), isFalse, reason: 'part of 人民');
    expect(has(chinese, 'zh-CN', ['民人']), isFalse, reason: 'apart');
    expect(has(chinese, 'zh-CN', ['', ' ']), isFalse);
    expect(has(SentenceWords(), 'zh-CN', ['人民']), isFalse);

    // The same sentences, looked up as another language does.
    final mixed = SentenceWords(['Der HUND schläft.', '집에 가요.', '本を読んだ。']);
    expect(has(mixed, 'de', ['Hund']), isTrue);
    expect(has(mixed, 'ko', ['가다']), isTrue);
    expect(has(mixed, 'ja', ['読む']), isTrue);
    expect(has(mixed, 'de', ['가다', '読む', 'Hun']), isFalse);
  });

  test('looking for a lesson of words in 3,000 sentences stays quick', () {
    // A bound with a wide margin, to catch going over every sentence for each
    // word or form, not to time it.
    const sentences = {
      'ko': '친구와 같이 학교에 가서 점심을 먹었어요',
      'ja': '友達といっしょに学校へ行って、昼ごはんを食べました',
      'es': 'Voy a la escuela con mi amigo y comemos juntos',
      'fr': "Je vais à l'école avec mon ami et nous mangeons ensemble",
    };
    const words = {
      'ko': ['가르치다', '어렵다', '도서관', '모르다', '듣다'],
      'ja': ['教える', 'むずかしい', '図書館', 'いす', 'わかる'],
      'es': ['enseñar', 'difícil', 'biblioteca', 'saber', 'oír'],
      'fr': ['enseigner', 'difficile', 'bibliothèque', 'être', 'se lever'],
    };
    for (final language in sentences.keys) {
      final support = LanguageSupport.of(language);
      final watch = Stopwatch()..start();
      final seen = SentenceWords([
        for (var i = 0; i < 3000; i++) '${sentences[language]} $i.',
      ]);
      for (var i = 0; i < 100; i++) {
        final word = words[language]![i % 5];
        expect(seen.hasAny(support.findInSentences(word)), isFalse);
      }
      expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
    }
  });
}

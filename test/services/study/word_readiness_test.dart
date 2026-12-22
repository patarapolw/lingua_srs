import 'package:flutter_test/flutter_test.dart';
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

  test('SentenceWords finds words of two characters or more, in any form', () {
    final words = SentenceWords(['人民很安静。', '他們有小狗。', '静安']);

    expect(words.hasAny(['人民']), isTrue);
    expect(words.hasAny(['小猫', '小狗']), isTrue);
    expect(words.hasAny(['人']), isFalse, reason: 'part of 人民');
    expect(words.hasAny(['民人']), isFalse, reason: 'both characters, apart');
    expect(words.hasAny(['', ' ']), isFalse);
    expect(SentenceWords(const []).hasAny(['人民']), isFalse);
  });
}

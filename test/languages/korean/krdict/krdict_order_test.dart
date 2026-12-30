import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/korean/krdict/krdict_data.dart';
import 'package:lingua_srs/languages/korean/krdict/krdict_order.dart';

import '../../../support/krdict_sample.dart';

void main() {
  var id = 0;
  setUp(() => id = 0);
  KrdictEntry entry(
    String word, {
    int rank = 0,
    String pos = '명사',
    List<String> examples = const [],
  }) => KrdictEntry(
    id: ++id,
    word: word,
    rank: rank,
    tags: ['partOfSpeech:$pos'],
    senses: [
      KrdictSense(
        korean: '',
        english: '',
        glosses: const [],
        examples: examples,
      ),
    ],
  );
  List<int> order(List<KrdictEntry> entries) => [
    for (final entry in KrdictOrder.sorted(entries)) entry.id,
  ];

  test('puts the words most sentences use first, in any form', () {
    final entries = [
      entry('가구', examples: ['학교에서 밥을 먹어요.', '밥을 먹었다.']),
      entry('먹다', pos: '동사'),
      entry('밥'),
      entry('학교'),
      entry('춥다', pos: '형용사', examples: ['추운 학교에서는 밥을 먹는다.']),
    ];
    expect(KrdictOrder.uses(entries), [0, 3, 3, 2, 1]);
    // Those used as often are in alphabetical order.
    expect(order(entries), [2, 3, 4, 5, 1]);
  });

  test('keeps the levels first', () {
    final entries = [
      entry('정부', rank: 1, examples: ['정부가 한다.', '정부는 크다.']),
      entry('가구'),
      entry('제주도', rank: KrdictRank.unranked, examples: ['정부의 제주도.']),
    ];
    expect(order(entries), [2, 1, 3]);
  });

  test('counts a form of several words for those of the lowest level', () {
    final entries = [
      entry('우리다', rank: 2, pos: '동사'),
      entry('할', rank: 2),
      entry('우리', pos: '대명사'),
      entry('하다', pos: '동사'),
      entry('가구', examples: ['우리 할 일.', '우리 하지 말자.']),
    ];
    expect(KrdictOrder.uses(entries), [0, 0, 2, 2, 0]);
  });

  test('counts a short or joined form for the word it is of', () {
    final entries = [
      entry('게', rank: 1, examples: ['게가 기어간다.', '게 한 마리.']),
      entry('걸다', pos: '동사'),
      entry('말로', rank: 2),
      entry('것', pos: '의존 명사'),
      entry('말'),
      entry('가구', examples: ['좋은 게 많다.', '아는 걸 말로 한다.', '그런 건 없다.']),
    ];
    expect(KrdictOrder.uses(entries), [2, 0, 0, 3, 1, 0]);
  });

  test('counts such a form as any other when its word is not there', () {
    final entries = [
      entry('게', examples: ['좋은 가구.']),
      entry('가구', examples: ['좋은 게 많다.']),
    ];
    expect(KrdictOrder.uses(entries).first, 1);
  });

  test('counts an example for its own word among those spelled the same, and '
      'shares other sentences by their examples', () {
    final entries = [
      entry('말', examples: ['말이 달린다.']),
      entry('말', examples: ['말을 했다.', '말이 많다.', '말은 쉽다.']),
      entry('가구', examples: ['그 말이 맞다.', '말을 들었다.']),
    ];
    final [horse, speech, _] = KrdictOrder.uses(entries);
    // 1.5 and 3.5 parts of the two sentences of neither.
    expect(horse, closeTo(1 + 2 * 1.5 / 5, 1e-9));
    expect(speech, closeTo(3 + 2 * 3.5 / 5, 1e-9));
    expect(order(entries), [2, 1, 3]);
  });

  test('does not count a name in the sentences for the word it looks like', () {
    final entries = [
      entry('지수', examples: ['물가 지수가 올랐다.']),
      entry('가구', examples: ['지수는 갔다.', '지수가 왔다.', '김 씨가 왔다.']),
      entry('김'),
    ];
    expect(KrdictOrder.uses(entries), [1, 0, 0]);
  });

  test('puts affixes last in their level, and finds phrases whole', () {
    final entries = [
      entry('-들', pos: '접사', examples: ['친구들이 왔다.']),
      entry('마음에 들다', examples: ['옷이 마음에 들어요.']),
      entry('-게 되다', examples: ['가게 되었다.']),
      entry('친구', examples: ['마음에 드는 친구.', '마음에 없다.']),
    ];
    expect(KrdictOrder.uses(entries), [0, 2, 0, 2]);
    expect(order(entries), [2, 4, 3, 1]);
  });

  test('gives one order, whatever order the entries come in', () {
    // Shares of thirds and sevenths, which add up differently in another
    // order.
    final entries = [
      for (var i = 0; i < 7; i++)
        entry('말', examples: [for (var n = 0; n < i; n++) '말이 $i $n.']),
      for (var i = 0; i < 9; i++) entry('가구', examples: ['말은 $i. 눈은 $i.']),
      for (var i = 0; i < 3; i++) entry('눈'),
    ];
    final once = order(entries);
    expect(order([...entries.reversed]), once);
    expect(order(KrdictOrder.sorted(entries)), once);
  });

  test('puts a file it made in the same order again', () {
    final (header, entries) = krdictSample;
    final sorted = KrdictOrder.sorted(entries);
    final file = [...KrdictFormat.encode(header, sorted)];
    final (again, read) = KrdictFormat.decode(file);
    expect(again.date, header.date);
    expect([...KrdictFormat.encode(again, KrdictOrder.sorted(read))], file);
  });

  test('counts a sentence of several words once', () {
    final entries = [
      entry('밥', examples: ['밥은 밥이다.', '밥이 많다.']),
      entry('반찬', examples: ['밥이 많다.']),
    ];
    expect(KrdictOrder.uses(entries).last, 0);
  });
}

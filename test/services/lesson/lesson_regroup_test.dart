import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/services/lesson/lesson_regroup.dart';

void main() {
  var next = 0;

  /// A word whose pieces are the characters of [pieces].
  VocabItem word(String pieces, {bool reviewed = false}) {
    final vocab = VocabItem(
      id: 'w${next++}',
      targetWord: pieces,
      translation: 'meaning $next',
      pos: 'noun',
    );
    if (reviewed) vocab.cardTargetToNative.status = SrsStatus.review;
    return vocab;
  }

  List<VocabItem> many(int count, String pieces, {bool reviewed = false}) => [
    for (var i = 0; i < count; i++) word(pieces, reviewed: reviewed),
  ];

  List<RegroupLesson> plan(
    Iterable<VocabItem> words,
    Set<String> known, {
    Map<VocabItem, String> sentences = const {},
    Iterable<VocabItem> seen = const [],
    bool hasPieces = true,
    Map<VocabItem, double> use = const {},
  }) => LessonRegroup.plan(
    words,
    piecesOf: (word) => hasPieces ? word.targetWord.split('').toSet() : {},
    known: known,
    sentencePiecesOf: (word) => [?sentences[word]?.split('').toSet()],
    isReviewed: (word) => !word.cardTargetToNative.isNewCard,
    isInSeenSentence: seen.contains,
    useOf: (word) => use[word] ?? 0,
    piecesName: hasPieces ? 'characters' : null,
  );

  test('words go by tier: reviewed, then by the share of pieces known', () {
    final reviewed = many(25, '学生', reviewed: true);
    final ready = many(25, '安心');
    final some = many(30, '安猫');
    final none = many(20, '猫狗');
    final lessons = plan([...none, ...some, ...ready, ...reviewed], {'安', '心'});

    expect(lessons.map((lesson) => lesson.name), [
      'Reviewed',
      'Ready',
      'Some known',
      'New characters',
    ]);
    expect(lessons.map((lesson) => lesson.tier), [
      RegroupTier.reviewed,
      RegroupTier.ready,
      RegroupTier.someKnown,
      RegroupTier.newPieces,
    ]);
    expect(lessons.map((lesson) => lesson.words), [
      reviewed,
      ready,
      some,
      none,
    ]);
  });

  test('new words of seen sentences come after the reviewed ones, whatever '
      'share of their pieces is known', () {
    final reviewed = many(25, '学生', reviewed: true);
    final ready = many(25, '安心');
    final some = many(30, '安猫');
    final none = many(20, '猫狗');
    final seenNone = many(10, '猫狗');
    final seenSome = word('安猫');
    final seenSomeWithSentence = word('安狗');
    final seenReady = many(10, '安心');
    final lessons = plan(
      [
        ...none,
        ...seenNone,
        ...some,
        seenSome,
        seenSomeWithSentence,
        ...ready,
        ...seenReady,
        ...reviewed,
      ],
      {'安', '心'},
      // A reviewed word in a seen sentence stays with the reviewed ones.
      seen: {
        ...seenNone,
        seenSome,
        seenSomeWithSentence,
        ...seenReady,
        reviewed.first,
      },
      sentences: {seenSome: '安猫很心', seenSomeWithSentence: '心安狗'},
    );

    expect(lessons.map((lesson) => (lesson.name, lesson.tier)), [
      ('Reviewed', RegroupTier.reviewed),
      ('Seen', RegroupTier.seen),
      ('Ready', RegroupTier.ready),
      ('Some known', RegroupTier.someKnown),
      ('New characters', RegroupTier.newPieces),
    ]);
    expect(lessons.map((lesson) => lesson.words), [
      reviewed,
      [...seenReady, seenSomeWithSentence, seenSome, ...seenNone],
      ready,
      some,
      none,
    ]);
  });

  test('fewer than 20 seen words go to the front of the next tier', () {
    final seen = many(19, '猫狗');
    final ready = many(25, '安心');
    final lessons = plan([...ready, ...seen], {'安', '心'}, seen: seen);

    expect(lessons.single.name, 'Ready');
    expect(lessons.single.words, [...seen, ...ready]);
  });

  test('fewer than 20 reviewed words go to the front of the seen ones', () {
    final reviewed = many(3, '安', reviewed: true);
    final seen = many(20, '猫狗');
    final lessons = plan([...seen, ...reviewed], {'安'}, seen: seen);

    expect(lessons.single.name, 'Seen');
    expect(lessons.single.words, [...reviewed, ...seen]);
  });

  test('without pieces: Reviewed, Seen and New, in the given order', () {
    final words = many(450, '가방');
    final seen = [
      for (final (i, word) in words.indexed)
        if (i.isEven) word,
    ];
    final fresh = [
      for (final (i, word) in words.indexed)
        if (i.isOdd) word,
    ];
    final reviewed = many(20, '학생', reviewed: true);
    final lessons = plan(
      [...words, ...reviewed],
      const {},
      seen: seen,
      hasPieces: false,
    );

    expect(lessons.map((lesson) => lesson.name), [
      'Reviewed',
      for (var i = 1; i <= 3; i++) 'Seen $i/3',
      for (var i = 1; i <= 3; i++) 'New $i/3',
    ]);
    expect(lessons.expand((lesson) => lesson.words), [
      ...reviewed,
      ...seen,
      ...fresh,
    ]);
  });

  test('a word is in one lesson however often it is given', () {
    final words = many(20, '猫狗');

    expect(plan([...words, ...words], const {}).single.words, words);
  });

  test('larger shares first within a tier, then in the given order', () {
    final third = word('安猫狗');
    final half = word('安猫');
    final twoThirds = word('安心狗');
    final filler = many(20, '安猫狗');
    final lessons = plan([third, half, ...filler, twoThirds], {'安', '心'});

    expect(lessons.single.tier, RegroupTier.someKnown);
    expect(lessons.single.words, [twoThirds, half, third, ...filler]);
  });

  test('of the same share, new words with a sentence of known pieces come '
      'first', () {
    final half = word('安猫');
    final halfWithSentence = word('安狗');
    final twoThirds = word('安心狗');
    final filler = many(20, '安猫狗');
    final reviewed = [
      ...many(20, '安', reviewed: true),
      word('心', reviewed: true),
    ];
    final lessons = plan(
      [half, halfWithSentence, ...filler, twoThirds, ...reviewed],
      {'安', '心'},
      sentences: {
        half: '安猫很心',
        halfWithSentence: '心安狗',
        // Only new words: the reviewed ones keep their order.
        reviewed.last: '安心',
      },
    );

    expect(lessons.map((lesson) => lesson.words), [
      reviewed,
      [twoThirds, halfWithSentence, half, ...filler],
    ]);
  });

  test('of the same share and sentences, the most used words come first', () {
    final [a, b, c, d] = many(4, '安猫');
    final known = word('安心');
    final withSentence = word('安狗');
    final fresh = many(20, '猫狗');
    final lessons = plan(
      [a, b, ...fresh, c, d, withSentence, known],
      {'安', '心'},
      sentences: {withSentence: '心安狗'},
      // Being used never puts a word before one that is more ready.
      use: {b: 1, d: 3.5, fresh[7]: 9},
    );
    expect(lessons.expand((lesson) => lesson.words), [
      known,
      withSentence,
      d,
      b,
      a,
      c,
      fresh[7],
      ...fresh.where((word) => word != fresh[7]),
    ]);
  });

  test('a tier of over 100 is split into lessons of nearly equal size', () {
    final lessons = plan(many(250, '猫'), const {});

    expect(lessons.map((lesson) => lesson.name), [
      'New characters 1/3',
      'New characters 2/3',
      'New characters 3/3',
    ]);
    expect(lessons.map((lesson) => lesson.words.length), [84, 83, 83]);
  });

  test('a tier of under 20 goes into the next, the last into the one '
      'before', () {
    final reviewed = many(5, '学', reviewed: true);
    final ready = many(40, '安心');
    final none = many(3, '猫');
    final lessons = plan([...reviewed, ...ready, ...none], {'安', '心'});

    expect(lessons.map((lesson) => lesson.name), ['Ready']);
    expect(lessons.single.words, [...reviewed, ...ready, ...none]);
  });

  test('a folder of fewer than 20 words is one lesson', () {
    expect(plan(many(3, '猫'), const {}).single.words, hasLength(3));
  });
}

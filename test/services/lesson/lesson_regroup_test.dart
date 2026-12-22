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
  }) => LessonRegroup.plan(
    words,
    piecesOf: (word) => word.targetWord.split('').toSet(),
    known: known,
    sentencePiecesOf: (word) => [?sentences[word]?.split('').toSet()],
    isReviewed: (word) => !word.cardTargetToNative.isNewCard,
    piecesName: 'characters',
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

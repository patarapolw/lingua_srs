import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/vocab_merge_set.dart';

import '../support/app_harness.dart';

void main() {
  List<List<String>> ids(List<VocabMergeSet> sets) => [
    for (final set in sets) [for (final w in set.words) w.id],
  ];

  group('survivor', () {
    test('needs a choice only when two or more words have reviews', () {
      expect(
        VocabMergeSet([vg('a', '가', 'x'), vg('b', '가', 'y')]).needsChoice,
        isFalse,
      );
      expect(
        VocabMergeSet([vg('a', '가', 'x'), vg('b', '가', 'y', reviews: 2)])
            .needsChoice,
        isFalse,
      );
      expect(
        VocabMergeSet([
          vg('a', '가', 'x', reviews: 1),
          vg('b', '가', 'y', reviews: 2),
        ]).needsChoice,
        isTrue,
      );
    });

    test('defaults to the most reviewed, the first one on a tie', () {
      expect(
        VocabMergeSet([
          vg('a', '가', 'x', reviews: 1),
          vg('b', '가', 'y', reviews: 3),
          vg('c', '가', 'z', reviews: 3),
        ]).defaultSurvivor.id,
        'b',
      );
      expect(
        VocabMergeSet([vg('a', '가', 'x'), vg('b', '가', 'y')])
            .defaultSurvivor
            .id,
        'a',
      );
    });

    test('absorbs every other word', () {
      final set = VocabMergeSet([
        vg('a', '가', 'x'),
        vg('b', '가', 'y'),
        vg('c', '가', 'z'),
      ]);
      expect(set.absorbedIds('b'), ['a', 'c']);
    });

    test('needs two words', () {
      expect(() => VocabMergeSet([vg('a', '가', 'x')]), throwsArgumentError);
    });
  });

  group('fromPairs', () {
    final a = vg('a', '가', 'x');
    final b = vg('b', '가', 'y');
    final c = vg('c', '가', 'z');
    final d = vg('d', '나', 'x');
    final e = vg('e', '나', 'y');

    test('keeps separate pairs apart, in order', () {
      expect(ids(VocabMergeSet.fromPairs([(a, b), (d, e)])), [
        ['a', 'b'],
        ['d', 'e'],
      ]);
    });

    test('joins pairs that share a word', () {
      expect(ids(VocabMergeSet.fromPairs([(a, b), (b, c)])), [
        ['a', 'b', 'c'],
      ]);
      expect(ids(VocabMergeSet.fromPairs([(a, b), (c, b)])), [
        ['a', 'b', 'c'],
      ]);
    });

    test('a pair can join two sets into the earlier one', () {
      expect(ids(VocabMergeSet.fromPairs([(a, b), (d, e), (c, d), (b, c)])), [
        ['a', 'b', 'd', 'e', 'c'],
      ]);
    });

    test('ignores a pair already in one set', () {
      expect(ids(VocabMergeSet.fromPairs([(a, b), (b, a)])), [
        ['a', 'b'],
      ]);
    });
  });
}

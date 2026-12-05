import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/models/vocab_merge_record.dart';
import 'package:lingua_srs/services/search/vocab_picker_search.dart';

VocabGroup vg(
  String id,
  String ko,
  String en, {
  String pos = 'adjectives',
  int reviews = 0,
}) => VocabGroup(
  id: id,
  entry: VocabItem(id: id, targetWord: ko, translation: en, pos: pos),
  reviews: reviews,
)..lessonTitles.add('L');

void main() {
  final current = vg('cur', '아름답다', 'beautiful');
  final pool = [
    current,
    vg('same', '아름답다', 'to be beautiful'), // same Korean and same meaning
    vg('variant', '아름답고', 'pretty'), // variant Korean only
    vg('meaning', '예쁘다', 'beautiful'), // same meaning, other Korean
    vg('related', '귀엽다', 'cute and beautiful'), // shares a whole word
    vg('other', '크다', 'big'),
  ];

  group('VocabPickerSearch.suggest', () {
    test('ranks same Korean, variants, same meaning, related meaning', () {
      final hits = VocabPickerSearch.suggest(current, pool);
      expect(hits.map((h) => h.group.id), [
        'same',
        'variant',
        'meaning',
        'related',
      ]);
    });

    test('explains each suggestion', () {
      final byId = {
        for (final h in VocabPickerSearch.suggest(current, pool)) h.group.id: h,
      };
      expect(byId['same']!.matches, {
        PickerMatch.sameKorean,
        PickerMatch.sameMeaning,
      });
      expect(byId['variant']!.matches, {PickerMatch.similarKorean});
      expect(byId['meaning']!.matches, {PickerMatch.sameMeaning});
      expect(byId['related']!.matches, {PickerMatch.similarMeaning});
    });

    test('never suggests itself or unrelated words', () {
      final ids = VocabPickerSearch.suggest(
        current,
        pool,
      ).map((h) => h.group.id);
      expect(ids, isNot(contains('cur')));
      expect(ids, isNot(contains('other')));
    });

    test('respects the limit', () {
      expect(VocabPickerSearch.suggest(current, pool, limit: 2), hasLength(2));
    });

    test('a prefix-level English match alone is not a suggestion', () {
      final cur = vg('a', '크다', 'huge');
      final hits = VocabPickerSearch.suggest(cur, [
        cur,
        vg('b', '거대하다', 'hug'),
      ]);
      expect(hits, isEmpty);
    });
  });

  group('VocabPickerSearch.search', () {
    List<String> ids(String q) => VocabPickerSearch.search(
      q,
      current,
      pool,
    ).map((h) => h.group.id).toList();

    test('an empty query returns nothing', () => expect(ids('  '), isEmpty));

    test('exact Korean form first', () {
      expect(ids('예쁘다').first, 'meaning');
    });

    test('typing the start of a Korean word finds same and variant forms', () {
      expect(ids('아름'), ['same', 'variant']);
    });

    test(
      'a conjugated Korean query finds the dictionary form and variants',
      () {
        final found = ids('아름답습니다');
        expect(found, containsAll(['same', 'variant']));
        expect(found, isNot(contains('meaning')));
      },
    );

    test('English query searches meanings', () {
      expect(ids('pretty'), ['variant']);
      expect(ids('beautiful'), containsAll(['same', 'meaning', 'related']));
    });

    test('mixed Korean and English queries use both', () {
      expect(ids('예쁘다 beautiful'), contains('meaning'));
    });

    test('the old substring match on the label still works', () {
      expect(ids('ful'), containsAll(['same', 'meaning', 'related']));
    });

    test('never returns the current vocabulary', () {
      expect(ids('아름답다'), isNot(contains('cur')));
    });

    test('respects the limit', () {
      expect(
        VocabPickerSearch.search('beautiful', current, pool, limit: 1),
        hasLength(1),
      );
    });
  });

  group('VocabPickerSearch.likelyDuplicates', () {
    // Sets of sets compare by identity, so a pair is its sorted ids.
    String key(String x, String y) => ([x, y]..sort()).join('|');
    Set<String> pairIds(List<DuplicatePair> pairs) => {
      for (final p in pairs) key(p.a.id, p.b.id),
    };

    test('pairs same Korean, Korean variants and same meanings', () {
      final pairs = pairIds(VocabPickerSearch.likelyDuplicates(pool));
      expect(pairs, contains(key('cur', 'same')));
      expect(pairs, contains(key('cur', 'variant')));
      expect(pairs, contains(key('cur', 'meaning')));
      expect(pairs.where((p) => p.contains('other')), isEmpty);
    });

    test('best pairs first, each pair once, with its matches', () {
      final pairs = VocabPickerSearch.likelyDuplicates(pool);
      expect({pairs.first.a.id, pairs.first.b.id}, {'cur', 'same'});
      expect(pairs.first.matches, contains(PickerMatch.sameKorean));
      expect(pairIds(pairs), hasLength(pairs.length));
    });

    group('pairs whose merge needs a choice come first', () {
      // Three pairs alike enough to be found, each of one Korean word.
      final words = [
        vg('pear-a', '배', 'pear', pos: 'nouns'),
        vg('pear-b', '배', 'pear', pos: 'nouns'),
        vg('water-a', '물', 'water', pos: 'nouns', reviews: 3),
        vg('water-b', '물', 'the water', pos: 'nouns'),
        vg('big-a', '크다', 'big', reviews: 2),
        vg('big-b', '크다', 'to be big', reviews: 5),
      ];
      List<Set<String>> order(List<DuplicatePair> pairs) => [
        for (final pair in pairs) {pair.a.id, pair.b.id},
      ];
      final expected = [
        {'big-a', 'big-b'}, // both reviewed: which progress to keep?
        {'water-a', 'water-b'}, // one reviewed
        {'pear-a', 'pear-b'}, // neither, though the best match
      ];

      test('in likelyDuplicates', () {
        expect(order(VocabPickerSearch.likelyDuplicates(words)), expected);
      });

      test('off the UI thread too', () async {
        expect(
          order(await VocabPickerSearch.likelyDuplicatesInBackground(words)),
          expected,
        );
      });

      test('before the limit, so none is cut off', () {
        final pairs = VocabPickerSearch.likelyDuplicates(words, limit: 1);
        expect(order(pairs), [expected.first]);
      });
    });

    test('keeps an irregular stem with its other form', () {
      final pairs = pairIds(
        VocabPickerSearch.likelyDuplicates([
          vg('a', '듣다', 'to listen', pos: 'verbs'),
          vg('b', '들어', 'listen', pos: 'verbs'),
          vg('c', '크다', 'big'),
        ]),
      );
      expect(pairs, contains(key('a', 'b')));
    });

    test('finds nothing among unrelated words', () {
      expect(
        VocabPickerSearch.likelyDuplicates([
          vg('a', '크다', 'big'),
          vg('b', '물', 'water', pos: 'nouns'),
        ]),
        isEmpty,
      );
    });
  });

  group('VocabPickerSearch.searchAll', () {
    test('finds words by Korean or English, best first', () {
      expect(
        VocabPickerSearch.searchAll('아름답다', pool).map((g) => g.id).take(2),
        unorderedEquals(['cur', 'same']),
      );
      expect(VocabPickerSearch.searchAll('big', pool).map((g) => g.id), [
        'other',
      ]);
      expect(VocabPickerSearch.searchAll('  ', pool), isEmpty);
    });
  });

  test(
    'likelyDuplicatesInBackground finds what likelyDuplicates does',
    () async {
      final background = await VocabPickerSearch.likelyDuplicatesInBackground(
        pool,
      );
      final direct = VocabPickerSearch.likelyDuplicates(pool);
      // Match sets compare by identity, so each pair is compared as text.
      String describe(DuplicatePair p) =>
          '${p.a.id} ${p.b.id} ${p.score} '
          '${[for (final m in p.matches) m.name]..sort()}';
      expect(background.map(describe), direct.map(describe));
    },
  );

  test('likelyDuplicates stays quick for words with no Hangul or meaning', () {
    // Before, every such word shared one empty key and all were compared.
    final words = [
      for (var i = 0; i < 4000; i++)
        vg(
          'w$i',
          String.fromCharCodes([0x4E00 + i, 0x4E00 + i * 7 % 20000]),
          '',
        ),
      vg('a', 'water', 'agua'),
      vg('b', 'Water', 'agua'),
    ];
    final watch = Stopwatch()..start();
    final pairs = VocabPickerSearch.likelyDuplicates(words);
    expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    expect(
      pairs.where((p) => {p.a.id, p.b.id}.containsAll(['a', 'b'])),
      hasLength(1),
    );
  });
}

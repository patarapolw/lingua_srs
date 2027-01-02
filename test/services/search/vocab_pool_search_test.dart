import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/models/vocab_merge_record.dart';
import 'package:lingua_srs/services/search/vocab_pool_search.dart';

VocabGroup vg(
  String id,
  String ko,
  String en, {
  String pos = 'nouns',
  String notes = '',
}) => VocabGroup(
  id: id,
  entry: VocabItem(
    id: id,
    targetWord: ko,
    translation: en,
    pos: pos,
    notes: notes,
  ),
  reviews: 0,
  language: 'ko',
)..lessonTitles.add('L');

List<String> ids(List<VocabGroup> groups) => [for (final g in groups) g.id];

/// [group] with its meaning ➔ word card suspended at [at].
VocabGroup suspended(VocabGroup group, DateTime? at) {
  group.entry.cardNativeToTarget
    ..isSuspended = true
    ..suspendedAt = at;
  return group;
}

void main() {
  final eat = vg('eat', '먹다', 'to eat', pos: 'verbs');
  final drink = vg('drink', '마시다', 'to drink', pos: 'verbs');
  final apple = vg('apple', '사과', 'apple');
  final apology = vg('apology', '사과', 'apology');
  final beautiful = vg('beautiful', '아름답다', 'beautiful', pos: 'adjectives');
  final pool = [eat, drink, apple, apology, beautiful];

  group('VocabPoolSearch.search without a query', () {
    test('lists every word sorted by target, then by meaning', () {
      expect(ids(VocabPoolSearch.search('', pool)), [
        'drink',
        'eat',
        'apology',
        'apple',
        'beautiful',
      ]);
    });

    test('a blank query counts as no query', () {
      expect(VocabPoolSearch.search('   ', pool), hasLength(pool.length));
    });

    test('does not reorder or change the list it is given', () {
      final before = ids(pool);
      VocabPoolSearch.search('', pool);
      expect(ids(pool), before);
    });

    test('an empty pool gives an empty result', () {
      expect(VocabPoolSearch.search('', const []), isEmpty);
    });
  });

  group('VocabPoolSearch.search with Korean', () {
    test('finds a word by its Korean form', () {
      expect(ids(VocabPoolSearch.search('먹다', pool)), ['eat']);
    });

    test('finds Japanese and Chinese words by their own text (#293)', () {
      final cjk = [
        vg('sushi', 'すし', 'sushi'),
        vg('eat-ja', '食べる', 'to eat'),
        vg('student', '学生', 'student'),
        vg('college', '大学生', 'college student'),
      ];
      expect(ids(VocabPoolSearch.search('食べ', cjk)), ['eat-ja']);
      expect(ids(VocabPoolSearch.search('すし', cjk)), ['sushi']);
      expect(ids(VocabPoolSearch.search('学生', cjk)), ['student', 'college']);
    });

    test('finds a word by a conjugated form of it', () {
      expect(ids(VocabPoolSearch.search('아름답고', pool)), ['beautiful']);
    });

    test('words sharing a Korean form are all returned', () {
      expect(
        ids(VocabPoolSearch.search('사과', pool)),
        unorderedEquals(['apple', 'apology']),
      );
    });

    test('a Korean word that nothing has gives no result', () {
      expect(VocabPoolSearch.search('학교', pool), isEmpty);
    });
  });

  group(
    'VocabPoolSearch.search by the rules of the word\'s language (#517)',
    () {
      VocabGroup word(String id, String target, String reading, String lang) =>
          VocabGroup(
            id: id,
            entry: VocabItem(
              id: id,
              targetWord: target,
              reading: reading,
              translation: id,
              pos: 'verbs',
            ),
            reviews: 0,
            language: lang,
          );
      final words = [
        word('eat', '食べる', 'たべる', 'ja'),
        word('drink', '飲む', 'のむ', 'ja'),
        word('look', '看', 'kàn', 'zh-CN'),
      ];
      List<String> ids(String q) => [
        for (final g in VocabPoolSearch.search(q, words)) g.id,
      ];

      test('a Japanese conjugated form, in kanji or kana', () {
        expect(ids('食べました'), ['eat']);
        expect(ids('のみます'), ['drink']);
      });

      test('a Chinese reduplication', () {
        expect(ids('看看'), ['look']);
      });
    },
  );

  group('VocabPoolSearch.search with English', () {
    test('finds a word by its meaning', () {
      expect(ids(VocabPoolSearch.search('eat', pool)), ['eat']);
    });

    test('ignores case and surrounding spaces', () {
      expect(ids(VocabPoolSearch.search('  EAT ', pool)), ['eat']);
    });

    test('ranks the same meaning, then a longer one, then notes only', () {
      final longer = vg('longer', '예쁘다', 'very beautiful', pos: 'adjectives');
      final notesOnly = vg(
        'notes',
        '좋다',
        'nice',
        pos: 'adjectives',
        notes: 'beautiful',
      );
      final hits = VocabPoolSearch.search('beautiful', [
        notesOnly,
        longer,
        beautiful,
        eat,
      ]);
      expect(ids(hits), ['beautiful', 'longer', 'notes']);
    });

    test('an English word that nothing has gives no result', () {
      expect(VocabPoolSearch.search('school', pool), isEmpty);
    });
  });

  group('VocabPoolSearch.search options', () {
    test('keeps only the part of speech asked for', () {
      expect(ids(VocabPoolSearch.search('', pool, pos: 'verbs')), [
        'drink',
        'eat',
      ]);
    });

    test('the part of speech ignores case and spaces', () {
      expect(ids(VocabPoolSearch.search('', pool, pos: ' Verbs ')), [
        'drink',
        'eat',
      ]);
    });

    test('combines a query with a part of speech', () {
      expect(VocabPoolSearch.search('먹다', pool, pos: 'nouns'), isEmpty);
      expect(ids(VocabPoolSearch.search('먹다', pool, pos: 'verbs')), ['eat']);
    });

    test('limit cuts the result', () {
      expect(ids(VocabPoolSearch.search('', pool, limit: 2)), ['drink', 'eat']);
    });

    test('a limit above the size changes nothing', () {
      expect(VocabPoolSearch.search('', pool, limit: 99), hasLength(5));
    });
  });

  group('VocabPoolSearch.posLabel', () {
    test('shows underscores as spaces', () {
      expect(VocabPoolSearch.posLabel('proper_nouns'), 'proper nouns');
      expect(VocabPoolSearch.posLabel(' a__b '), 'a b');
    });

    test('leaves other parts of speech as they are', () {
      expect(VocabPoolSearch.posLabel('verbs'), 'verbs');
      expect(VocabPoolSearch.posLabel(''), '');
    });

    test('shows the section of characters by the language\'s name (#211)', () {
      expect(VocabPoolSearch.posLabel('character', language: 'ja'), 'Kanji');
      expect(VocabPoolSearch.posLabel('character', language: 'zh-CN'), 'Hanzi');
      expect(VocabPoolSearch.posLabel('character', language: 'ko'), 'Hanja');
      // A section of words in any other language.
      expect(
        VocabPoolSearch.posLabel('character', language: 'es'),
        'character',
      );
    });
  });

  group('VocabPoolSearch.posOptions', () {
    test('lists the part of speech with the most words first', () {
      // verbs: 2, nouns: 2, adjectives: 1. Equal counts go alphabetically.
      expect(VocabPoolSearch.posOptions(pool), [
        'nouns',
        'verbs',
        'adjectives',
      ]);
      final more = [
        ...pool,
        vg('a', '크다', 'big', pos: 'adjectives'),
        vg('b', '작다', 'small', pos: 'adjectives'),
      ];
      expect(VocabPoolSearch.posOptions(more), [
        'adjectives',
        'nouns',
        'verbs',
      ]);
    });

    test('counts spellings that differ in case or spaces together', () {
      final more = [
        vg('a', '집', 'house', pos: ' Nouns '),
        vg('b', '물', 'water', pos: 'nouns'),
        vg('c', '크다', 'big', pos: 'adjectives'),
      ];
      expect(VocabPoolSearch.posOptions(more), ['Nouns', 'adjectives']);
    });

    test('merges spellings that differ in case or spaces', () {
      final more = [vg('x', '집', 'house', pos: ' Nouns '), apple];
      expect(VocabPoolSearch.posOptions(more), ['Nouns']);
    });

    test('leaves out words without one', () {
      expect(
        VocabPoolSearch.posOptions([vg('x', '집', 'house', pos: '')]),
        isEmpty,
      );
    });
  });

  group('VocabPoolSearch.search with suspendedOnly', () {
    final old = suspended(vg('old', '가', 'a'), null);
    final earlier = suspended(vg('earlier', '나', 'b'), DateTime(2026, 11, 1));
    final latest = suspended(vg('latest', '다', 'c'), DateTime(2026, 12, 1));
    final studied = vg('studied', '라', 'd');
    final words = [old, studied, earlier, latest];

    test('lists only words with a suspended card, the latest first', () {
      expect(ids(VocabPoolSearch.search('', words, suspendedOnly: true)), [
        'latest',
        'earlier',
        'old',
      ]);
    });

    test('a query still orders by how well it matches', () {
      expect(ids(VocabPoolSearch.search('다', words, suspendedOnly: true)), [
        'latest',
      ]);
      expect(
        ids(VocabPoolSearch.search('라', words, suspendedOnly: true)),
        isEmpty,
      );
    });

    test('a time kept from an earlier suspension does not count', () {
      final unsuspended = vg('back', '마', 'e');
      unsuspended.entry.cardNativeToTarget.suspendedAt = DateTime(2026, 12, 2);
      expect(VocabPoolSearch.isSuspended(unsuspended), isFalse);
      expect(VocabPoolSearch.lastSuspended(unsuspended), isNull);
    });
  });
}

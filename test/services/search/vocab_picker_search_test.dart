import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/models/vocab_merge_record.dart';
import 'package:lingua_srs/services/search/vocab_picker_search.dart';

/// A word of a lesson in [language]: Korean unless said, as most of this
/// file is about Korean's stems.
VocabGroup vg(
  String id,
  String word,
  String en, {
  String pos = 'adjectives',
  int reviews = 0,
  String language = 'ko',
  String reading = '',
  String simplified = '',
  String traditional = '',
  String kanji = '',
  List<String>? sectionPath,
  bool isCharacter = false,
}) => VocabGroup(
  id: id,
  entry: VocabItem(
    id: id,
    isCharacter: isCharacter,
    targetWord: word,
    translation: en,
    pos: pos,
    reading: reading,
    simplified: simplified,
    traditional: traditional,
    kanji: kanji,
    sectionPath: sectionPath,
  ),
  reviews: reviews,
  language: language,
)..lessonTitles.add('L');

/// A word of a Japanese lesson.
VocabGroup ja(
  String id,
  String word,
  String en, {
  String reading = '',
  String kanji = '',
  String pos = 'verbs',
  List<String>? sectionPath,
  bool isCharacter = false,
}) => vg(
  id,
  word,
  en,
  pos: pos,
  isCharacter: isCharacter,
  language: 'ja',
  reading: reading,
  kanji: kanji,
  sectionPath: sectionPath,
);

/// A word of a Mainland Mandarin lesson.
VocabGroup zh(
  String id,
  String word,
  String en, {
  String reading = '',
  String traditional = '',
  String pos = 'verbs',
  bool isCharacter = false,
}) => vg(
  id,
  word,
  en,
  pos: pos,
  isCharacter: isCharacter,
  language: 'zh-CN',
  reading: reading,
  traditional: traditional,
);

/// How [b] relates to [a] by how they are written and read: 'same',
/// 'similar', or null.
String? wordRelation(VocabGroup a, VocabGroup b) {
  final matches =
      VocabPickerSearch.suggest(a, [a, b]).firstOrNull?.matches ??
      const <PickerMatch>{};
  return matches.contains(PickerMatch.sameWord)
      ? 'same'
      : matches.contains(PickerMatch.similarWord)
      ? 'similar'
      : null;
}

void main() {
  final current = vg('cur', '아름답다', 'beautiful');
  final pool = [
    current,
    vg('same', '아름답다', 'to be beautiful'), // same word and same meaning
    vg('variant', '아름답고', 'pretty'), // variant Korean only
    vg('meaning', '예쁘다', 'beautiful'), // same meaning, other Korean
    vg('related', '귀엽다', 'cute and beautiful'), // shares a whole word
    vg('other', '크다', 'big'),
  ];

  group('VocabPickerSearch.suggest', () {
    test('ranks same word, variants, same meaning, related meaning', () {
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
        PickerMatch.sameWord,
        PickerMatch.sameMeaning,
      });
      expect(byId['variant']!.matches, {PickerMatch.similarWord});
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

    test('pairs same words, Korean variants and same meanings', () {
      final pairs = pairIds(VocabPickerSearch.likelyDuplicates(pool));
      expect(pairs, contains(key('cur', 'same')));
      expect(pairs, contains(key('cur', 'variant')));
      expect(pairs, contains(key('cur', 'meaning')));
      expect(pairs.where((p) => p.contains('other')), isEmpty);
    });

    test('best pairs first, each pair once, with its matches', () {
      final pairs = VocabPickerSearch.likelyDuplicates(pool);
      expect({pairs.first.a.id, pairs.first.b.id}, {'cur', 'same'});
      expect(pairs.first.matches, contains(PickerMatch.sameWord));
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

  group('words of other languages (#517)', () {
    group('Japanese', () {
      test('the same word: written alike and read alike', () {
        expect(
          wordRelation(
            ja('a', '寿司', 'sushi', reading: 'すし', pos: 'nouns'),
            ja('b', '寿司', 'sushi roll', reading: 'すし', pos: 'nouns'),
          ),
          'same',
        );
        // A word in kana, written with its kanji.
        expect(
          wordRelation(
            ja('a', 'すし', 'sushi', kanji: '寿司', pos: 'nouns'),
            ja('b', '寿司', 'sushi', reading: 'すし', pos: 'nouns'),
          ),
          'same',
        );
      });

      test('the same kanji read differently are two words', () {
        expect(
          wordRelation(
            ja('a', '上手', 'skilful', reading: 'じょうず', pos: 'nouns'),
            ja('b', '上手', 'upper hand', reading: 'うわて', pos: 'nouns'),
          ),
          isNull,
        );
      });

      test('a conjugated form is a similar word', () {
        expect(
          wordRelation(
            ja('a', '食べる', 'to eat', reading: 'たべる'),
            ja('b', '食べました', 'ate', reading: 'たべました'),
          ),
          'similar',
        );
        expect(
          wordRelation(ja('a', '高い', 'tall'), ja('b', '高かった', 'was tall')),
          'similar',
        );
        expect(
          wordRelation(ja('a', '飲む', 'to drink'), ja('b', '飲んだ', 'drank')),
          'similar',
        );
      });

      test('a word in kana matches a word read that way, meaning alike', () {
        // Conjugated, in kana only: matched by 食べる's reading.
        expect(
          wordRelation(
            ja('a', '食べる', 'to eat', reading: 'たべる'),
            ja('b', 'たべました', 'ate, eat'),
          ),
          'similar',
        );
        expect(
          wordRelation(
            ja('a', 'すし', 'sushi', pos: 'nouns'),
            ja('b', '寿司', 'sushi', reading: 'すし', pos: 'nouns'),
          ),
          'similar',
        );
      });

      test('a word in kana with another meaning only sounds alike', () {
        expect(
          wordRelation(
            ja('a', 'はし', 'bridge', pos: 'nouns'),
            ja('b', '箸', 'chopsticks', reading: 'はし', pos: 'nouns'),
          ),
          isNull,
        );
        expect(
          wordRelation(
            ja('a', '食べる', 'to eat', reading: 'たべる'),
            ja('b', 'たべました', 'had a meal'),
          ),
          isNull,
        );
      });

      test('words that only sound alike are not related', () {
        expect(
          wordRelation(
            ja('a', '橋', 'bridge', reading: 'はし', pos: 'nouns'),
            ja('b', '箸', 'chopsticks', reading: 'はし', pos: 'nouns'),
          ),
          isNull,
        );
      });

      test('a kanji entry is not the word written with it', () {
        expect(
          wordRelation(
            ja('a', '食', 'eat', pos: 'character', isCharacter: true),
            ja('b', '食', 'food', pos: 'nouns'),
          ),
          isNull,
        );
      });
    });

    group('Chinese', () {
      test('a Hanzi entry is not the word written with it (#211)', () {
        expect(
          wordRelation(
            zh('a', '学', 'study', pos: 'character', isCharacter: true),
            zh('b', '学', 'to study', pos: 'verbs'),
          ),
          isNull,
        );
        // Two entries of the character are still the same one.
        expect(
          wordRelation(
            zh('a', '学', 'study', pos: 'character', isCharacter: true),
            zh('b', '学', 'learn', pos: 'character', isCharacter: true),
          ),
          'same',
        );
      });

      test('a Hanzi stays apart from the word off the UI thread', () async {
        final pairs = await VocabPickerSearch.likelyDuplicatesInBackground([
          zh('a', '学', 'study', pos: 'character', isCharacter: true),
          zh('b', '学', 'study', pos: 'verbs'),
          zh('c', '学', 'study', pos: 'character', isCharacter: true),
        ]);
        expect(
          [
            for (final pair in pairs) {pair.a.id, pair.b.id},
          ],
          [
            {'a', 'c'},
          ],
        );
      });

      test('Simplified and Traditional are the same word', () {
        expect(
          wordRelation(
            zh('a', '学生', 'student', traditional: '學生', pos: 'nouns'),
            zh('b', '學生', 'pupil', pos: 'nouns'),
          ),
          'same',
        );
      });

      test('the same characters read differently are two words', () {
        expect(
          wordRelation(
            zh('a', '行', 'to walk', reading: 'xing2'),
            zh('b', '行', 'row', reading: 'háng'),
          ),
          isNull,
        );
        expect(
          wordRelation(
            zh('a', '拧', 'to pinch', reading: 'ning2'),
            zh('b', '拧', 'to twist', reading: 'nǐng'),
          ),
          isNull,
        );
        // Read alike, in tone numbers or tone marks: one word.
        expect(
          wordRelation(
            zh('a', '学生', 'student', reading: 'xue2sheng5'),
            zh('b', '学生', 'pupil', reading: 'xuésheng'),
          ),
          'same',
        );
      });

      test('a reduplication is a similar word', () {
        for (final (word, form) in [
          ('看', '看看'), // AA
          ('试', '试试'),
          ('高兴', '高高兴兴'), // AABB
          ('研究', '研究研究'), // ABAB
          ('看', '看一看'), // A一A
          ('看', '看了看'), // A了A
        ]) {
          expect(
            wordRelation(zh('a', word, 'w'), zh('b', form, 'f')),
            'similar',
            reason: '$word, $form',
          );
          expect(
            wordRelation(zh('b', form, 'f'), zh('a', word, 'w')),
            'similar',
            reason: '$form, $word',
          );
        }
        // In Traditional characters too.
        expect(
          wordRelation(zh('a', '試', 'try'), zh('b', '試試', 'have a try')),
          'similar',
        );
      });

      test('a reduplication read as one is a similar word', () {
        expect(
          wordRelation(
            zh('a', '看', 'to look', reading: 'kan4'),
            zh('b', '看看', 'to have a look', reading: 'kàn kan'),
          ),
          'similar',
        );
        expect(
          wordRelation(
            zh('a', '高兴', 'happy', reading: 'gāoxìng'),
            zh('b', '高高兴兴', 'happily', reading: 'gāogāoxìngxìng'),
          ),
          'similar',
        );
      });

      test('a particle after the word alone is not', () {
        for (final form in ['看了', '看过', '看着', '看见']) {
          expect(
            wordRelation(zh('a', '看', 'to look'), zh('b', form, 'f')),
            isNull,
            reason: form,
          );
        }
      });
    });

    test('a language without rules has only words spelled the same', () {
      VocabGroup en(String id, String word) =>
          vg(id, word, '', language: 'en', pos: 'verbs');
      expect(wordRelation(en('a', 'Run'), en('b', 'run')), 'same');
      expect(wordRelation(en('a', 'run'), en('b', 'running')), isNull);
      // Korean's rules are Korean's alone.
      expect(
        wordRelation(
          vg('a', '아름답다', 'x', language: 'fr'),
          vg('b', '아름답고', 'y', language: 'fr'),
        ),
        isNull,
      );
    });

    group('typed words', () {
      final japanese = [
        ja('eat', '食べる', 'to eat', reading: 'たべる'),
        ja('drink', '飲む', 'to drink', reading: 'のむ'),
      ];
      final chinese = [
        zh('look', '看', 'to look', reading: 'kàn'),
        zh('student', '学生', 'student', traditional: '學生', pos: 'nouns'),
      ];
      List<String> found(String query, List<VocabGroup> words) => [
        for (final g in VocabPickerSearch.searchAll(query, words)) g.id,
      ];

      test('a conjugated form finds its dictionary form', () {
        expect(found('食べました', japanese), ['eat']);
        expect(found('のんだ', japanese), ['drink']);
      });

      test('a reading in kana finds the word read that way', () {
        expect(found('たべる', japanese), ['eat']);
        expect(
          VocabPickerSearch.textScore('たべる', japanese.first),
          VocabPickerSearch.textScore('食べる', japanese.first),
        );
      });

      test('a reduplication or another written form finds the word', () {
        expect(found('看看', chinese), ['look']);
        expect(found('學生', chinese), ['student']);
      });
    });

    group('likelyDuplicates', () {
      String key(String x, String y) => ([x, y]..sort()).join('|');
      final words = [
        ja('eat', '食べる', 'to eat', reading: 'たべる'),
        ja('ate', '食べました', 'ate', reading: 'たべました'),
        ja('ate-kana', 'たべました', 'ate, eat'),
        ja('bridge-kana', 'はし', 'a span', pos: 'nouns'),
        ja('see', '見る', 'to see', reading: 'みる'),
        ja('saw', '見ました', 'saw', reading: 'みました'),
        ja('sushi', 'すし', 'sushi', pos: 'nouns'),
        ja('sushi-kanji', '寿司', 'sushi', reading: 'すし', pos: 'nouns'),
        ja('bridge', '橋', 'bridge', reading: 'はし', pos: 'nouns'),
        ja('chopsticks', '箸', 'chopsticks', reading: 'はし', pos: 'nouns'),
        zh('look', '看', 'to look', reading: 'kàn'),
        zh('look-twice', '看看', 'to have a look', reading: 'kànkan'),
        zh('look-once', '看一看', 'to take a look'),
        zh('happy', '高兴', 'glad', pos: 'adjectives'),
        zh('happily', '高高兴兴', 'cheerfully', pos: 'adjectives'),
        zh('student', '学生', 'student', traditional: '學生', pos: 'nouns'),
        zh('student-trad', '學生', 'pupil', pos: 'nouns'),
        zh('walk', '行', 'to walk', reading: 'xíng'),
        zh('row', '行', 'a row', reading: 'háng'),
      ];
      final expected = {
        key('eat', 'ate'),
        key('eat', 'ate-kana'),
        key('see', 'saw'),
        key('sushi', 'sushi-kanji'),
        key('look', 'look-twice'),
        key('look', 'look-once'),
        key('happy', 'happily'),
        key('student', 'student-trad'),
      };
      Set<String> pairIds(List<DuplicatePair> pairs) => {
        for (final p in pairs)
          if (p.matches.contains(PickerMatch.sameWord) ||
              p.matches.contains(PickerMatch.similarWord))
            key(p.a.id, p.b.id),
      };

      test('finds forms of one word, not words alike only in sound', () {
        final pairs = pairIds(VocabPickerSearch.likelyDuplicates(words));
        expect(pairs, containsAll(expected));
        expect(pairs, isNot(contains(key('walk', 'row'))));
        expect(pairs, isNot(contains(key('bridge', 'chopsticks'))));
        expect(pairs, isNot(contains(key('bridge-kana', 'chopsticks'))));
        expect(pairs, isNot(contains(key('bridge-kana', 'bridge'))));
      });

      test('off the UI thread too', () async {
        final background = await VocabPickerSearch.likelyDuplicatesInBackground(
          words,
        );
        String describe(DuplicatePair p) =>
            '${p.a.id} ${p.b.id} ${p.score} '
            '${[for (final m in p.matches) m.name]..sort()}';
        expect(
          background.map(describe),
          VocabPickerSearch.likelyDuplicates(words).map(describe),
        );
        expect(pairIds(background), containsAll(expected));
      });

      test('stays quick for many Japanese and Chinese words', () {
        final many = [
          for (var i = 0; i < 3000; i++) ...[
            ja(
              'j$i',
              '${String.fromCharCodes([0x4E00 + i])}べる',
              'j$i',
              reading: 'たべる',
            ),
            zh(
              'z$i',
              String.fromCharCodes([0x4E00 + i, 0x4E00 + i * 7 % 20000]),
              'z$i',
              reading: 'kàn',
            ),
          ],
        ];
        final watch = Stopwatch()..start();
        VocabPickerSearch.likelyDuplicates(many);
        expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
      });
    });
  });
}

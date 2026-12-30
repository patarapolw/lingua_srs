import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_data.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_lessons.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_store.dart';
import 'package:lingua_srs/languages/korean/krdict/krdict_data.dart';
import 'package:lingua_srs/languages/korean/krdict/krdict_lessons.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/languages/mandarin/wiktionary/mandarin_wiktionary_lessons.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_data.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_language.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_lessons.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_store.dart';
import 'package:lingua_srs/services/dictionary/word_fill.dart';

import '../../support/jmdict_sample.dart';
import '../../support/wiktionary_sample.dart';
import '../../support/wiktionary_words_sample.dart';

/// Looking words up in each dictionary, to fill in a lesson's.
void main() {
  List<String> meanings(List<WordFill> fills) => [
    for (final fill in fills) fill.meaning,
  ];

  test('each language names its dictionary, and others have none', () {
    String? nameOf(String language) =>
        LanguageSupport.of(language).wordDictionary(language)?.name;
    expect(nameOf('ja'), 'JMdict');
    expect(nameOf('ko'), 'Korean Basic Dictionary');
    expect(nameOf('zh-TW'), 'Wiktionary');
    expect(nameOf('zh-HK'), 'Wiktionary');
    expect(nameOf('es-MX'), 'Wiktionary');
    expect(nameOf('nl'), isNull);
    expect(nameOf('en'), isNull);
  });

  group('JMdict', () {
    late JmdictStore before;
    setUp(() => before = JmdictStore.instance);
    tearDown(() => JmdictStore.instance = before);

    final dictionary = LanguageSupport.of('ja').wordDictionary('ja')!;

    test('finds words in kanji and in kana, in the kept file', () async {
      JmdictStore.instance = MemoryJmdictStore(kept: jmdictSampleFile());
      const words = [WordToFill('食べる'), WordToFill('すし'), WordToFill('なし')];
      final found = (await dictionary.lookUp(words))!;
      final [eat, sushi, none] = [for (final word in words) found[word.key]!];
      expect(meanings(eat), ['to eat', 'to live on (e.g. a salary)']);
      expect(eat.first.id, 'jmdict-1001-1');
      expect(eat.first.section, 'verbs');
      expect(eat.first.entry['reading'], 'たべる');
      expect(eat.first.entry['examples'], isNotEmpty);
      expect(sushi.single.entry['kanji'], '寿司');
      expect(sushi.single.entry.containsKey('reading'), isFalse);
      expect(none, isEmpty);
    });

    test('says when it is not downloaded', () async {
      JmdictStore.instance = MemoryJmdictStore();
      expect(await dictionary.lookUp(const [WordToFill('食べる')]), isNull);
    });

    JmdictEntry entry(int id, String kanji, String kana, int rank) =>
        JmdictEntry(
          id: id,
          kanji: kanji,
          kana: kana,
          rank: rank,
          senses: [
            JmdictSense(tags: const ['n'], glosses: ['$kanji 1']),
            JmdictSense(tags: const ['n'], glosses: ['$kanji 2']),
          ],
        );

    test('the commonest first, then later meanings; a reading narrows', () {
      final entries = [
        entry(1, '梯', 'はし', 150),
        entry(2, '箸', 'はし', 19),
        entry(3, '橋', 'はし', 5),
        entry(4, '橋', 'きょう', 150),
      ];
      List<String> of(WordToFill word) =>
          meanings(JmdictLessons.fills(word, entries, const []));
      expect(of(const WordToFill('はし')).take(3), ['橋 1', '箸 1', '橋 2']);
      expect(of(const WordToFill('はし', forms: {'kanji': '箸'})), ['箸 1', '箸 2']);
      expect(of(const WordToFill('橋', reading: 'ハシ')), ['橋 1', '橋 2']);
      expect(of(const WordToFill('橋', reading: 'ばし')), isEmpty);
    });

    test('a する verb from its noun, only where JMdict says it takes する', () {
      const entries = [
        JmdictEntry(
          id: 1,
          kanji: '勉強',
          kana: 'べんきょう',
          rank: 1,
          senses: [
            JmdictSense(
              tags: ['n', 'vs'],
              glosses: ['study'],
              examples: [
                JmdictExample(
                  tatoeba: 1,
                  word: '勉強',
                  japanese: '勉強が好きだ。',
                  english: 'I like studying.',
                ),
                JmdictExample(
                  tatoeba: 2,
                  word: '勉強',
                  japanese: '日本語を勉強しました。',
                  english: 'I studied Japanese.',
                ),
              ],
            ),
            JmdictSense(tags: ['n'], glosses: ['discount']),
          ],
        ),
        JmdictEntry(
          id: 2,
          kanji: '学校',
          kana: 'がっこう',
          rank: 1,
          senses: [
            JmdictSense(tags: ['n'], glosses: ['school']),
          ],
        ),
      ];
      List<WordFill> of(WordToFill word) =>
          JmdictLessons.fills(word, entries, const []);
      final study = of(const WordToFill('勉強する')).single;
      expect(study.meaning, 'study');
      expect(study.section, 'verbs');
      expect(study.id, 'jmdict-1-1-suru');
      expect(study.entry['reading'], 'べんきょうする');
      expect(
        [
          for (final e in study.entry['examples']! as List)
            (e as Map)['target'],
        ],
        ['日本語を**勉強しました**。'],
      );
      // A verb's meaning, though the sense is the noun's.
      expect(
        [
          for (final e in study.entry['examples']! as List)
            (e as Map)['meaning'],
        ],
        ['I **studied** Japanese.'],
      );
      expect(of(const WordToFill('べんきょうする')).single.entry['kanji'], '勉強する');
      expect(of(const WordToFill('学校する')), isEmpty);
      expect(meanings(of(const WordToFill('勉強'))), ['study', 'discount']);
    });

    test('looks the noun of a する verb up too', () async {
      JmdictStore.instance = MemoryJmdictStore(kept: jmdictSampleFile());
      const word = WordToFill('注射する');
      final found = (await dictionary.lookUp(const [word]))![word.key]!;
      expect(meanings(found), ['injection']);
    });

    test('a word before an ending written the same', () {
      JmdictEntry person(int id, String kana, String tag, String gloss) =>
          JmdictEntry(
            id: id,
            kanji: '人',
            kana: kana,
            rank: id,
            senses: [
              JmdictSense(tags: [tag], glosses: [gloss]),
            ],
          );
      expect(
        meanings(
          JmdictLessons.fills(const WordToFill('人'), [
            person(1, 'じん', 'suf', '-ian'),
            person(2, 'ひと', 'n', 'person'),
          ], const []),
        ),
        ['person', '-ian'],
      );
    });
  });

  test('Korean: homographs by level, narrowed by Hanja', () {
    KrdictEntry entry(int id, String hanja, int rank, List<String> glosses) =>
        KrdictEntry(
          id: id,
          word: '배',
          hanja: hanja,
          rank: rank,
          senses: [
            for (final gloss in glosses)
              KrdictSense(korean: '', english: '', glosses: [gloss]),
          ],
        );
    final entries = [
      entry(1, '倍', 2, ['double']),
      entry(2, '', 0, ['belly', 'womb']),
      entry(3, '', 0, ['ship']),
    ];
    final fills = KrdictLessons.fills(const WordToFill('배'), entries, const []);
    expect(meanings(fills), ['belly', 'ship', 'womb', 'double']);
    // The first is the word the tag lessons make; a later one its own.
    expect(fills.first.id, 'krdict-2');
    expect(fills[2].id, 'krdict-2-2');
    expect(
      meanings(
        KrdictLessons.fills(
          const WordToFill('배', forms: {'hanja': '倍'}),
          entries,
          const [],
        ),
      ),
      ['double'],
    );
  });

  test('Mandarin: either script, by the reading with the most meanings', () {
    WiktionaryEntry entry(
      String traditional,
      String simplified,
      String pinyin,
      int rank,
      List<String> glosses, {
      int examples = 0,
    }) => WiktionaryEntry(
      word: traditional,
      simplified: simplified,
      reading: pinyin,
      otherReading: '',
      rank: rank,
      senses: [
        for (final gloss in glosses)
          WiktionarySense(
            tags: const [],
            gloss: gloss,
            examples: [
              for (var i = 0; i < examples; i++)
                const WiktionaryExample(
                  text: '好**東西**',
                  simplified: '好**东西**',
                  reading: '',
                  english: 'good things',
                ),
            ],
          ),
      ],
    );
    final entries = [
      entry('好', '', 'hào', 0, ['to be fond of']),
      entry('好', '', 'hǎo', 4, ['good', 'fine']),
      entry('學生', '学生', 'xuéshēng', 0, ['student']),
      // As Wiktionary has them: the level is on both.
      entry('東西', '东西', 'dōngxī', 0, ['east and west', 'vicinity']),
      entry('東西', '东西', 'dōngxi', 0, ['thing'], examples: 2),
    ];
    List<WordFill> of(WordToFill word) =>
        const MandarinWiktionaryLessons('zh-cn').fills(word, entries, const []);
    expect(meanings(of(const WordToFill('好'))), [
      'good',
      'to be fond of',
      'fine',
    ]);
    expect(meanings(of(const WordToFill('好', reading: 'hao4'))), [
      'to be fond of',
    ]);
    expect(meanings(of(const WordToFill('东西'))).first, 'thing');
    // A neutral tone where Wiktionary has the full one.
    final student = of(const WordToFill('学生', reading: 'xuésheng')).single;
    expect(student.entry['traditional'], '學生');
    expect(of(const WordToFill('學生')).single.entry['simplified'], '学生');
    expect(of(const WordToFill('学生', reading: 'háng')), isEmpty);
  });

  group('Wiktionary in other languages', () {
    final before = WiktionaryStore.of;
    tearDown(() => WiktionaryStore.of = before);

    test('looks a word up in the file of its own language', () async {
      WiktionaryStore.of = (source) => MemoryWiktionaryStore(
        source: source,
        kept: wiktionarySampleFile(wordsSample(source.code)),
      );
      final fill = (await LanguageSupport.of('es').wordDictionary('es')!.lookUp(
        const [WordToFill('xgo')],
      ))!.values.single.single;
      expect(fill.meaning, 'to go');
      expect(fill.section, 'verbs');
      expect(fill.entry.containsKey('reading'), isFalse);
      expect(fill.entry['examples'], isNotEmpty);
    });

    WiktionaryEntry entry(String word, String reading, String gloss) =>
        WiktionaryEntry(
          word: word,
          simplified: '',
          reading: reading,
          otherReading: '',
          rank: 4,
          senses: [WiktionarySense(tags: const [], gloss: gloss)],
        );

    test('Russian words apart by their stress', () {
      const lessons = WiktionaryLessons(
        WiktionaryLanguage('ru', 'Russian', fewest: 0),
        'ru',
      );
      final entries = [
        entry('замок', 'за́мок', 'castle'),
        entry('замок', 'замо́к', 'lock'),
      ];
      List<String> of(String reading) => meanings(
        lessons.fills(WordToFill('замок', reading: reading), entries, const []),
      );
      expect(of(''), ['castle', 'lock']);
      expect(of('замо́к'), ['lock']);
    });

    test('Cantonese by its Jyutping', () {
      const lessons = WiktionaryLessons(WiktionaryLanguage.cantonese, 'yue');
      final entries = [
        entry('行', 'haang4', 'to walk'),
        entry('行', 'hong4', 'row'),
      ];
      final fill = lessons
          .fills(const WordToFill('行', reading: 'hong4'), entries, const [])
          .single;
      expect(fill.meaning, 'row');
      expect(fill.entry['jyutping'], 'hong4');
    });
  });
}

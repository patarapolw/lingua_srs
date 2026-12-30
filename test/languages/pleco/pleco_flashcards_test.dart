import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/pleco/pleco_flashcards.dart';
import 'package:lingua_srs/languages/note_formats.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

/// A card as Pleco exports it.
String _card(
  String simplified,
  String pinyin,
  String definition, {
  String? traditional,
  List<String> categories = const [],
  String? dictionary = 'PACE',
  int entry = 1,
  String? scoreinfo,
}) =>
    '<card language="chinese"><entry>'
    '<headword charset="sc">$simplified</headword>'
    '<headword charset="tc">${traditional ?? simplified}</headword>'
    '<pron type="hypy" tones="numbers">$pinyin</pron>'
    '<defn>$definition</defn></entry>'
    '${dictionary == null ? '' : '<dictref dictid="$dictionary" entryid="$entry"/>'}'
    '${categories.map((c) => '<catassign category="$c"/>').join()}'
    '${scoreinfo ?? ''}</card>';

String _export(List<String> cards) =>
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<plecoflash formatversion="2" generator="Pleco 2.0 Flashcard Exporter">'
    '<cards>${cards.join()}</cards></plecoflash>';

/// The entries of [file]'s frontmatter, by section.
Map<String, dynamic> _vocabulary(PlecoLessonFile file) {
  final json = file.contents.split('\n---\n').first.substring(4);
  return (jsonDecode(json) as Map)['vocabulary'] as Map<String, dynamic>;
}

Map<String, dynamic> _only(PlecoLessonFile file) =>
    (_vocabulary(file).values.single as List).single as Map<String, dynamic>;

void main() {
  test('isExport tells a Pleco export from other XML', () {
    expect(PlecoFlashcards.isExport(_export([])), isTrue);
    expect(PlecoFlashcards.isExport('<rss></rss>'), isFalse);
  });

  test('for Taiwan, the word is the traditional headword, apart from the '
      'Mainland one', () {
    final export = _export([
      _card(
        '学生',
        'xue2sheng5',
        'noun student',
        traditional: '學生',
        scoreinfo:
            '<scoreinfo score="400" difficulty="100" history="5" reviewed="1" '
            'firstreviewedtime="1790000000" lastreviewedtime="1790000000"/>',
      ),
    ]);
    final taiwan = PlecoFlashcards.read(export, language: 'zh-TW').single;
    expect(taiwan.path, 'Pleco (Taiwan)/Uncategorized.md');
    expect(taiwan.folders, ['Pleco (Taiwan)']);
    final lesson = YamlParserService.parseLessonYaml(taiwan.contents).lesson;
    expect(lesson.languageKey, 'zh-tw');
    final word = lesson.vocabularies.single;
    expect(word.targetWord, '學生');
    expect(word.simplified, '学生');
    expect(word.reading, 'xuésheng');
    // Its progress is found by its own id.
    expect(taiwan.reviews.single.vocabId, word.id);

    // Any other language but Cantonese, and none, is Mainland Mandarin.
    for (final language in [null, 'zh-CN', 'zh-SG', 'ko']) {
      final mainland = PlecoFlashcards.read(export, language: language).single;
      expect(mainland.path, 'Pleco/Uncategorized.md', reason: '$language');
      final entry = _only(mainland);
      expect(entry['target'], '学生');
      expect(entry['traditional'], '學生');
      expect(entry['id'], isNot(word.id));
      expect(mainland.contents, contains('"zh-CN"'));
    }
  });

  group('lessons', () {
    test('one per category, in a Pleco folder', () {
      final files = PlecoFlashcards.read(
        _export([
          _card(
            '学生',
            'xue2sheng5',
            'noun student',
            categories: ['HSK/Level 1'],
          ),
          _card('老师', 'lao3shi1', 'noun teacher', categories: ['HSK/Level 2']),
          _card('猫', 'mao1', 'noun cat', categories: ['Animals']),
          _card('狗', 'gou3', 'noun dog'),
        ]),
      );

      expect(files.map((file) => file.path), [
        'Pleco/HSK/Level 1.md',
        'Pleco/HSK/Level 2.md',
        'Pleco/Animals.md',
        'Pleco/Uncategorized.md',
      ]);
      expect(files.first.folders, ['Pleco', 'HSK']);
      // A title and words, no text: the words are all a lesson brings.
      final parsed = YamlParserService.parseLessonYaml(
        files.first.contents,
        sourcePath: files.first.path,
      );
      expect(parsed.lesson.title, 'Level 1');
      expect(parsed.lesson.markdownContent, isEmpty);
    });

    test('a card in two categories is in both lessons, with one id', () {
      final files = PlecoFlashcards.read(
        _export([
          _card(
            '和',
            'he2',
            'conjunction and',
            categories: ['HSK/Level 1', 'HSK/Level 7-9'],
            entry: 42,
          ),
        ]),
      );

      expect(files, hasLength(2));
      expect(files.map((file) => _only(file)['id']), [
        'pleco-PACE-42',
        'pleco-PACE-42',
      ]);
    });

    test('a big category is split into parts, in Pleco\'s order where its '
        'examples tell nothing', () {
      final count = PlecoFlashcards.partSize * 2 + 5;
      final files = PlecoFlashcards.read(
        _export([
          for (var i = 0; i < count; i++)
            _card(
              '字$i',
              'zi4',
              'noun character $i',
              categories: ['HSK/Level 7-9'],
              entry: i,
            ),
        ]),
      );

      expect(files.map((file) => file.path), [
        'Pleco/HSK/Level 7-9/001-100.md',
        'Pleco/HSK/Level 7-9/101-200.md',
        'Pleco/HSK/Level 7-9/201-205.md',
      ]);
      expect(files.first.folders, ['Pleco', 'HSK', 'Level 7-9']);
      final parsed = YamlParserService.parseLessonYaml(
        files.last.contents,
        sourcePath: files.last.path,
      );
      // A part has no text either, as a lesson Regroup words makes.
      expect(parsed.lesson.title, 'Level 7-9 (201–205)');
      expect(parsed.lesson.markdownContent, isEmpty);
      // Read for its title alone, as an unchanged file is.
      expect(
        YamlParserService.lessonFileInfo(
          files.last.contents,
          sourcePath: files.last.path,
        )?.title,
        'Level 7-9 (201–205)',
      );
      // Pleco's definitions are in English (#352).
      expect(parsed.lesson.meaningLanguage, 'en');
      final last = _vocabulary(files.last)['nouns'] as List;
      expect(last.map((entry) => entry['target']), [
        for (var i = 200; i < count; i++) '字$i',
      ]);
    });

    test('import as Chinese lessons with pinyin and the other form', () {
      final file = PlecoFlashcards.read(
        _export([
          _card(
            '学生',
            'xue2sheng5',
            'noun student',
            traditional: '學生',
            categories: ['HSK/Level 1'],
          ),
        ]),
      ).single;
      final parsed = YamlParserService.parseLessonYaml(
        file.contents,
        sourcePath: file.path,
      );

      expect(parsed.lesson.targetLanguage, 'zh-CN');
      final word = parsed.lesson.vocabularies.single;
      expect(word.targetWord, '学生');
      expect(word.reading, 'xuésheng');
      expect(word.traditional, '學生');
      expect(word.translation, 'student');
      expect(word.pos, 'nouns');
    });
  });

  group('entries', () {
    PlecoLessonFile one(String simplified, String pinyin, String defn) =>
        PlecoFlashcards.read(_export([_card(simplified, pinyin, defn)])).single;

    test('the pinyin of a separable verb has no //', () {
      expect(
        _only(one('见面', 'jian4//mian4', 'verb meet'))['pinyin'],
        'jiànmiàn',
      );
    });

    test('the meaning is the senses of the first part of speech', () {
      final file = one(
        '和',
        'he2',
        'adjective 1 gentle; mild 温和 wēnhé mild 2 harmonious\n'
            'conjunction and 我和你 wǒ hé nǐ you and me',
      );
      final entry = _only(file);

      expect(_vocabulary(file).keys, ['adjectives']);
      expect(entry['meaning'], 'gentle; mild; harmonious');
    });

    test('the notes keep the definition in a block, laid out to read', () {
      const defn =
          'adjective 1 gentle; mild 温和 wēnhé mild 2 harmonious\n'
          'verb sports draw; tie 那盘棋和了。 Nà pán qí hé le. The game '
          'was a draw.';
      final entry = _only(
        PlecoFlashcards.read(
          _export([_card('学', 'xue2', defn, traditional: '學')]),
        ).single,
      );

      expect(
        entry['notes'],
        '```pleco 学 學\n'
        '\n'
        'adjective\n'
        '\n'
        '1 gentle; mild\n'
        '  温和 wēnhé mild\n'
        '\n'
        '2 harmonious\n'
        '\n'
        '\n'
        'verb sports\n'
        '\n'
        'draw; tie\n'
        '  那盘棋和了。 Nà pán qí hé le. The game was a draw.\n'
        '```',
      );
    });

    test('the layout shows as the definition as Pleco wrote it does', () {
      for (final defn in [
        'adjective 1 gentle; mild 温和 wēnhé mild 2 harmonious\n'
            'verb sports draw; tie 那盘棋和了。 Nà pán qí hé le. The game.',
        // A part without a part of speech, after one with.
        'verb help 搀着他。 Chān zhe tā. Help him.\nVARIANT OF 掺 verb mix',
        // A sense alone, numbered, starting with a label.
        'verb 1 literary contain 蕴含哲理 yùnhán zhélǐ contain philosophy',
        // CC-CEDICT: no parts of speech, a measure word.
        '1 a monument 2 a stone tablet M: 块kuài [块]',
      ]) {
        expect(
          NoteFormats.expand(PlecoDefinition.note(defn, {'和'})),
          PlecoDefinition.formatNote(defn, ['和']),
          reason: defn,
        );
      }
    });

    test('notes imported before, as Pleco wrote them, still show', () {
      expect(
        NoteFormats.expand('```pleco 和\nnoun 1 peace 2 a surname\n```'),
        '**noun**\n\n1. peace\n2. a surname',
      );
    });

    test(
      'the notes show the definition in Markdown, a part of speech each',
      () {
        final notes = _only(
          one(
            '和',
            'he2',
            'adjective 1 gentle; mild 温和 wēnhé mild 2 harmonious\n'
                'verb sports draw; tie 那盘棋和了。 Nà pán qí hé le. The game '
                'was a draw.',
          ),
        )['notes'];

        expect(
          NoteFormats.expand(notes as String),
          '**adjective**\n'
          '\n'
          '1. gentle; mild\n'
          '   - 温**和** *wēnhé* — mild\n'
          '2. harmonious\n'
          '\n'
          '**verb** *sports*\n'
          '\n'
          'draw; tie\n'
          '- 那盘棋**和**了。 *Nà pán qí hé le.* — The game was a draw.',
        );
      },
    );

    test('examples under sense 10 and on stay nested in it', () {
      final senses = [for (var i = 1; i <= 10; i++) '$i sense $i'].join(' ');
      final shown = PlecoDefinition.formatNote(
        'verb $senses 打球 dǎqiú play ball',
        ['打'],
      );

      expect(shown, contains('\n10. sense 10\n    - **打**球 *dǎqiú*'));
    });

    test('Markdown marks in the definition are escaped in the notes', () {
      expect(
        PlecoDefinition.formatNote('noun star (*) or_so', ['星']),
        endsWith(r'star (\*) or\_so'),
      );
    });

    test('a definition with a fence in it is written formatted', () {
      expect(
        PlecoDefinition.note('noun a ``` mark', {'号'}),
        '**noun**\n\na \\`\\`\\` mark',
      );
    });

    test('a label before the senses is put in brackets', () {
      expect(
        _only(one('诞辰', 'dan4chen2', 'noun literary birthday'))['meaning'],
        '(literary) birthday',
      );
    });

    test('a long meaning keeps the senses that fit', () {
      final entry = _only(
        one(
          '打',
          'da3',
          'verb 1 strike; hit 2 break; smash 3 fight; attack '
              '4 build; construct 5 mix; stir 6 knit; weave 7 send; dispatch '
              '8 buy; purchase',
        ),
      );
      final meaning = entry['meaning'] as String;

      expect(meaning, startsWith('strike; hit; break; smash'));
      expect(meaning.length, lessThanOrEqualTo(PlecoDefinition.meaningLength));
    });

    test('examples have the word in **, and its meaning in their English', () {
      final entry = _only(
        one(
          '和',
          'he2',
          'conjunction and 我和你 Wǒ hé nǐ you and me '
              '老师和学生 lǎoshī hé xuésheng teachers and students',
        ),
      );

      expect(entry['meaning'], 'and');
      expect(entry['examples'], [
        {'target': '我**和**你', 'meaning': 'you **and** me'},
        {'target': '老师**和**学生', 'meaning': 'teachers **and** students'},
      ]);
    });

    test('a verb\'s meaning is marked in other forms, a noun\'s is not', () {
      Object? marked(String definition) =>
          (_only(one('打破', 'da3po4', definition))['examples'] as List)
              .single['meaning'];
      const example = '他打破了记录 tā dǎpòle jìlù He broke the record.';

      expect(marked('verb break $example'), 'He **broke** the record.');
      expect(marked('noun break $example'), 'He broke the record.');
    });

    test('a sentence with punctuation in it and its pinyin', () {
      final entry = _only(
        one(
          '恰好',
          'qia4hao3',
          'adverb just right 我正要找你, 恰好你来了。 Wǒ zhèngyào zhǎo nǐ, '
              'qiàhǎo nǐ lái le. I was looking for you, and here you are.',
        ),
      );

      expect(entry['examples'], [
        {
          'target': '我正要找你, **恰好**你来了。',
          'meaning': 'I was looking for you, and here you are.',
        },
      ]);
    });

    test('an example without the word is left in the notes only', () {
      final entry = _only(one('满', 'man3', 'adjective full 爆满 bàomǎn packed'));

      // 爆满 has 满: an example.
      expect(entry['examples'], hasLength(1));
      final other = _only(
        one(
          '隆重',
          'long2zhong4',
          'adjective grand 盛大的典礼 shèngdà de diǎnlǐ a '
              'grand ceremony',
        ),
      );
      expect(other.containsKey('examples'), isFalse);
      expect(other['meaning'], 'grand');
    });

    test('a link to another entry is its headword, and not in the meaning', () {
      final entry = _only(
        one(
          '命',
          'ming4',
          'noun life See 26955520命名ming4ming2'
              '命名',
        ),
      );

      expect(entry['meaning'], 'life');
      expect(
        NoteFormats.expand(entry['notes'] as String),
        '**noun**\n\nlife See 命名',
      );
    });

    test('Chinese without pinyin ends the meaning, unless in brackets', () {
      expect(
        _only(
          one('斑点', 'ban1dian3', 'noun spot; stain 斑斑点点 full of spots'),
        )['meaning'],
        'spot; stain',
      );
      expect(
        _only(
          one('背面', 'bei4mian4', 'noun back; reverse side (opp. 正面)'),
        )['meaning'],
        'back; reverse side (opp. 正面)',
      );
    });

    test('a CC-CEDICT entry: numbered senses, its measure word left out', () {
      final file = PlecoFlashcards.read(
        _export([
          _card(
            '碑',
            'bei1',
            '1 a monument 2 a stone tablet M: 块kuài [块]',
            dictionary: 'PCED',
          ),
        ]),
      ).single;
      final entry = _only(file);

      expect(_vocabulary(file).keys, ['words']);
      expect(entry['meaning'], 'a monument; a stone tablet');
      expect(entry.containsKey('examples'), isFalse);
    });

    test('a card of the person\'s own is keyed by headword and pinyin', () {
      final file = PlecoFlashcards.read(
        _export([_card('畅谈', 'chang4tan2', '', dictionary: null)]),
      ).single;

      expect(_only(file)['id'], 'pleco-畅谈-chang4tan2');
      expect(_only(file)['meaning'], '');
    });
  });

  group('review history', () {
    PlecoLessonFile reviewed(String scoreinfo) => PlecoFlashcards.read(
      _export([
        _card('学生', 'xue2sheng5', 'noun student', scoreinfo: scoreinfo),
      ]),
    ).single;

    final last = DateTime.utc(2026, 11, 1);
    final lastSeconds = last.millisecondsSinceEpoch ~/ 1000;

    test('score is the interval in hundredths of a day', () {
      final file = reviewed(
        '<scoreinfo scorefile="Default" score="1650" difficulty="120" '
        'history="65554" correct="5" incorrect="0" reviewed="5" '
        'sincelast="0" firstreviewedtime="${lastSeconds - 86400 * 30}" '
        'lastreviewedtime="$lastSeconds"/>',
      );
      final review = file.reviews.single;

      expect(review.vocabId, 'pleco-PACE-1');
      expect(review.lastReviewed, last.toLocal());
      expect(
        review.firstReviewed,
        last.subtract(const Duration(days: 30)).toLocal(),
      );
      expect(review.interval, 17);
      expect(
        review.dueDate,
        last.add(const Duration(days: 16, hours: 12)).toLocal(),
      );
      expect(review.easeFactor, closeTo(3.0, 0.001));
      expect(review.repetitions, 5);
      expect(review.lastRating, SrsRating.easy);
      expect(review.lastMistake, isNull);
      // The grades, for the review log (#426).
      expect(review.source, 'pleco');
      expect(review.grades, [4, 5, 5, 5, 6]);
    });

    test('a wrong last answer is Again, with no correct answers in a row', () {
      final review = reviewed(
        '<scoreinfo score="100" difficulty="40" history="2555" '
        'correct="3" incorrect="1" reviewed="4" '
        'firstreviewedtime="$lastSeconds" lastreviewedtime="$lastSeconds"/>',
      ).reviews.single;

      expect(review.lastRating, SrsRating.again);
      expect(review.repetitions, 0);
      expect(review.lapses, 1);
      expect(review.easeFactor, 1.3);
      expect(review.lastMistake, review.lastReviewed);
    });

    test('the history is newest first, and the grades are kept oldest '
        'first (#426)', () {
      // Wrong once, long ago, then right three times: as Pleco writes it,
      // with the newest grade first.
      final review = reviewed(
        '<scoreinfo score="1200" difficulty="100" history="5552" '
        'correct="3" incorrect="1" reviewed="4" '
        'firstreviewedtime="${lastSeconds - 86400 * 40}" '
        'lastreviewedtime="$lastSeconds"/>',
      ).reviews.single;

      expect(review.grades, [2, 5, 5, 5]);
      expect(review.lastRating, SrsRating.good);
      expect(review.repetitions, 3);
      expect(review.lastMistake, isNull);
    });

    test('a card never reviewed has none', () {
      expect(
        reviewed(
          '<scoreinfo score="0" difficulty="100" history="" reviewed="0" '
          'firstreviewedtime="0" lastreviewedtime="0"/>',
        ).reviews,
        isEmpty,
      );
      expect(reviewed('').reviews, isEmpty);
    });

    test('the digest changes with the reviews', () {
      String digest(int at) => reviewed(
        '<scoreinfo score="400" difficulty="100" history="5" reviewed="1" '
        'firstreviewedtime="$at" lastreviewedtime="$at"/>',
      ).reviewsDigest;

      expect(digest(lastSeconds), digest(lastSeconds));
      expect(digest(lastSeconds), isNot(digest(lastSeconds + 60)));
    });
  });

  test('throws on XML that is not a Pleco export', () {
    expect(() => PlecoFlashcards.read('<rss></rss>'), throwsFormatException);
    expect(() => PlecoFlashcards.read('<plecoflash'), throwsFormatException);
  });
}

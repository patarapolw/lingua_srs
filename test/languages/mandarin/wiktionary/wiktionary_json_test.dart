import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/mandarin/wiktionary/wiktionary_json.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_data.dart';

import '../../../support/wiktionary_sample.dart';

void main() {
  final (header, entries) = wiktionarySample;
  WiktionaryEntry entry(String word, {int at = 0}) =>
      entries.where((entry) => entry.word == word).elementAt(at);

  test('keeps only Mandarin words in Han characters with a meaning', () {
    expect(
      [for (final entry in entries.take(8)) entry.word],
      ['蘋果', '垃圾', '打', '馬', '馬上', '行', '行', '一見鍾情'],
    );
    expect(entries, hasLength(28));
    expect(header.entries, 28);
  });

  test('a word has both scripts, also when Kaikki doesn\'t label them', () {
    expect(entry('蘋果').simplified, '苹果');
    expect(entry('一見鍾情').simplified, '一见钟情');
    // From 馬上, 马上.
    expect(entry('馬').simplified, '马');
    expect(entry('打').simplified, '');
  });

  test('the reading is the standard one, with Taiwan\'s beside it', () {
    expect(entry('蘋果').reading, 'píngguǒ');
    expect(entry('蘋果').otherReading, '');
    expect(entry('垃圾').reading, 'lājī');
    expect(entry('垃圾').otherReading, 'lèsè');
    expect(entry('馬').reading, 'mǎ');
    // One written word with two readings is two words.
    expect(entry('行').reading, 'xíng');
    expect(entry('行', at: 1).reading, 'háng');
  });

  test('leaves out other varieties\' meanings and pointers to a word', () {
    expect(entry('蘋果').senses, hasLength(1));
  });

  test('leaves out quotations and other varieties\' examples', () {
    final apple = entry('蘋果').senses.single.examples.single;
    expect(apple.text, '我吃**蘋果**。');
    expect(apple.simplified, '我吃**苹果**。');
    expect(apple.reading, 'Wǒ chī píngguǒ.');
    expect(apple.english, 'I eat apples.');
    final litter = entry('垃圾').senses.first.examples.single;
    expect(litter.text, '扔**垃圾**');
    expect(litter.simplified, '');
  });

  test('keeps only examples read in pinyin', () {
    for (final (text, reading) in const [
      ('我吃蘋果。', 'Wǒ chī píngguǒ.'),
      ('Chrome吃內存。', 'Chrome chī nèicún.'),
      ('去卡拉OK吧', 'Qù kǎlāOK ba'),
      ('欸，嗯。', 'Ế, ńg.'),
      ('地殼', 'dìqiào (Mainland), dìké (Taiwan)'),
      ('中舉', 'zhònɡjǔ'),
    ]) {
      expect(
        MandarinWiktionaryJson.isPinyin(reading, text),
        isTrue,
        reason: reading,
      );
    }
    // Hokkien, Hakka, Wu and Cantonese, none, or only what the text has.
    for (final (text, reading) in const [
      ('今仔日真熱。', 'Kim-á-li̍t chin loa̍h.'),
      ('聖誕節快樂！', 'Sèng-tàn-cheh khoài-lo̍k!'),
      ('好彩', 'hó-chhói'),
      ('客話', 'Hak-fa'),
      ('垃圾食品', '⁶la-shi'),
      ('車我去', 'ce1 ngo5 heoi3'),
      ('儂勿講道理', ''),
      ('OK', 'OK'),
    ]) {
      expect(
        MandarinWiktionaryJson.isPinyin(reading, text),
        isFalse,
        reason: reading,
      );
    }
  });

  test('a nested meaning keeps what it is under apart', () {
    final play = entry('打').senses.single;
    expect(play.gloss, 'to play (a drum; a gong)');
    expect(play.context, 'to hit; to strike');
  });

  test('tags say level, part of speech, subject and usage', () {
    expect(entry('蘋果').senses.single.tags, [
      'level:Beginning Mandarin',
      'example:any',
      'partOfSpeech:noun',
      'subject:Fruits',
    ]);
    expect(entry('一見鍾情').senses.single.tags, [
      'partOfSpeech:phrase',
      'usage:idiomatic',
      'usage:chengyu',
    ]);
    // Too few words for a lesson.
    expect([
      for (final tag in header.tags) tag.label,
    ], isNot(contains('Rare things')));
  });

  test('words with a level come first, the others alike', () {
    expect(entry('蘋果').rank, 0);
    expect(entry('馬').rank, 1);
    // With an example, and without: that only says where in the file it is.
    expect(entry('垃圾').rank, WiktionaryRank.others);
    expect(entry('打').rank, WiktionaryRank.others);
  });

  // Kaikki means to drop its file of one language for its raw data, which
  // has categories as names, and a word's on the entry.
  test('reads Kaikki\'s raw data too', () {
    final (header, entries) = readWiktionary([
      for (var number = 0; number < 20; number++)
        {
          'word': '魚${String.fromCharCode(0x4E00 + number)}',
          'lang_code': 'zh',
          'pos': 'noun',
          'sounds': [
            {
              'zh_pron': 'yú $number',
              'tags': ['Mandarin', 'Pinyin', 'Standard'],
            },
          ],
          'categories': ['Elementary Mandarin', 'zh:Fish'],
          'senses': [
            {
              'glosses': ['fish $number'],
              'categories': ['Chinese nouns'],
            },
          ],
        },
    ]);
    expect(entries, hasLength(20));
    expect(entries.first.rank, 1);
    expect(
      [for (final tag in header.tags) tag.code],
      [
        'example:any',
        'level:Elementary Mandarin',
        'partOfSpeech:noun',
        'subject:Fish',
      ],
    );
  });
}

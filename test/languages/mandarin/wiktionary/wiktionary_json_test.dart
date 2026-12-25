import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/mandarin/wiktionary/wiktionary_data.dart';

import '../../../support/wiktionary_sample.dart';

void main() {
  final (header, entries) = wiktionarySample;
  WiktionaryEntry entry(String word, {int at = 0}) =>
      entries.where((entry) => entry.traditional == word).elementAt(at);

  test('keeps only Mandarin words in Han characters with a meaning', () {
    expect(
      [for (final entry in entries.take(8)) entry.traditional],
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
    expect(entry('蘋果').pinyin, 'píngguǒ');
    expect(entry('蘋果').taiwanPinyin, '');
    expect(entry('垃圾').pinyin, 'lājī');
    expect(entry('垃圾').taiwanPinyin, 'lèsè');
    expect(entry('馬').pinyin, 'mǎ');
    // One written word with two readings is two words.
    expect(entry('行').pinyin, 'xíng');
    expect(entry('行', at: 1).pinyin, 'háng');
  });

  test('leaves out other varieties\' meanings and pointers to a word', () {
    expect(entry('蘋果').senses, hasLength(1));
  });

  test('leaves out quotations and other varieties\' examples', () {
    final apple = entry('蘋果').senses.single.examples.single;
    expect(apple.traditional, '我吃**蘋果**。');
    expect(apple.simplified, '我吃**苹果**。');
    expect(apple.pinyin, 'Wǒ chī píngguǒ.');
    expect(apple.english, 'I eat apples.');
    final litter = entry('垃圾').senses.first.examples.single;
    expect(litter.traditional, '扔**垃圾**');
    expect(litter.simplified, '');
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

  test('words with a level come first, then those with an example', () {
    expect(entry('蘋果').rank, 0);
    expect(entry('馬').rank, 1);
    expect(entry('垃圾').rank, WiktionaryRank.withExample);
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

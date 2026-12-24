import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_data.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_xml.dart';

import '../../../support/jmdict_sample.dart';

void main() {
  final (header, entries) = jmdictSample;
  JmdictEntry entry(int id) => entries.singleWhere((e) => e.id == id);

  test('reads the date, the tags and their descriptions', () {
    expect(header.date, '2026-12-24');
    expect(header.entries, 6);
    final food = header.tags.singleWhere((tag) => tag.code == 'food');
    expect(food.label, 'food, cooking');
    expect(food.kind, JmdictTagKind.subject);
    // A mark on a spelling is no tag of a sense.
    expect(header.tags.map((tag) => tag.code), isNot(contains('sK')));
  });

  test('a sense without a part of speech has the one before it', () {
    final eat = entry(1001);
    expect(eat.senses.last.tags, containsAll(['v1', 'any-verb', 'uk']));
    expect(eat.senses.first.tags, isNot(contains('uk')));
  });

  test('keeps a sense\'s example sentences that a lesson can use', () {
    final eat = entry(1001);
    // The one with no translation is left out.
    expect(eat.senses.first.examples, hasLength(1));
    final example = eat.senses.first.examples.single;
    expect(example.tatoeba, 101);
    // The word as the sentence has it, conjugated.
    expect(example.word, '食べた');
    expect(example.japanese, '昨日、寿司を食べた。');
    expect(example.english, 'I ate sushi yesterday.');
    expect(example.url, 'https://tatoeba.org/en/sentences/show/101');
    expect(eat.senses.last.examples, isEmpty);
  });

  test('takes the first usual spelling, and decodes XML text', () {
    expect(entry(1002).kanji, '寿司');
    expect(entry(1003).senses.single.glosses, [
      'rice porridge',
      'congee & gruel',
    ]);
    expect(entry(1006).kanji, isEmpty);
  });

  test('a reading or a sense for another spelling is left out', () {
    final (_, read) = JmdictXml.read(
      '''
<entry>
<ent_seq>1</ent_seq>
<k_ele>
<keb>甲</keb>
</k_ele>
<k_ele>
<keb>乙</keb>
</k_ele>
<r_ele>
<reb>おつ</reb>
<re_restr>乙</re_restr>
</r_ele>
<r_ele>
<reb>こう</reb>
</r_ele>
<sense>
<stagk>乙</stagk>
<pos>&n;</pos>
<gloss>second</gloss>
</sense>
<sense>
<pos>&n;</pos>
<gloss>first</gloss>
</sense>
</entry>
'''
          .split('\n'),
    );
    expect(read.single.kana, 'こう');
    expect(read.single.senses.single.glosses, ['first']);
  });

  test('common words rank first, by newspaper frequency', () {
    final byRank = [...entries]..sort((a, b) => a.rank.compareTo(b.rank));
    expect(byRank.take(3).map((e) => e.id), [1001, 1004, 1002]);
    expect(byRank.take(3).every((e) => e.isCommon), isTrue);
    expect(entry(1003).isCommon, isFalse);
    // A newspaper word after the vocabulary book's, however frequent.
    expect(
      JmdictRank.of(['news1', 'nf01']),
      greaterThan(JmdictRank.of(['ichi1', 'nf40'])),
    );
    // 爆弾 is common, but not as food: after 塩, before 粥.
    final bomb = JmdictRank.order(
      JmdictRank.of(['ichi1', 'nf01']),
      laterSense: true,
    );
    final salt = JmdictRank.of(['news1', 'nf40']);
    expect(bomb, greaterThan(JmdictRank.order(salt, laterSense: false)));
    expect(
      bomb,
      lessThan(JmdictRank.order(JmdictRank.unmarked, laterSense: false)),
    );
    expect(JmdictRank.of(['news2', 'nf30']), greaterThan(JmdictRank.uncommon));
  });

  test('a する noun is no verb, and a transitivity mark says nothing', () {
    expect(JmdictTag.isVerb('vs'), isFalse);
    expect(JmdictTag.isVerb('vt'), isFalse);
    for (final code in ['v1', 'v5k-s', 'vk', 'vs-i', 'vz']) {
      expect(JmdictTag.isVerb(code), isTrue, reason: code);
    }
  });

  test('refuses a file with no entries', () {
    expect(() => JmdictXml.read(['<html>']), throwsFormatException);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/pleco/pleco_flashcards.dart';
import 'package:lingua_srs/languages/pleco/pleco_variety.dart';
import 'package:lingua_srs/languages/pleco/pleco_word_use.dart';

PlecoCard _card(
  String word,
  String pinyin,
  String definition, {
  String? traditional,
}) => PlecoCard.read(
  simplified: word,
  traditional: traditional ?? word,
  pron: pinyin,
  rawDefinition: definition,
  id: '$word-$pinyin',
  categories: const [],
  variety: PlecoVariety.mainland,
);

/// The ids of [cards], the common words first.
List<String> _order(List<PlecoCard> cards) => [
  for (final card in PlecoWordUse(cards).commonFirst(cards)) card.id,
];

void main() {
  test('words that the examples of more words use come first', () {
    expect(
      _order([
        _card('哀求', 'ai1qiu2', 'verb implore'),
        _card(
          '精神',
          'jing1shen2',
          'noun spirit 哀求精神 āiqiú jīngshén implore the spirit',
        ),
        _card('振奋', 'zhen4fen4', 'verb inspire 振奋精神 zhènfèn jīngshén cheer'),
        _card(
          '抖擞',
          'dou3sou3',
          'verb rouse 精神抖擞 jīngshén dǒusǒu full of energy',
        ),
      ]),
      // 精神 is used by two, 哀求 by one; the others have an example each.
      ['精神-jing1shen2', '哀求-ai1qiu2', '振奋-zhen4fen4', '抖擞-dou3sou3'],
    );
  });

  test('a word\'s own examples count less than its use by other words', () {
    expect(
      _order([
        _card('癌', 'ai2', 'noun cancer'),
        _card(
          '安抚',
          'an1fu3',
          'verb placate 安抚人心 ānfǔ rénxīn calm people '
              '安抚伤员 ānfǔ shāngyuán comfort the wounded',
        ),
        _card('按理', 'an4li3', 'adverb normally'),
        _card('肝', 'gan1', 'noun liver 按理来说 ànlǐ láishuō in theory'),
      ]),
      ['按理-an4li3', '安抚-an1fu3', '肝-gan1', '癌-ai2'],
    );
  });

  test('a single character counts only where it is a word of its own, read '
      'as the card is', () {
    final order = _order([
      _card('经', 'jing1', 'preposition through'),
      _card('行', 'xing2', 'adjective all right'),
      _card('行', 'hang2', 'noun row'),
      // 经 is a part of 经济 here, and 行 is háng.
      _card('树', 'shu4', 'noun tree 经济树两行 jīngjì shù liǎng háng two rows'),
    ]);
    expect(order.first, '行-hang2');
    expect(order.sublist(1), ['树-shu4', '经-jing1', '行-xing2']);
  });

  test('the 儿 of an erhua has no syllable', () {
    expect(
      _order([
        _card('纸', 'zhi3', 'noun paper'),
        _card('画', 'hua4', 'verb draw'),
        _card('格', 'ge2', 'noun square 画方格儿 huà fānggér draw squares'),
      ]),
      ['画-hua4', '格-ge2', '纸-zhi3'],
    );
  });

  test('examples in traditional characters count too', () {
    expect(
      _order([
        _card('癌', 'ai2', 'noun cancer'),
        _card('战略', 'zhan4lüe4', 'noun strategy', traditional: '戰略'),
        _card('全球', 'quan2qiu2', 'noun globe 全球戰略 quánqiú zhànlüè global'),
      ]),
      ['战略-zhan4lüe4', '全球-quan2qiu2', '癌-ai2'],
    );
  });

  test('without examples, the order is the export\'s', () {
    expect(
      _order([
        _card('癌', 'ai2', 'noun cancer'),
        _card('案件', 'an4jian4', ''),
        _card('暗中', 'an4zhong1', 'adverb secretly'),
      ]),
      ['癌-ai2', '案件-an4jian4', '暗中-an4zhong1'],
    );
  });
}

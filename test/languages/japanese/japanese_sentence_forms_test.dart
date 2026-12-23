import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/services/study/word_readiness.dart';

bool _found(String word, String sentence) =>
    SentenceWords([sentence])
        .hasAny(LanguageSupport.of('ja').findInSentences(word));

/// Each word of [cases] is found, or not, in each of its sentences.
void _expectAll(Map<String, List<String>> cases, {required bool found}) {
  final wrong = [
    for (final MapEntry(key: word, value: sentences) in cases.entries)
      for (final sentence in sentences)
        if (_found(word, sentence) != found) '$word: $sentence',
  ];
  expect(wrong, isEmpty);
}

void main() {
  test('words in kanji, and long ones in kana, by their plain text', () {
    _expectAll(found: true, {
      '学校': ['明日は学校に行く。'],
      'お茶': ['冷たいお茶を飲む。'],
      'ありがとう': ['どうもありがとうございます。'],
      'チョコレート': ['チョコレートケーキ'],
    });
    _expectAll(found: false, {
      '学校': ['大学の校門', '学生'],
    });
  });

  test('a word of one character is not looked for', () {
    _expectAll(found: false, {
      '人': ['人気がある。', 'あの人は誰？'],
      'え': ['えんぴつ'],
      ' ': ['人 人'],
    });
  });

  test('verbs and adjectives are found conjugated', () {
    _expectAll(found: true, {
      '食べる': ['昨日すしを食べました。', 'まだ食べていない', '食べられる', 'よく食べる'],
      '飲む': ['お茶を飲んだ。', '飲みたい'],
      '行く': ['学校に行って', '行かない'],
      '来る': ['友達が来ました', '早く来い'],
      '高い': ['昨日は高かった', '高くない'],
      '着る': ['着物を着た人', 'もう着ている'],
      '見る': ['テレビを見ている', '映画を見た'],
      '帰る': ['家に帰った', '帰ります'],
      '勉強する': ['毎日勉強しています', '勉強が好き'],
      '気にする': ['気にしないで'],
      '愛する': ['彼は家族を愛している'],
      'おいしい': ['すしはおいしかった'],
      'はじめる': ['仕事をはじめました'],
    });
  });

  test('verbs are not found in other words with their kanji', () {
    _expectAll(found: false, {
      '飲む': ['飲食店'],
      '食べる': ['食事'],
      '着る': ['駅に着いた', '水着で泳ぐ', '上着だ'],
      '見る': ['見せてください', '意見がある'],
      '高い': ['高校'],
      '対する': ['反対する', '反対した', '絶対'],
      '愛する': ['可愛い'],
      '気にする': ['気に入る'],
    });
  });

  test('short words in hiragana are found as words of their own', () {
    _expectAll(found: true, {
      'いす': ['いすに座る。', '木のいすです。', 'このいすは高い。', '「いす」'],
      'すし': ['昨日、すしを食べた。', '私はすしが好き。'],
      'いま': ['いま、何時？'],
      'きれい': ['きれいな花', '海がきれいだ。'],
      'いく': ['学校にいく。', '学校にいった。', '海にいきたい'],
      'いる': ['家にいる。', '犬がいます', '誰もいなかった'],
      'する': ['宿題をしました', 'テニスをする。', '何をしていますか'],
      'くる': ['友達がくる。', 'またきてください', '誰もこない'],
      'なる': ['医者になった。', '春になると'],
      'みる': ['テレビをみた。'],
      'いい': ['天気がいい。', '天気がよかった'],
      'ない': ['お金がない。', '時間がなかった'],
      'わかる': ['よくわかりました。', '日本語がわかる人'],
      'のむ': ['水をのんだ。'],
      'はやい': ['電車ははやい。', 'もっとはやく！'],
    });
  });

  test('short words in hiragana are not found inside other text', () {
    _expectAll(found: false, {
      'いす': ['食べています。', '家にいます。'],
      'すし': ['少しずつ', '話すしかない'],
      'いま': ['本を読んでいます。', '家にいません。'],
      'はし': ['公園ではしる。', '私はしらない。'],
      'はな': ['友達とはなします。', '人はなぜ笑う'],
      'おと': ['おとこの人', 'おとなになる'],
      'ひと': ['ひとつください'],
      'きれい': ['着れいない'],
      'いく': ['続いた', '本をかいた', '少しずついくつか'],
      'いる': ['本を書いた。', '食べている', '学校にいった'],
      'する': ['友達と話した。', '荷物を落とした。', '魚を逃がした。', '雨かもしれない。', '本をさがして'],
      'くる': ['これは本です。', '海がきれいだ。', 'これから', '本を書きました'],
      'なる': ['なるほど', '学生なら安い'],
      'ある': ['あるいは', 'お茶はあったかい'],
      'いい': ['いいえ、違います。', 'そういいます'],
      'あり': ['ありがとう。'],
      'いつ': ['いつも元気'],
    });
  });

  test('short words in katakana are not found in longer ones', () {
    _expectAll(found: true, {
      'パン': ['パンを食べる', '朝はパンだ', '焼きたてパン'],
    });
    _expectAll(found: false, {
      'パン': ['フライパン', 'パンツ', 'ジャパン'],
      'ビル': ['ビール', 'モビル'],
    });
  });
}

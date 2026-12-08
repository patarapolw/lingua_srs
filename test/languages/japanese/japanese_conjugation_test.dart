import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/japanese/japanese_conjugation.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

/// The text [word]'s conjugation is found as in [sentence], or null.
String? _found(String word, String sentence) =>
    JapaneseConjugation.patternOf(word)?.firstMatch(sentence)?[0];

void main() {
  final ja = LanguageSupport.of('ja');

  group('verbs are found conjugated', () {
    test('ichidan', () {
      expect(_found('食べる', '昨日すしを食べました。'), '食べました');
      expect(_found('食べる', 'まだ食べていない'), '食べていない');
      expect(_found('食べる', '食べたいです'), '食べたい');
      expect(_found('食べる', '食べられるの？'), '食べられる');
      expect(_found('見る', 'テレビを見ている'), '見ている');
      expect(_found('たべる', 'もうたべたよ'), 'たべた');
    });

    test('godan, by the row of its last syllable', () {
      expect(_found('飲む', 'お茶を飲んだ'), '飲んだ');
      expect(_found('飲む', 'お茶を飲みません'), '飲みません');
      expect(_found('飲む', 'お茶を飲まなかった'), '飲まなかった');
      expect(_found('飲む', '一緒に飲もう'), '飲もう');
      expect(_found('書く', '手紙を書いて'), '書いて');
      expect(_found('泳ぐ', '海で泳いだ'), '泳いだ');
      expect(_found('話す', '日本語を話します'), '話します');
      expect(_found('待つ', 'ここで待って'), '待って');
      expect(_found('死ぬ', '死んだ'), '死んだ');
      expect(_found('遊ぶ', '公園で遊んでいる'), '遊んでいる');
      expect(_found('買う', '本を買った'), '買った');
      expect(_found('買う', '本を買わない'), '買わない');
      expect(_found('わかる', 'よくわかりました'), 'わかりました');
      expect(_found('行く', '学校に行って'), '行って');
      expect(_found('行く', '行きましょう'), '行きましょう');
    });

    test('a godan verb is not found with another row', () {
      expect(_found('飲む', '飲ら'), isNull);
      expect(_found('わかる', 'わかます'), isNull);
    });

    test('-る after kanji is looked for both as godan and ichidan', () {
      expect(_found('帰る', '家に帰ります'), '帰ります');
      expect(_found('帰る', '家に帰った'), '帰った');
      expect(_found('見る', '見ます'), '見ます');
    });

    test('する verbs, with their noun alone', () {
      expect(_found('勉強する', '毎日勉強しています'), '勉強しています');
      expect(_found('勉強する', '勉強させる'), '勉強させる');
      expect(_found('勉強する', '勉強が好き'), '勉強');
      expect(_found('する', '宿題をしました'), 'しました');
    });

    test('来る and くる', () {
      expect(_found('来る', '友達が来ました'), '来ました');
      expect(_found('来る', '誰も来なかった'), '来なかった');
      expect(_found('くる', 'またきてください'), 'きてください');
      expect(_found('くる', 'だれもこない'), 'こない');
    });

    test('the match ends before a particle', () {
      expect(_found('食べる', '食べるのが好き'), '食べる');
      expect(_found('飲む', '飲んでから寝る'), '飲んで');
    });
  });

  group('い-adjectives are found conjugated', () {
    test('in their forms', () {
      expect(_found('高い', '昨日は高かった'), '高かった');
      expect(_found('高い', '高くない'), '高くない');
      expect(_found('高い', '高くなかった'), '高くなかった');
      expect(_found('高い', '高ければ'), '高ければ');
      expect(_found('おいしい', 'おいしそう'), 'おいしそう');
    });

    test('いい is よかった', () {
      expect(_found('いい', '天気がよかった'), 'よかった');
    });
  });

  test('nouns and single characters have no conjugation', () {
    expect(JapaneseConjugation.patternOf('寿司'), isNull);
    expect(JapaneseConjugation.patternOf('る'), isNull);
    expect(JapaneseConjugation.patternOf(''), isNull);
  });

  test('suggested emphasis marks the conjugated word whole', () {
    expect(
      Sentence.suggestEmphasis('昨日すしを食べました。', '食べる', target: ja),
      '昨日すしを**食べました**。',
    );
  });

  test('a cloze blanks the conjugated word', () {
    expect(
      Sentence.clozeOf('お茶を飲んだ', targetWord: '飲む', target: ja),
      'お茶を(___)',
    );
  });

  test('a section example is marked by its word or its reading', () {
    expect(
      YamlParserService.emphasizeWord('食べました', '食べる', language: 'ja'),
      '**食べました**',
    );
    expect(
      YamlParserService.emphasizeWord(
        'もうたべた',
        '食べる',
        alternatives: ['たべる'],
        language: 'ja',
      ),
      'もう**たべた**',
    );
  });

  test('a word not found is left for the learner to mark', () {
    expect(Sentence.suggestEmphasis('お茶を飲んだ', '食べる', target: ja), 'お茶を飲んだ');
    expect(
      YamlParserService.emphasizeWord('お茶を飲んだ', '食べる', language: 'ja'),
      isNull,
    );
  });

  test('a lesson without ** marks each word conjugated, and its card '
      'blanks the whole form', () {
    final parsed = YamlParserService.parseLessonYaml('''
# Japanese conjugation

## Vocabulary

### Verbs

- 食べる (たべる) — to eat
  - Example: 昨日すしを食べました。 — I ate sushi yesterday.
- 飲む (のむ) — to drink
  - Example: お茶を飲んだ。 — I drank tea.
- 勉強する (べんきょうする) — to study
  - Example: 毎日勉強しています。 — I study every day.
- 行く (いく) — to go
  - Example: 学校に行って、友達に会った。 — I went to school and met a friend.

### Adjectives

- 高い (たかい) — expensive
  - Example: 昨日のすしは高かった。 — Yesterday's sushi was expensive.
''');
    expect(parsed.lesson.targetLanguage, 'ja');
    final sentences = {
      for (final sentence in parsed.sentences) sentence.id: sentence,
    };
    final cards = {
      for (final vocab in parsed.lesson.vocabularies)
        vocab.targetWord: vocab.clozeFor(
          sentences[vocab.sentenceIds.single]!,
          target: ja,
        ),
    };
    expect(cards, {
      '食べる': '昨日すしを(___)。',
      '飲む': 'お茶を(___)。',
      '勉強する': '毎日(___)。',
      '行く': '学校に(___)、友達に会った。',
      '高い': '昨日のすしは(___)。',
    });
  });
}

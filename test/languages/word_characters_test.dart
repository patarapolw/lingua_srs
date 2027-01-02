import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/models/vocab_item.dart';

/// The characters of a word that can be given cards, and what the word says
/// of each (`LanguageSupport.wordCharacters`).
void main() {
  List<String> of(
    String language,
    String word, {
    String reading = '',
    String simplified = '',
    String traditional = '',
    String hanja = '',
    String kanji = '',
  }) => [
    for (final c in LanguageSupport.of(language).wordCharacters(
      word: word,
      reading: reading,
      simplified: simplified,
      traditional: traditional,
      hanja: hanja,
      kanji: kanji,
    ))
      [
        c.character,
        c.reading,
        c.kunyomi,
        c.simplified,
        c.traditional,
      ].where((text) => text.isNotEmpty).join(' '),
  ];

  group('the section of characters (#211)', () {
    final japanese = LanguageSupport.of('ja');
    final mandarin = LanguageSupport.of('zh-CN');
    final korean = LanguageSupport.of('ko');
    final spanish = LanguageSupport.of('es');

    test('is `character` in Japanese, Chinese and Korean', () {
      for (final language in ['ja', 'zh-CN', 'zh-TW', 'yue', 'ko']) {
        final support = LanguageSupport.of(language);
        expect(support.hasCharacters, isTrue, reason: language);
        expect(support.isCharacterSection('character'), isTrue);
        expect(support.isCharacterSection(' Character '), isTrue);
      }
    });

    test('is an ordinary section in any other language', () {
      // People in a story, say.
      for (final name in ['character', 'kanji', 'hanzi', 'hanja', '漢字']) {
        expect(spanish.isCharacterSection(name), isFalse, reason: name);
      }
    });

    test('is still read by its old names, each in its own language', () {
      expect(japanese.isCharacterSection('kanji'), isTrue);
      expect(japanese.isCharacterSection('hanzi'), isFalse);
      expect(mandarin.isCharacterSection('hanzi'), isTrue);
      expect(mandarin.isCharacterSection('汉字'), isTrue);
      expect(mandarin.isCharacterSection('kanji'), isFalse);
      expect(korean.isCharacterSection('한자'), isTrue);
      expect(korean.isCharacterSection('kanji'), isFalse);
      // 漢字 is each language's own: kanji, Taiwan's Hanzi, Hanja.
      for (final support in [japanese, mandarin, korean]) {
        expect(support.isCharacterSection('漢字'), isTrue);
      }
    });

    test('is shown by the language\'s name for its characters', () {
      expect(japanese.sectionTitle('character'), 'Kanji');
      expect(mandarin.sectionTitle('character'), 'Hanzi');
      expect(korean.sectionTitle('character'), 'Hanja');
      expect(japanese.sectionTitle('verbs'), 'verbs');
      expect(spanish.sectionTitle('character'), 'character');
    });

    test('a character has on\'yomi and kun\'yomi only in Japanese', () {
      final entry = VocabItem(
        targetWord: '学',
        translation: 'study',
        pos: 'character',
        isCharacter: true,
      );
      expect(entry.isKanjiEntryIn(japanese), isTrue);
      expect(entry.isKanjiEntryIn(mandarin), isFalse);
      expect(entry.isKanjiEntryIn(korean), isFalse);
      expect(entry.charactersIn(korean), isEmpty);
      final word = VocabItem(
        targetWord: '学生',
        translation: 'student',
        pos: 'character',
      );
      expect(word.isKanjiEntryIn(japanese), isFalse);
      expect(word.charactersIn(japanese), isNotEmpty);
    });
  });

  test('are called by the language\'s own name for them', () {
    String nameOf(String language) =>
        LanguageSupport.of(language).characterName;
    expect(nameOf('ja'), 'kanji');
    expect(nameOf('ko'), 'Hanja');
    expect(nameOf('zh-CN'), 'Hanzi');
    expect(nameOf('zh-TW'), 'Hanzi');
    // Hanzi is Mandarin.
    expect(nameOf('yue'), 'character');
    expect(nameOf('zh-HK'), 'character');
  });

  group('Japanese', () {
    test('has the kanji of the word and of its kanji forms, each once', () {
      expect(of('ja', '食堂', reading: 'しょくどう'), ['食', '堂']);
      expect(of('ja', 'すし', kanji: '寿司 / 鮨'), ['寿', '司', '鮨']);
      expect(of('ja', '人々', reading: 'ひとびと'), ['人']);
      expect(of('ja', '水', reading: 'みず'), ['水']);
      expect(of('ja', 'ありがとう'), isEmpty);
    });

    test('has the kun\'yomi of a verb or adjective of one kanji', () {
      expect(of('ja', '食べる', reading: 'たべる'), ['食 た.べる']);
      expect(of('ja', '高い', reading: 'たかい'), ['高 たか.い']);
      expect(of('ja', 'たべる', kanji: '食べる'), ['食 た.べる']);
      expect(of('ja', '書く', reading: 'かく'), ['書 か.く']);
      expect(of('ja', '話す', reading: 'はなす'), ['話 はな.す']);
      expect(of('ja', '出す', reading: 'だす'), ['出 だ.す']);
      expect(of('ja', '新しい', reading: 'あたらしい'), ['新 あたら.しい']);
      expect(of('ja', '集まる', reading: 'あつまる'), ['集 あつ.まる']);
      expect(of('ja', '捕まえる', reading: 'つかまえる'), ['捕 つか.まえる']);
    });

    test('leaves out a reading the word doesn\'t say the kind of', () {
      for (final (word, reading) in [
        ('愛する', 'あいする'),
        ('感じる', 'かんじる'),
        ('訳す', 'やくす'),
        ('対す', 'たいす'),
        ('課す', 'かす'),
        ('お茶', 'おちゃ'),
        // A phrase, and words made of 丸い and 出る.
        ('皮をはぐ', 'かわをはぐ'),
        ('丸くなる', 'まるくなる'),
        ('出かける', 'でかける'),
        ('名をなす', 'なをなす'),
        ('様です', 'ようです'),
        ('一つ', 'ひとつ'),
        ('食べる', ''),
      ]) {
        expect(
          of('ja', word, reading: reading).where((c) => c.contains(' ')),
          isEmpty,
          reason: word,
        );
      }
      expect(of('ja', '落ち着く', reading: 'おちつく'), ['落', '着']);
    });
  });

  group('Chinese', () {
    test('has each character\'s pinyin and other form', () {
      expect(of('zh-CN', '学校', reading: 'xuéxiào', traditional: '學校'), [
        '学 xué 學',
        '校 xiào',
      ]);
      expect(of('zh-TW', '學校', reading: 'xue2xiao4', simplified: '学校'), [
        '學 xué 学',
        '校 xiào',
      ]);
      expect(of('zh', '西安', reading: "Xī'ān"), ['西 xī', '安 ān']);
    });

    test('leaves out a neutral tone, and a reading that doesn\'t fit', () {
      expect(of('zh', '学生', reading: 'xuésheng'), ['学 xué', '生']);
      expect(of('zh', '好玩儿', reading: 'hǎowánr'), ['好', '玩', '儿']);
      expect(of('zh', '谢谢', reading: 'xièxie'), ['谢 xiè']);
    });

    test('has none for a word of one character, which is its own card', () {
      expect(of('zh', '水', reading: 'shuǐ'), isEmpty);
    });

    test('has Jyutping in Cantonese', () {
      expect(of('yue', '學校', reading: 'hok6 haau6'), ['學 hok6', '校 haau6']);
      expect(of('zh-HK', '學校', reading: 'hok6haau6'), ['學 hok6', '校 haau6']);
    });
  });

  group('Korean', () {
    test('has the Hanja of a word, with their Hangul', () {
      expect(of('ko', '학생', hanja: '學生'), ['學 학', '生 생']);
      expect(of('ko', '공부하다', hanja: '工夫'), ['工 공', '夫 부']);
      expect(of('ko', '공부하다', hanja: '工夫하다'), ['工 공', '夫 부']);
      expect(of('ko', '산', hanja: '山'), ['山 산']);
      expect(of('ko', '學生', reading: '학생'), ['學 학', '生 생']);
    });

    test('has a Hanja\'s own reading, not one the word changes', () {
      // ㅅ joins 호수 and 가.
      expect(of('ko', '호숫가', hanja: '湖水가'), ['湖 호', '水 수']);
      expect(of('ko', '숫자', hanja: '數字'), ['數 수', '字 자']);
      // As the Korean Basic Dictionary marks an irregular reading.
      expect(of('ko', '허락하다', hanja: '許諾▽하다'), ['許 허', '諾']);
      expect(of('ko', '-권', hanja: '權'), ['權 권']);
      expect(of('ko', '회전시키다', hanja: '回轉/廻轉시키다'), ['回 회', '轉 전', '廻 회']);
    });

    test('leaves out a reading that doesn\'t line up', () {
      expect(of('ko', '포도주스', hanja: '葡萄'), ['葡', '萄']);
    });

    test('has none for a native word, nor for a Hanja by itself', () {
      expect(of('ko', '하늘'), isEmpty);
      expect(of('ko', '學', reading: '학'), isEmpty);
    });
  });

  test('has none in a language not written with them', () {
    expect(of('fr', 'maison'), isEmpty);
    expect(of('', '食堂'), isEmpty);
  });
}

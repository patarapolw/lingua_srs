import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/models/vocab_merge_record.dart';
import 'package:lingua_srs/services/lesson/import_duplicates.dart';

VocabItem word(
  String target,
  String meaning, {
  String reading = '',
  String kanji = '',
  String traditional = '',
  String pos = 'verbs',
  bool isCharacter = false,
}) => VocabItem(
  id: '$target|$reading|$meaning',
  targetWord: target,
  translation: meaning,
  reading: reading,
  kanji: kanji,
  traditional: traditional,
  pos: pos,
  isCharacter: isCharacter,
);

VocabGroup grouped(VocabItem entry) =>
    VocabGroup(id: entry.id, entry: entry, reviews: 0)..lessonTitles.add('L');

void main() {
  bool same(VocabItem a, VocabItem b, String language) =>
      ImportDuplicates.sameWord(
        a,
        b,
        language: language,
        meaningLanguage: 'en',
      );

  group('sameWord: word, reading and meaning (#501)', () {
    test('Japanese: written the same or as its kanji, read the same', () {
      final taberu = word('食べる', 'to eat', reading: 'たべる');
      expect(
        same(taberu, word('食べる', 'eat; consume', reading: 'たべる'), 'ja'),
        isTrue,
      );
      // No reading to tell them apart.
      expect(same(taberu, word('食べる', 'eat'), 'ja'), isTrue);
      // すし, written 寿司.
      expect(
        same(
          word('寿司', 'sushi', reading: 'すし'),
          word('すし', 'sushi', kanji: '寿司'),
          'ja',
        ),
        isTrue,
      );
    });

    test('Japanese: another reading, word or meaning is another word', () {
      final taberu = word('食べる', 'to eat', reading: 'たべる');
      expect(same(taberu, word('食う', 'to eat', reading: 'くう'), 'ja'), isFalse);
      expect(
        same(taberu, word('食べる', 'to eat', reading: 'くらべる'), 'ja'),
        isFalse,
      );
      expect(
        same(taberu, word('食べる', 'to live on', reading: 'たべる'), 'ja'),
        isFalse,
      );
      // A meaning missing is no meaning in common.
      expect(same(taberu, word('食べる', '', reading: 'たべる'), 'ja'), isFalse);
    });

    test('Japanese: a kanji entry is not the word written with it', () {
      final kanji = VocabItem(
        id: 'k',
        targetWord: '山',
        translation: 'mountain',
        pos: 'character',
        isCharacter: true,
      );
      expect(same(kanji, word('山', 'mountain', reading: 'やま'), 'ja'), isFalse);
    });

    test('Chinese and Korean: a character entry is not the word (#211)', () {
      // As a kanji entry isn't: a Hanzi has words as its context, and a
      // word of one character has sentences.
      VocabItem character(String word, String meaning, String reading) =>
          VocabItem(
            id: 'c-$word-$meaning',
            targetWord: word,
            translation: meaning,
            reading: reading,
            pos: 'character',
            isCharacter: true,
          );
      expect(
        same(
          character('学', 'study', 'xué'),
          word('学', 'study', reading: 'xué'),
          'zh-CN',
        ),
        isFalse,
      );
      expect(
        same(
          character('學', 'learn', '학'),
          word('學', 'learn', reading: '학', pos: 'nouns'),
          'ko',
        ),
        isFalse,
      );
      // Two entries of one character still are one.
      expect(
        same(
          character('学', 'study', 'xué'),
          character('学', 'study', 'xué'),
          'zh-CN',
        ),
        isTrue,
      );
    });

    test('Chinese: pinyin with tone numbers or marks, either form', () {
      final xuesheng = word(
        '学生',
        'student',
        reading: 'xuésheng',
        traditional: '學生',
      );
      expect(
        same(
          xuesheng,
          word('學生', 'student; pupil', reading: 'xue2sheng5'),
          'zh-CN',
        ),
        isTrue,
      );
      expect(
        same(
          word('西安', "Xi'an", reading: "Xī'ān"),
          word('西安', "Xi'an (city)", reading: 'xi1an1'),
          'zh-CN',
        ),
        isTrue,
      );
      // An alternative reading in common.
      expect(
        same(
          word('谁', 'who', reading: 'shéi / shuí'),
          word('谁', 'who', reading: 'shuí'),
          'zh-CN',
        ),
        isTrue,
      );
    });

    test('Chinese: 行 xíng and 行 háng are two words', () {
      expect(
        same(
          word('行', 'to walk; OK', reading: 'xíng'),
          word('行', 'row; OK', reading: 'háng'),
          'zh-CN',
        ),
        isFalse,
      );
    });
  });

  group('find (#501)', () {
    test('pairs words to import with saved words, then with each other', () {
      final saved = grouped(word('食べる', 'to eat', reading: 'たべる'));
      final first = grouped(word('食べる', 'eat', reading: 'たべる'));
      final second = grouped(word('食べる', 'eat; consume', reading: 'たべる'));
      final other = grouped(word('飲む', 'to drink', reading: 'のむ'));
      final pairs = ImportDuplicates.find(
        saved: [saved, other],
        incoming: [first, second],
        language: 'ja',
        meaningLanguage: {first.id: 'en', second.id: 'en'},
      );
      expect(
        [for (final p in pairs) (p.incoming.id, p.other.id)],
        [(first.id, saved.id), (second.id, saved.id), (second.id, first.id)],
      );
    });

    test('nothing when no word to import is a saved one', () {
      expect(
        ImportDuplicates.find(
          saved: [grouped(word('食べる', 'to eat', reading: 'たべる'))],
          incoming: [grouped(word('飲む', 'to drink', reading: 'のむ'))],
          language: 'ja',
        ),
        isEmpty,
      );
    });
  });
}

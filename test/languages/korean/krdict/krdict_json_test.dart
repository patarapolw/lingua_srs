import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/korean/krdict/krdict_data.dart';
import 'package:lingua_srs/languages/korean/krdict/krdict_json.dart';
import 'package:lingua_srs/services/dictionary/dictionary_file.dart';

import '../../../support/krdict_sample.dart';

void main() {
  final (header, entries) = krdictSample;
  KrdictEntry entry(String word, {int at = 0}) =>
      entries.where((entry) => entry.word == word).elementAt(at);
  String label(String code) =>
      header.tags.singleWhere((tag) => tag.code == code).label;

  test('reads every file of the export, with its date', () {
    expect(header.date, '2026-12-19');
    expect(entries, hasLength(11));
    expect(header.entries, 11);
    expect(entries.last.word, '갈비탕');
  });

  test('tags an entry with its level, part of speech, meaning, topic, '
      'origin and kind, named in English and Korean', () {
    expect(entry('음식').tags, [
      'level:초급',
      'partOfSpeech:명사',
      'meaning:식생활',
      'meaning:식생활 > 음식',
      'topic:음식 주문하기',
      KrdictTag.sinoKorean,
      'unit:단어',
    ]);
    expect(label('level:초급'), 'beginner (초급)');
    expect(label('partOfSpeech:명사'), 'noun (명사)');
    expect(label('meaning:식생활'), 'food and drink (식생활)');
    expect(label('meaning:식생활 > 음식'), 'dishes (식생활 > 음식)');
    expect(label('topic:음식 주문하기'), 'ordering food (음식 주문하기)');
    expect(label('unit:관용구'), 'idiom (관용구)');
    // A phrase has no part of speech: krdict's 품사 없음 is no tag.
    expect(header.tags.where((tag) => tag.code.contains('품사 없음')), isEmpty);
  });

  test('leaves out a form that only points to its word', () {
    expect(entries.where((entry) => entry.word == '쳐다보-'), isEmpty);
    // Nor are its tags offered.
    expect(header.tags.where((tag) => tag.code == 'partOfSpeech:감탄사'), isEmpty);
  });

  test('reads krdict\'s HTML entities as text', () {
    expect(
      entry('첫').senses.single.english,
      'The \'first\' one, before the others.',
    );
  });

  test('a name krdict adds later is shown in Korean', () {
    final (later, _) = KrdictJson.read([
      {
        'LexicalResource': {
          'GlobalInformation': {
            'feat': {'att': 'creationDate', 'val': '2027/01/02 08:00:00'},
          },
          'Lexicon': {
            'LexicalEntry': {
              'Lemma': {
                'feat': {'att': 'writtenForm', 'val': '새말'},
              },
              'Sense': {
                'Equivalent': {
                  'feat': [
                    {'att': 'language', 'val': '영어'},
                    {'att': 'lemma', 'val': 'new word'},
                  ],
                },
                'att': 'id',
                'val': '1',
              },
              'att': 'id',
              'feat': [
                {'att': 'subjectCategiory', 'val': '새 주제'},
              ],
              'val': '1',
            },
          },
        },
      },
    ]);
    expect(later.date, '2027-01-02');
    expect(
      later.tags.singleWhere((tag) => tag.code == 'topic:새 주제').label,
      '새 주제',
    );
  });

  test('keeps Hanja, with any Hangul in it, and not a loanword\'s origin', () {
    expect(entry('학생').hanja, '學生');
    expect(entry('첫인상').hanja, '첫印象');
    expect(entry('갈비탕').hanja, '갈비湯');
    expect(entry('컴퓨터').hanja, isEmpty);
    expect(entry('컴퓨터').tags, contains(KrdictTag.loanword));
    expect(entry('가다').hanja, isEmpty);
    expect(entry('가다').tags.where((tag) => tag.startsWith('origin')), isEmpty);
  });

  test('ranks by learner level, and marks an idiom listed under a word', () {
    expect(entry('학생').rank, 0);
    expect(entry('컴퓨터').rank, 1);
    expect(entry('첫인상').rank, 2);
    expect(entry('갈비탕').rank, 3);
    final idiom = entry('첫 단추를 끼우다');
    expect(idiom.id, entry('첫').id);
    expect(idiom.phrase, isTrue);
    expect(entry('첫').phrase, isFalse);
    expect(idiom.rank, KrdictRank.unranked);
    expect(idiom.tags, ['unit:관용구']);
  });

  test('puts senses in order, with English, and sentences first', () {
    final cold = entry('춥다');
    expect(
      [for (final sense in cold.senses) sense.english],
      ['For one\'s body to feel that the air is cold.', '(temperature) Low.'],
    );
    final first = cold.senses.first;
    expect(first.glosses, ['cold', 'chilly']);
    expect(first.korean, '몸으로 느끼기에 기온이 낮다.');
    // Sentences, then each line of dialogue, then phrases, three at most.
    expect(first.examples, [
      '아, 추워. 담요 좀 가져다줘.',
      '눈길을 걸어왔더니 너무 추워요.',
      '차라도 한잔 마시세요.',
    ]);
    expect(
      entry('학생').senses.single.examples,
      hasLength(KrdictJson.maxExamples),
    );
    expect(cold.forms, ['추운', '추워', '추우니', '춥습니다']);
  });

  test('the file keeps every field', () {
    final lines = KrdictFormat.encode(header, entries).toList();
    final read = KrdictFormat.header(lines.first);
    expect(read.date, header.date);
    expect(
      [for (final tag in read.tags) tag.label],
      [for (final tag in header.tags) tag.label],
    );
    final rows = lines.skip(1).expand(DictionaryFile.rows).toList();
    final again = [for (final row in rows) KrdictFormat.entry(row, read.tags)];
    for (final (index, entry) in entries.indexed) {
      final copy = again[index];
      expect(
        [
          copy.id,
          copy.phrase,
          copy.word,
          copy.hanja,
          copy.rank,
          copy.tags,
          copy.forms,
        ],
        [
          entry.id,
          entry.phrase,
          entry.word,
          entry.hanja,
          entry.rank,
          entry.tags,
          entry.forms,
        ],
      );
      expect(
        [
          for (final s in copy.senses)
            [s.korean, s.english, s.glosses, s.examples],
        ],
        [
          for (final s in entry.senses)
            [s.korean, s.english, s.glosses, s.examples],
        ],
      );
    }
    expect(() => KrdictFormat.header('{"format": 99}'), throwsFormatException);
  });
}

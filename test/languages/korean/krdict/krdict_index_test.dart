import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/korean/krdict/krdict_data.dart';
import 'package:lingua_srs/languages/korean/krdict/krdict_index.dart';
import 'package:lingua_srs/services/dictionary/dictionary_file.dart';

import '../../../support/krdict_sample.dart';

void main() {
  final (header, entries) = krdictSample;
  KrdictIndex index() {
    final builder = KrdictIndexBuilder();
    final file = krdictSampleFile();
    for (final line in DictionaryFile.lines(
      Uint8List.fromList(gzip.decode(file)),
    )) {
      builder.add(line);
    }
    return builder.build();
  }

  List<String> words(Set<String> codes) => [
    for (final place in index().matching(codes)) entries[place].word,
  ];

  int count(KrdictIndex index, List<int> counts, String code) =>
      counts[index.tags.indexWhere((tag) => tag.code == code)];

  test('finds the words with a tag of each kind picked', () {
    expect(words({KrdictTag.beginner, 'meaning:식생활'}), ['음식']);
    // Tags of one kind add words.
    expect(words({'meaning:식생활', 'meaning:자연'}), ['음식', '춥다', '눈', '갈비탕']);
    expect(words({}), isEmpty);
  });

  test('beginner words first, then by level, in the file\'s order', () {
    expect(words({'partOfSpeech:명사'}), [
      '학생',
      '음식',
      '눈',
      '눈',
      '컴퓨터',
      '첫인상',
      '갈비탕',
    ]);
  });

  test('counts each tag with the tags picked of other kinds', () {
    final kept = index();
    expect(kept.entries, entries.length);
    expect(kept.date, '2026-12-19');
    expect(count(kept, kept.counts, 'partOfSpeech:명사'), 7);
    final withBeginner = kept.countsWith({KrdictTag.beginner});
    expect(count(kept, withBeginner, 'partOfSpeech:명사'), 4);
    // Its own kind: what it finds with the other levels unticked.
    expect(count(kept, withBeginner, 'level:중급'), 1);
  });

  test('a file cut short can\'t be read', () {
    final builder = KrdictIndexBuilder()
      ..add(KrdictFormat.encode(header, entries).first);
    expect(builder.build, throwsFormatException);
  });
}

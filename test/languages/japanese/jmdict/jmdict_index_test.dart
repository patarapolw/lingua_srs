import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_data.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_index.dart';

import '../../../support/jmdict_sample.dart';

void main() {
  final (header, entries) = jmdictSample;
  final builder = JmdictIndexBuilder();
  JmdictFormat.encode(header, entries).forEach(builder.add);
  final index = builder.build();
  List<int> found(Set<String> codes) => [
    for (final place in index.matching(codes)) entries[place].id,
  ];

  test('tags of a kind widen, and of another kind narrow', () {
    expect(found({'food'}), [1002, 1003, 1005]);
    expect(found({'food', 'med'}), [1004, 1002, 1003, 1005]);
    expect(found({'food', 'med', 'common'}), [1004, 1002]);
    expect(found({'food', 'any-verb'}), isEmpty);
    expect(found({}), isEmpty);
  });

  test('nouns and する nouns are tags like any other', () {
    expect(found({'n'}), [1004, 1002, 1003, 1005]);
    expect(found({'vs'}), [1004]);
    expect(found({'vs', 'food'}), isEmpty);
  });

  test('all the tags are of one sense, whose meaning is taken', () {
    // 食べる is a verb in both senses, but only in one is it in kana.
    final eat = entries.first;
    JmdictSense? sense(Set<String> codes) =>
        JmdictIndex.senseOf(eat, codes, header.tags);
    expect(sense({'v1'})!.glosses, ['to eat']);
    expect(sense({'v1', 'uk'})!.glosses, ['to live on (e.g. a salary)']);
    expect(sense({'v1', 'food'}), isNull);
  });

  test('counts each tag as if ticked alone among its kind', () {
    for (final picked in [
      <String>{},
      {'food'},
      {'common'},
      {'food', 'med'},
      {'food', 'common'},
      {'food', 'med', 'common', 'n'},
      {'uk', 'v1'},
    ]) {
      final counts = index.countsWith(picked);
      for (final (place, tag) in header.tags.indexed) {
        final others = {
          for (final other in header.tags)
            if (other.kind != tag.kind && picked.contains(other.code))
              other.code,
        };
        expect(
          counts[place],
          picked.isEmpty
              ? index.counts[place]
              : index.matching({...others, tag.code}).length,
          reason: '${tag.code} with $picked',
        );
      }
    }
    // Food narrows nouns down, and unticking it widens them again.
    final noun = header.tags.indexWhere((tag) => tag.code == 'n');
    expect(index.countsWith({'food'})[noun], 3);
    expect(index.countsWith({})[noun], 4);
  });

  test('counts the words of each tag, not its senses', () {
    int count(String code) =>
        index.counts[header.tags.indexWhere((tag) => tag.code == code)];
    expect(count('n'), 4);
    // 食べる, a verb in both its senses, and しんどい's made-up archaic one.
    expect(count('any-verb'), 2);
    expect(count('v1'), 1);
    expect(count('common'), 3);
  });

  test('the file reads back as it was written', () {
    final lines = JmdictFormat.encode(header, entries).toList();
    final tags = JmdictFormat.header(lines.first).tags;
    final sushi = JmdictFormat.entry(JmdictFormat.rows(lines[1])[1], tags);
    expect(sushi.kanji, '寿司');
    expect(sushi.kana, 'すし');
    expect(sushi.senses.single.tags, entries[1].senses.single.tags);
  });

  test('refuses a file cut short, or of another format', () {
    final short = JmdictIndexBuilder()
      ..add(JmdictFormat.encode(header, entries).first);
    expect(short.build, throwsFormatException);
    expect(() => JmdictFormat.header('{"format":99}'), throwsFormatException);
  });
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/views/yaml_import_view.dart';

/// A Pleco export of [cards], each `(headword, pinyin, definition,
/// category, last reviewed in seconds or null)`.
PickedMarkdownSource _export(
  List<(String, String, String, String, int?)> cards, {
  String name = 'flash-2612031019.xml',
}) {
  final xml = StringBuffer(
    '<?xml version="1.0" encoding="UTF-8"?><plecoflash formatversion="2">'
    '<cards>',
  );
  for (final (index, (word, pinyin, defn, category, reviewed))
      in cards.indexed) {
    xml.write(
      '<card language="chinese"><entry>'
      '<headword charset="sc">$word</headword>'
      '<headword charset="tc">$word</headword>'
      '<pron type="hypy" tones="numbers">$pinyin</pron>'
      '<defn>$defn</defn></entry>'
      '<dictref dictid="PACE" entryid="$index"/>'
      '<catassign category="$category"/>',
    );
    if (reviewed != null) {
      xml.write(
        '<scoreinfo score="400" difficulty="100" history="5" reviewed="1" '
        'firstreviewedtime="$reviewed" lastreviewedtime="$reviewed"/>',
      );
    }
    xml.write('</card>');
  }
  xml.write('</cards></plecoflash>');
  return PickedMarkdownSource(
    name: name,
    sourceKey: 'file:///cache/$name',
    bytes: utf8.encode(xml.toString()),
  );
}

void main() {
  test('a Pleco export is read as a lesson per category', () {
    final result = parsePickedMarkdownSources([
      _export([
        ('学生', 'xue2sheng5', 'noun student', 'HSK 3.0 (2026)/Level 1', null),
        (
          '冷静',
          'leng3jing4',
          'adjective calm',
          'HSK 3.0 (2026)/Level 7-9',
          1790000000,
        ),
      ]),
    ], const {});

    expect(result.errors, isEmpty);
    expect(result.imports.map((file) => file.path), [
      'flash-2612031019.xml/Pleco/HSK 3.0 (2026)/Level 1.md',
      'flash-2612031019.xml/Pleco/HSK 3.0 (2026)/Level 7-9.md',
    ]);
    final lesson = result.imports.last.preview.lesson;
    // Folder names as Pleco has them, not made from the path (`Level 7 9`).
    expect(lesson.folderPath, ['Pleco', 'HSK 3.0 (2026)']);
    expect(lesson.title, 'Level 7-9');
    expect(lesson.vocabularies.single.reading, 'lěngjìng');
    expect(
      result.imports.last.sourceKey,
      plecoSourceKey('Pleco/HSK 3.0 (2026)/Level 7-9.md'),
    );
    expect(result.imports.first.reviews, isEmpty);
    expect(result.imports.last.reviews.single.vocabId, 'pleco-PACE-1');
  });

  test('a later export is skipped where neither words nor reviews changed', () {
    final first = parsePickedMarkdownSources([
      _export([
        ('学生', 'xue2sheng5', 'noun student', 'A', null),
        ('冷静', 'leng3jing4', 'adjective calm', 'B', 1790000000),
      ]),
    ], const {});
    final saved = {
      for (final file in first.imports) file.sourceKey: file.sourceHash,
    };

    // Picked from elsewhere, named otherwise, and B studied once more.
    final again = parsePickedMarkdownSources([
      _export([
        ('学生', 'xue2sheng5', 'noun student', 'A', null),
        ('冷静', 'leng3jing4', 'adjective calm', 'B', 1790086400),
      ], name: 'flash-2612101019.xml'),
    ], saved);

    expect(again.unchanged, 1);
    expect(again.imports.map((file) => file.preview.lesson.title), ['B']);
  });

  test('other XML is an error', () {
    final result = parsePickedMarkdownSources([
      PickedMarkdownSource(
        name: 'feed.xml',
        sourceKey: 'file:///feed.xml',
        bytes: utf8.encode('<rss></rss>'),
      ),
    ], const {});

    expect(result.imports, isEmpty);
    expect(result.errors.single, contains('Pleco'));
  });
}

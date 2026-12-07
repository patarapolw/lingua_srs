import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/chinese/pleco_flashcards.dart';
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
    // Their cards are set up for what the export gives them (#412).
    expect(exportedWordIds(result.imports), ['pleco-PACE-0', 'pleco-PACE-1']);
    final markdown = parsePickedMarkdownSources([
      PickedMarkdownSource(
        name: 'words.md',
        sourceKey: 'file:///words.md',
        bytes: utf8.encode(
          '---\ntarget: zh-CN\nvocabulary:\n  words:\n    - zh: 好\n'
          '      en: good\n---\n\n# Words\n',
        ),
      ),
    ], const {});
    expect(markdown.errors, isEmpty);
    expect(markdown.imports.single.fromExport, isFalse);
    expect(exportedWordIds(markdown.imports), isEmpty);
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

  test('an export imported before its cards were set up is offered again '
      '(#412)', () {
    final source = _export([
      ('学生', 'xue2sheng5', 'noun student', 'A', null),
      ('冷静', 'leng3jing4', 'adjective calm', 'B', 1790000000),
    ]);
    // What an import before #412 saved: the text and the reviews alone.
    final saved = {
      for (final file in PlecoFlashcards.read(utf8.decode(source.bytes)))
        plecoSourceKey(file.path): sha256
            .convert(utf8.encode('${file.contents}${file.reviewsDigest}'))
            .toString(),
    };

    final result = parsePickedMarkdownSources([source], saved);

    expect(result.unchanged, 0);
    expect(result.imports, hasLength(2));
    expect(result.imports.every((file) => file.fromExport), isTrue);
  });

  test('an export imported before its reviews went into the review log is '
      'offered again (#426)', () {
    final source = _export([
      ('学生', 'xue2sheng5', 'noun student', 'A', null),
      ('冷静', 'leng3jing4', 'adjective calm', 'B', 1790000000),
    ]);
    // What an import between #412 and #426 saved.
    final saved = {
      for (final file in PlecoFlashcards.read(utf8.decode(source.bytes)))
        plecoSourceKey(file.path): sha256
            .convert(
              utf8.encode('${file.contents}cards-412;${file.reviewsDigest}'),
            )
            .toString(),
    };

    final result = parsePickedMarkdownSources([source], saved);

    expect(result.unchanged, 0);
    expect(result.imports, hasLength(2));
  });

  test('words the export has no meaning for are kept, and named once', () {
    final result = parsePickedMarkdownSources([
      _export([
        ('学生', 'xue2sheng5', 'noun student', 'A', null),
        ('畅谈', 'chang4tan2', '', 'A', null),
        ('畅谈', 'chang4tan2', '', 'B', null),
      ]),
    ], const {});

    expect(result.errors, isEmpty);
    final words = result.imports.first.preview.lesson.vocabularies;
    expect(words.map((word) => word.targetWord), ['学生', '畅谈']);
    expect(words.last.translation, isEmpty);
    expect(words.last.reading, 'chàngtán');
    expect(
      result.imports.first.wordsWithoutMeaning.map((word) => word.targetWord),
      ['畅谈'],
    );
    // In both lessons, as the same Pleco entry would be; these are two.
    final note = wordsWithoutMeaningNote(result.imports)!;
    expect(note, startsWith('2 words have no meaning in the export: '));
    expect('畅谈 chàngtán'.allMatches(note), hasLength(2));

    // A card in two categories is the same word in both lessons.
    final first = result.imports.first;
    expect(
      wordsWithoutMeaningNote([first, first])!,
      startsWith('1 word has no meaning in the export: 畅谈 chàngtán.'),
    );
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

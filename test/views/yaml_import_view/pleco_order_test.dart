import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/pleco/pleco_places.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/lesson/lesson_regroup.dart';
import 'package:lingua_srs/views/yaml_import_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/unit_test_storage.dart';

const _folder = 'HSK/Level 7-9';

/// Card [index] of the tests: a word of two characters no other card has,
/// with the words of [uses] in its examples.
typedef _Card = ({int index, List<int> uses});

_Card _c(int index, [List<int> uses = const []]) => (index: index, uses: uses);

String _word(int index) =>
    String.fromCharCodes([0x4E00 + index * 2, 0x4E01 + index * 2]);

String _definition(_Card card) => [
  'noun thing ${String.fromCharCode(0x61 + card.index % 26)}${card.index}x',
  for (final used in card.uses) '${_word(used)} bāba example',
].join(' ');

PickedMarkdownSource _xml(List<_Card> cards, {String category = _folder}) =>
    PickedMarkdownSource(
      name: 'flash.xml',
      sourceKey: 'file:///flash.xml',
      bytes: utf8.encode(
        '<?xml version="1.0" encoding="UTF-8"?><plecoflash><cards>'
        '${[for (final card in cards) '<card><entry>'
              '<headword charset="sc">${_word(card.index)}</headword>'
              '<pron type="hypy" tones="numbers">ba4ba5</pron>'
              '<defn>${_definition(card)}</defn></entry>'
              '<dictref dictid="PACE" entryid="${card.index}"/>'
              '<catassign category="$category"/></card>'].join()}'
        '</cards></plecoflash>',
      ),
    );

PickedMarkdownSource _text(List<_Card> cards) => PickedMarkdownSource(
  name: 'flash.txt',
  sourceKey: 'file:///flash.txt',
  bytes: utf8.encode(
    [
      '// $_folder',
      for (final card in cards)
        '${_word(card.index)}\tba4ba5\t${_definition(card)}',
    ].join('\n'),
  ),
);

/// The cards [from] up to [to].
List<_Card> _cards(int from, int to) => [for (var i = from; i < to; i++) _c(i)];

void main() {
  late AppProvider provider;
  late Map<String, String> imported;

  setUpUnitTestStorage();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    provider = AppProvider();
    while (provider.isLoading) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    imported = {};
  });

  /// Imports [source] as Add Lessons does, and returns the lessons offered.
  Future<List<String>> import(PickedMarkdownSource source) async {
    final result = parsePickedMarkdownSources(
      [source],
      imported,
      plecoPlaces: PlecoPlaces.of(provider.lessons),
    );
    expect(result.errors, isEmpty);
    matchExportedWords(provider, result.imports);
    await provider.importLessonFiles([
      for (final file in result.imports) file.preview,
    ], exported: exportedWordIds(result.imports));
    for (final file in result.imports) {
      imported[file.sourceKey] = file.sourceHash;
    }
    return [for (final file in result.imports) file.preview.lesson.title];
  }

  List<String> words(Lesson lesson) => [
    for (final word in lesson.vocabularies) word.targetWord,
  ];
  Map<String, int> sizes() => {
    for (final lesson in provider.lessons)
      lesson.title: lesson.vocabularies.length,
  };
  void expectNoWordTwice() {
    final all = [for (final lesson in provider.lessons) ...words(lesson)];
    expect(all.toSet(), hasLength(all.length));
  }

  test('a category imported for the first time starts with the words its '
      'examples use', () async {
    await import(
      _xml([
        ..._cards(0, 148),
        _c(148, [147, 146]),
        _c(149, [147]),
      ]),
    );

    expect(sizes(), {'Level 7-9 (1–100)': 100, 'Level 7-9 (101–150)': 50});
    expect(words(provider.lessons.first).take(5), [
      _word(147),
      _word(146),
      // With examples of their own, the more the earlier.
      _word(148),
      _word(149),
      _word(0),
    ]);
  });

  test('a category of one lesson keeps Pleco\'s order', () async {
    await import(
      _xml([
        _c(0),
        _c(1),
        _c(2, [1]),
      ]),
    );
    expect(words(provider.lessons.single), [_word(0), _word(1), _word(2)]);
  });

  test('a later export leaves each word in its lesson, though the examples '
      'of a new card would move it', () async {
    final first = [
      ..._cards(0, 149),
      _c(149, [148]),
    ];
    await import(_xml(first));
    final before = [for (final lesson in provider.lessons) words(lesson)];

    expect(await import(_xml(first)), isEmpty, reason: 'nothing changed');

    final offered = await import(
      _xml([
        ...first,
        _c(150, [140, 141]),
      ]),
    );
    expect(offered, ['Level 7-9 (101–151)']);
    expect(sizes(), {'Level 7-9 (1–100)': 100, 'Level 7-9 (101–151)': 51});
    expect(words(provider.lessons.first), before.first);
    expect(words(provider.lessons.last), [...before.last, _word(150)]);
    expectNoWordTwice();
  });

  test('new cards fill the last lesson, then make new ones', () async {
    await import(_xml(_cards(0, 150)));
    await import(_xml(_cards(0, 320)));
    expect(sizes(), {
      'Level 7-9 (1–100)': 100,
      'Level 7-9 (101–200)': 100,
      'Level 7-9 (201–300)': 100,
      'Level 7-9 (301–320)': 20,
    });
    expectNoWordTwice();
    expect(await import(_xml(_cards(0, 320))), isEmpty);
  });

  test('a card deleted in Pleco moves no other word', () async {
    await import(_xml(_cards(0, 250)));
    await import(_xml([..._cards(0, 10), ..._cards(11, 250)]));
    expect(sizes().values, [100, 100, 50]);
    expectNoWordTwice();
  });

  test('lessons imported in Pleco\'s order before stay, and are not offered '
      'again', () async {
    // In Pleco's order, as without examples.
    await import(_xml(_cards(0, 150)));
    final before = [for (final lesson in provider.lessons) words(lesson)];
    final offered = await import(
      _xml([
        ..._cards(0, 149),
        _c(149, [148, 147]),
      ]),
    );
    expect(offered, ['Level 7-9 (101–150)'], reason: 'its card 149 changed');
    expect([for (final lesson in provider.lessons) words(lesson)], before);
  });

  test('the text of an export imported as XML finds its words, whose ids '
      'differ', () async {
    final cards = [
      ..._cards(0, 149),
      _c(149, [148]),
    ];
    await import(_xml(cards));
    await import(
      _text([
        ...cards,
        _c(150, [90, 91]),
      ]),
    );
    expect(sizes(), {'Level 7-9 (1–100)': 100, 'Level 7-9 (101–151)': 51});
    expectNoWordTwice();
  });

  test('a category that outgrew its one lesson keeps it', () async {
    await import(_xml(_cards(0, 90)));
    await import(_xml(_cards(0, 130)));
    expect(sizes(), {'Level 7-9': 100, 'Level 7-9 (101–130)': 30});
    expectNoWordTwice();
    expect(await import(_xml(_cards(0, 130))), isEmpty);
  });

  test('a deleted folder is imported in the new order', () async {
    await import(_xml(_cards(0, 150)));
    for (final lesson in [...provider.lessons]) {
      await provider.deleteLesson(lesson.id);
    }
    await import(
      _xml([
        ..._cards(0, 149),
        _c(149, [148]),
      ]),
    );
    expect(words(provider.lessons.first).first, _word(148));
  });

  test('a regrouped folder reads in Pleco\'s order, as before, and its words '
      'stay where they are', () async {
    await import(_xml(_cards(0, 150)));
    for (final lesson in provider.lessons) {
      lesson
        ..regroup = RegroupTier.newPieces.key
        ..fileName = null;
    }
    final result = parsePickedMarkdownSources(
      [
        _xml([
          ..._cards(0, 149),
          _c(149, [148]),
        ]),
      ],
      const {},
      plecoPlaces: PlecoPlaces.of(provider.lessons),
    );
    expect(words(result.imports.first.preview.lesson), [
      for (var i = 0; i < 100; i++) _word(i),
    ]);
    await provider.importLessonFiles([
      for (final file in result.imports) file.preview,
    ]);
    expect(sizes().values, [100, 50]);
    expectNoWordTwice();
  });
}

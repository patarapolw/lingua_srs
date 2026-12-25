import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/mandarin/pleco_flashcards.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/lesson/import_duplicates.dart';
import 'package:lingua_srs/views/yaml_import_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/unit_test_storage.dart';

/// A Pleco export of [cards], each `(headword, pinyin, definition,
/// category, last reviewed in seconds or null)`, from the Pleco dictionary
/// [dictionaries] gives at the card's index (PACE where it gives none), as
/// the entry [entryIds] gives there (the index where it gives none).
PickedMarkdownSource _export(
  List<(String, String, String, String, int?)> cards, {
  String name = 'flash-2612031019.xml',
  List<String> dictionaries = const [],
  List<int> entryIds = const [],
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
      '<dictref dictid="${index < dictionaries.length ? dictionaries[index] : 'PACE'}" '
      'entryid="${index < entryIds.length ? entryIds[index] : index}"/>'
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

  test('a text export that is not UTF-8 says how to export it', () {
    final result = parsePickedMarkdownSources([
      const PickedMarkdownSource(
        name: 'flash.txt',
        sourceKey: 'file:///flash.txt',
        bytes: [0xFF, 0xFE, 0x66, 0x5B], // UTF-16
      ),
    ], const {});
    expect(result.imports, isEmpty);
    expect(result.errors.single, contains('again as UTF-8'));
  });

  group('imported as Cantonese (#12)', () {
    PickedMarkdownSource text(String cards) => PickedMarkdownSource(
      name: 'flash.txt',
      sourceKey: 'file:///flash.txt',
      bytes: utf8.encode(cards),
    );

    test('counts the cards left out for having no Cantonese reading', () {
      MarkdownDirectoryResult read(String? language) =>
          parsePickedMarkdownSources(
            [
              text(
                '学校[學校]\txue2xiao4{hok6 haau6}\tnoun made-up\n'
                '老师[老師]\tlao3shi1\tnoun made-up\n',
              ),
              _export([('学生', 'xue2sheng5', 'noun made-up', 'A', null)]),
            ],
            const {},
            exportLanguage: language,
          );

      final cantonese = read('yue');
      expect(cantonese.errors, isEmpty);
      expect(cantonese.withoutCantonese, 2);
      expect(
        cantonese.imports.single.sourceKey,
        plecoTextSourceKey('Pleco (Cantonese)/Uncategorized.md'),
      );
      expect(read('zh-CN').withoutCantonese, 0);
      expect(read('zh-CN').imports, hasLength(2));
    });

    test('says how many were left out', () {
      expect(withoutCantoneseNote(1), startsWith('1 card has no'));
      expect(withoutCantoneseNote(110), startsWith('110 cards have no'));
    });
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
    expect(note, startsWith('2 words have no meaning in the dictionary: '));
    expect('畅谈 chàngtán'.allMatches(note), hasLength(2));

    // A card in two categories is the same word in both lessons.
    final first = result.imports.first;
    expect(
      wordsWithoutMeaningNote([first, first])!,
      startsWith('1 word has no meaning in the dictionary: 畅谈 chàngtán.'),
    );
  });

  group('cards', () {
    setUpUnitTestStorage();

    Future<AppProvider> loaded() async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_lessons': '[]',
        'lingua_srs_sentences': '[]',
      });
      final provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
      return provider;
    }

    // `(word, Chinese → English on, English → Chinese on)` for each word.
    List<(String, bool, bool)> directions(AppProvider provider) => [
      for (final lesson in provider.lessons)
        for (final word in lesson.vocabularies)
          (
            word.targetWord,
            word.cardTargetToNative.isEnabled,
            word.cardNativeToTarget.isEnabled,
          ),
    ];

    const reviewed = 1790000000;
    PickedMarkdownSource export() => _export([
      ('学生', 'xue2sheng5', 'noun student', 'A', null),
      ('老师', 'lao3shi1', 'noun teacher', 'A', reviewed),
      (
        '采取',
        'cai3qu3',
        'verb adopt 采取措施 cǎiqǔ cuòshī take measures',
        'A',
        null,
      ),
      (
        '冷静',
        'leng3jing4',
        'adjective calm 你要冷静 nǐ yào lěngjìng you must stay calm',
        'A',
        reviewed,
      ),
      ('灵活', 'ling2huo2', 'adjective flexible', 'A', null),
      ('认真', 'ren4zhen1', 'adjective conscientious', 'A', reviewed),
    ]);

    Future<void> import(AppProvider provider) {
      final files = parsePickedMarkdownSources([export()], const {}).imports;
      return provider.importLessonFiles(
        [for (final file in files) file.preview],
        reviews: [for (final file in files) ...file.reviews],
        exported: exportedWordIds(files),
      );
    }

    test(
      'a fresh import studies every word in exactly one direction',
      () async {
        final provider = await loaded();

        await import(provider);

        expect(directions(provider), [
          ('学生', true, false), // a noun's
          ('老师', true, false), // reviewed in Pleco
          ('采取', false, true), // a verb's, with a sentence to show
          ('冷静', true, false), // reviewed in Pleco, though it has a sentence
          ('灵活', true, false), // no sentence for its cloze card
          ('认真', true, false), // reviewed in Pleco
        ]);
      },
    );

    group('the text export and the XML of the same cards', () {
      PickedMarkdownSource text([String more = '']) => PickedMarkdownSource(
        name: 'flash.txt',
        sourceKey: 'file:///flash.txt',
        bytes: utf8.encode(
          '\uFEFF// A\r\n'
          '学生[学生]\txue2sheng5\tnoun student\r\n'
          '老师[老师]\tlao3shi1\tnoun teacher\r\n$more',
        ),
      );
      PickedMarkdownSource xml({String student = 'noun student'}) => _export([
        ('学生', 'xue2sheng5', student, 'A', null),
        ('老师', 'lao3shi1', 'noun teacher', 'A', reviewed),
      ]);

      Future<void> importFrom(
        AppProvider provider,
        PickedMarkdownSource source, {
        String? language,
      }) async {
        final result = parsePickedMarkdownSources(
          [source],
          const {},
          exportLanguage: language,
        );
        expect(result.errors, isEmpty);
        final files = result.imports;
        matchExportedWords(provider, files);
        // Nothing to ask about: they are the words saved before.
        expect(
          await provider.duplicatesBeforeImport([
            for (final file in files) file.preview,
          ]),
          isEmpty,
        );
        await provider.importLessonFiles(
          [for (final file in files) file.preview],
          reviews: [for (final file in files) ...file.reviews],
          exported: exportedWordIds(files),
        );
      }

      List<(String, int)> words(AppProvider provider) => [
        for (final lesson in provider.lessons)
          for (final word in lesson.vocabularies)
            (word.targetWord, word.cardTargetToNative.repetitions),
      ];

      test('are the same words: the text after the XML keeps the progress and '
          'adds the new ones', () async {
        final provider = await loaded();
        // Pleco's dictionary has changed the definition since.
        await importFrom(provider, xml(student: 'noun pupil'));
        expect(words(provider), [('学生', 0), ('老师', 1)]);

        await importFrom(
          provider,
          text('冷静[冷静]\tleng3jing4\tadjective calm\r\n'),
        );

        expect(provider.lessons, hasLength(1));
        expect(words(provider), [('学生', 0), ('老师', 1), ('冷静', 0)]);
        expect(
          provider.lessons.single.vocabularies.first.translation,
          'student',
        );
      });

      test('as Cantonese, are one word too, apart from the Mandarin one and '
          'its progress (#12)', () async {
        PickedMarkdownSource cantonese(int? reviewed) {
          final source = _export([
            ('老师', 'lao3shi1', 'noun teacher', 'A', reviewed),
          ]);
          return PickedMarkdownSource(
            name: source.name,
            sourceKey: source.sourceKey,
            bytes: utf8.encode(
              utf8
                  .decode(source.bytes)
                  .replaceFirst(
                    '</pron>',
                    '</pron><cantopron type="yyjp" tones="numbers">'
                        'lou5 si1</cantopron>',
                  ),
            ),
          );
        }

        final provider = await loaded();
        await importFrom(provider, cantonese(null), language: 'zh-CN');
        final asText = PickedMarkdownSource(
          name: 'flash.txt',
          sourceKey: 'file:///flash.txt',
          bytes: utf8.encode(
            '// A\n老师[老师]\tlao3shi1{lou5 si1}\tnoun teacher\n',
          ),
        );
        await importFrom(provider, asText, language: 'yue');
        await importFrom(provider, cantonese(reviewed), language: 'yue');

        expect([
          for (final lesson in provider.lessons)
            for (final word in lesson.vocabularies)
              (
                lesson.languageKey,
                word.reading,
                word.cardTargetToNative.repetitions,
              ),
        ], unorderedEquals([('zh-cn', 'lǎoshī', 0), ('yue', 'lou5 si1', 1)]));
      });

      test('the XML after the text brings the progress to its words', () async {
        final provider = await loaded();
        await importFrom(provider, text());
        expect(words(provider), [('学生', 0), ('老师', 0)]);

        await importFrom(provider, xml());

        expect(words(provider), [('学生', 0), ('老师', 1)]);
      });

      test('a word read another way, or of the other region, is another '
          'word', () async {
        final provider = await loaded();
        await importFrom(
          provider,
          _export([
            ('行', 'hang2', 'noun row', 'A', reviewed),
            ('有趣', 'you3qu4', 'adjective interesting', 'A', reviewed),
          ]),
        );
        PickedMarkdownSource other(String line) => PickedMarkdownSource(
          name: 'flash.txt',
          sourceKey: 'file:///flash.txt',
          bytes: utf8.encode('// A\n$line\n'),
        );

        await importFrom(provider, other('行[行]\txing2\tverb go'));
        expect(words(provider), [('行', 1), ('有趣', 1), ('行', 0)]);

        await importFrom(
          provider,
          other('有趣[有趣]\tyou3qu4\tadjective interesting'),
          language: 'zh-TW',
        );
        expect(provider.lessons.map((lesson) => lesson.languageKey), [
          'zh-cn',
          'zh-tw',
        ]);
        expect(words(provider).last, ('有趣', 0));
      });

      test('are remembered apart, so neither offers the other again', () {
        final saved = {
          for (final source in [text(), xml()])
            for (final file in parsePickedMarkdownSources([
              source,
            ], const {}).imports)
              file.sourceKey: file.sourceHash,
        };
        expect(saved, hasLength(2));
        for (final source in [text(), xml()]) {
          final again = parsePickedMarkdownSources([source], saved);
          expect(again.imports, isEmpty);
          expect(again.unchanged, 1);
        }
      });
    });

    test('a fresh import makes lessons with no text, so Regroup words loses '
        'none; a lesson that has text keeps it', () async {
      final provider = await loaded();

      await import(provider);

      final lesson = provider.lessons.single;
      expect(lesson.title, 'A');
      expect(lesson.markdownContent, isEmpty);
      expect(provider.lessonsWithTextIn(const ['Pleco']), isEmpty);

      // A lesson an earlier app imported with text keeps it.
      lesson.markdownContent = '# A\n\nWords from the Pleco category *A*.';
      await provider.importLessonFiles([
        for (final file in parsePickedMarkdownSources([
          export(),
        ], const {}).imports)
          file.preview,
      ]);
      expect(
        provider.lessons.single.markdownContent,
        '# A\n\nWords from the Pleco category *A*.',
      );
    });

    test('importing it again keeps the directions the person set', () async {
      final provider = await loaded();
      await import(provider);
      final words = {
        for (final word in provider.lessons.single.vocabularies)
          word.targetWord: word,
      };
      words['冷静']!.cardTargetToNative.isEnabled = false;
      words['冷静']!.cardNativeToTarget.isEnabled = true;
      words['学生']!.cardTargetToNative.isEnabled = false;
      words['学生']!.cardNativeToTarget.isEnabled = false;
      words['采取']!.cardTargetToNative.isEnabled = true;
      final before = directions(provider);

      await import(provider);

      expect(directions(provider), before);
    });

    group('duplicate words, before an import (#501)', () {
      // The same headword from two Pleco dictionaries, in two categories.
      PickedMarkdownSource twoDictionaries() => _export(
        [
          ('学生', 'xue2sheng5', 'noun student', 'A', reviewed),
          ('学生', 'xue2sheng5', 'noun student; pupil', 'B', null),
          ('学', 'xue2', 'verb study', 'B', null),
        ],
        dictionaries: ['PACE', 'PCED', 'PCED'],
      );

      Future<List<ImportDuplicate>> duplicates(
        AppProvider provider,
        PickedMarkdownSource source,
      ) {
        final files = parsePickedMarkdownSources([source], const {}).imports;
        return provider.duplicatesBeforeImport(
          [for (final file in files) file.preview],
          reviews: [for (final file in files) ...file.reviews],
        );
      }

      Future<void> importSource(
        AppProvider provider,
        PickedMarkdownSource source,
      ) {
        final files = parsePickedMarkdownSources([source], const {}).imports;
        return provider.importLessonFiles(
          [for (final file in files) file.preview],
          reviews: [for (final file in files) ...file.reviews],
          exported: exportedWordIds(files),
        );
      }

      test('the same headword from two dictionaries is listed, once', () async {
        final provider = await loaded();

        final found = await duplicates(provider, twoDictionaries());

        expect(found, hasLength(1));
        expect(
          {found.single.incoming.id, found.single.other.id},
          {'pleco-PACE-0', 'pleco-PCED-1'},
        );
        // The reviewed card counts as studied, so its progress is kept.
        final reviewedWord = found.single.incoming.id == 'pleco-PACE-0'
            ? found.single.incoming
            : found.single.other;
        expect(reviewedWord.reviews, greaterThan(0));
      });

      test(
        'merged as imported, the reviewed card keeps its progress',
        () async {
          final provider = await loaded();
          final found = await duplicates(provider, twoDictionaries());
          await importSource(provider, twoDictionaries());

          final merged = await provider.mergeAfterImport([
            (survivorId: 'pleco-PACE-0', absorbedIds: ['pleco-PCED-1']),
          ]);

          expect(found, hasLength(1));
          expect(merged, 1);
          final words = [
            for (final lesson in provider.lessons)
              for (final word in lesson.vocabularies) word.id,
          ];
          expect(words.where((id) => id == 'pleco-PACE-0'), isNotEmpty);
          expect(words, isNot(contains('pleco-PCED-1')));
        },
      );

      test('once merged, importing the export again neither lists nor '
          'brings back the merged card', () async {
        final provider = await loaded();
        await importSource(provider, twoDictionaries());
        await provider.mergeAfterImport([
          (survivorId: 'pleco-PACE-0', absorbedIds: ['pleco-PCED-1']),
        ]);

        expect(await duplicates(provider, twoDictionaries()), isEmpty);
        await importSource(provider, twoDictionaries());
        final words = [
          for (final lesson in provider.lessons)
            for (final word in lesson.vocabularies) (word.id, word.targetWord),
        ];
        expect(
          words.where((word) => word.$2 == '学生').map((w) => w.$1).toSet(),
          {'pleco-PACE-0'},
        );
      });

      test(
        'importing the export, or a later one, again lists nothing',
        () async {
          final provider = await loaded();
          await importSource(provider, twoDictionaries());

          expect(await duplicates(provider, twoDictionaries()), isEmpty);
          // A later export with the same cards and one more.
          final later = _export(
            [
              ('学生', 'xue2sheng5', 'noun student', 'A', reviewed),
              ('学生', 'xue2sheng5', 'noun student; pupil', 'B', null),
              ('学', 'xue2', 'verb study', 'B', null),
              ('老师', 'lao3shi1', 'noun teacher', 'B', null),
            ],
            name: 'flash-2612101019.xml',
            dictionaries: ['PACE', 'PCED', 'PCED', 'PACE'],
          );
          expect(await duplicates(provider, later), isEmpty);
        },
      );

      test('a headword read two ways is two words, though the meanings '
          'overlap', () async {
        final provider = await loaded();
        // As 拧 níng and nǐng in a real HSK export: both "twist".
        final heteronyms = _export([
          ('拧', 'ning2', 'verb twist; wring', 'A', reviewed),
          ('拧', 'ning3', 'verb twist; screw', 'A', null),
        ]);

        expect(await duplicates(provider, heteronyms), isEmpty);
      });

      test('an old deck, then Pleco over it, then the old deck deleted: '
          'the progress stays, and a later export lists nothing', () async {
        final provider = await loaded();
        // The app's own lesson, studied before Pleco came in.
        final old = await provider.importYaml(
          '---\ntarget: zh-CN\nmeaning: en\nvocabulary:\n  words:\n'
          '    - target: 学生\n      reading: xuésheng\n      meaning: student\n'
          '    - target: 认真\n      reading: rènzhēn\n'
          '      meaning: serious; earnest\n'
          '---\n# Old deck\n',
        );
        final studied = old.vocabularies.first;
        studied.cardTargetToNative.repetitions = 5;
        final oldIds = {for (final word in old.vocabularies) word.id};
        final pleco = _export([
          ('学生', 'xue2sheng5', 'noun student; pupil', 'A', null),
          ('认真', 'ren4zhen1', 'adjective conscientious; earnest', 'A', null),
          ('老师', 'lao3shi1', 'noun teacher', 'A', null),
        ]);

        final found = await duplicates(provider, pleco);
        expect(
          {for (final pair in found) (pair.incoming.id, pair.other.id)},
          {
            ('pleco-PACE-0', studied.id),
            ('pleco-PACE-1', old.vocabularies.last.id),
          },
        );
        await importSource(provider, pleco);
        // As the dialog picks: the studied word keeps its progress.
        await provider.mergeAfterImport([
          for (final pair in found)
            (survivorId: pair.other.id, absorbedIds: [pair.incoming.id]),
        ]);
        await provider.deleteLesson(old.id);

        final words = {
          for (final lesson in provider.lessons)
            for (final word in lesson.vocabularies) word.targetWord: word,
        };
        expect(words.keys, unorderedEquals(['学生', '认真', '老师']));
        expect(words['学生']!.id, studied.id);
        expect(words['学生']!.cardTargetToNative.repetitions, 5);

        expect(await duplicates(provider, pleco), isEmpty);
        await importSource(provider, pleco);
        final after = [
          for (final lesson in provider.lessons)
            for (final word in lesson.vocabularies) word,
        ];
        expect(
          after.map((word) => word.targetWord).toList()..sort(),
          ['学生', '老师', '认真']..sort(),
        );
        expect(
          after
              .firstWhere((word) => word.targetWord == '学生')
              .cardTargetToNative
              .repetitions,
          5,
        );
        expect(after.where((word) => oldIds.contains(word.id)), hasLength(2));
      });

      test('a merged card in a category new to a later export is the word '
          'it was merged into there too', () async {
        final provider = await loaded();
        await importSource(provider, twoDictionaries());
        await provider.mergeAfterImport([
          (survivorId: 'pleco-PACE-0', absorbedIds: ['pleco-PCED-1']),
        ]);
        final survivor = provider.lessons
            .expand((lesson) => lesson.vocabularies)
            .firstWhere((word) => word.id == 'pleco-PACE-0');

        await importSource(
          provider,
          _export(
            [
              ('学生', 'xue2sheng5', 'noun student', 'A', reviewed),
              ('学生', 'xue2sheng5', 'noun student; pupil', 'B', null),
              ('学', 'xue2', 'verb study', 'B', null),
              ('学生', 'xue2sheng5', 'noun student; pupil', 'C', null),
            ],
            dictionaries: ['PACE', 'PCED', 'PCED', 'PCED'],
            // The card of category B, in C too.
            entryIds: [0, 1, 2, 1],
          ),
        );

        final inC = provider.lessons
            .firstWhere((lesson) => lesson.title == 'C')
            .vocabularies
            .single;
        expect(inC.id, 'pleco-PACE-0');
        expect(identical(inC.shared, survivor.shared), isTrue);
      });

      test('reviews a later export has for a merged card go to the word it '
          'was merged into, where the newer progress wins', () async {
        final provider = await loaded();
        final old = await provider.importYaml(
          '---\ntarget: zh-CN\nmeaning: en\nvocabulary:\n  words:\n'
          '    - target: 学生\n      reading: xuésheng\n      meaning: student\n'
          '---\n# Old deck\n',
        );
        final kept = old.vocabularies.single.id;
        PickedMarkdownSource pleco(int? reviewedAt) => _export([
          ('学生', 'xue2sheng5', 'noun student; pupil', 'A', reviewedAt),
        ]);
        await importSource(provider, pleco(null));
        await provider.mergeAfterImport([
          (survivorId: kept, absorbedIds: ['pleco-PACE-0']),
        ]);
        await provider.deleteLesson(old.id);

        await importSource(provider, pleco(reviewed));

        final word = provider.lessons.single.vocabularies.single;
        expect(word.id, kept);
        expect(
          word.cardTargetToNative.lastReviewed,
          DateTime.fromMillisecondsSinceEpoch(reviewed * 1000),
        );
      });

      test('the saved lessons of an export made before do not count', () async {
        final provider = await loaded();
        await importSource(provider, export());

        expect(await duplicates(provider, export()), isEmpty);
      });
    });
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

import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/ai/deepseek_service.dart';
import 'package:lingua_srs/views/yaml_import_view.dart';
import 'package:lingua_srs/widgets/lesson/import_language_row.dart';
import 'package:lingua_srs/widgets/lesson/lesson_language_dialog.dart';
import 'package:lingua_srs/widgets/markdown/markdown_text_field.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/enter_api_key.dart';
import '../../support/library_files.dart';
import '../../support/secret_storage_mock.dart';

void main() {
  // The provider loads the library, AI chats included, without a
  // path_provider mock here.
  keepLibraryInPreferences();

  testWidgets('offers separate file and folder import actions', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MaterialApp(home: YamlImportView()));
    await tester.pumpAndSettle();

    expect(find.text('Files'), findsOneWidget);
    expect(find.text('Folder'), findsOneWidget);
    // Files are picked, not dropped: there is no drop hint.
    expect(find.textContaining('.md, .yaml, .yml, or .zip'), findsNothing);
    expect(find.text('Pick File'), findsNothing);
    expect(find.text('Pick ZIP'), findsNothing);
  });

  group('Pleco export', () {
    // Narrower than 700, as a phone: the file button is an icon, its tooltip
    // seen on long press.
    Future<void> open(WidgetTester tester, String? shown) async {
      tester.view.physicalSize = const Size(600, 800);
      tester.view.devicePixelRatio = 1;
      YamlImportView.debugSupportsFolderImport = false;
      addTearDown(() {
        YamlImportView.debugSupportsFolderImport = null;
        tester.view.reset();
      });
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
      });
      final provider = _ShownLanguage(shown);
      addTearDown(provider.dispose);
      for (var i = 0; i < 100 && provider.isLoading; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: provider,
          child: const MaterialApp(home: YamlImportView()),
        ),
      );
      await tester.pumpAndSettle();
    }

    final hint = find.byKey(const ValueKey('import-app-export'));
    final tooltip = find.byTooltip(
      'Import Markdown, YAML, or ZIP files, or a Pleco export (Chinese)',
    );

    testWidgets('is in the Import from menu while Mandarin is shown', (
      tester,
    ) async {
      final picker = _FakePicker();
      FilePickerPlatform.instance = picker;
      await open(tester, 'zh-tw');

      expect(
        tester.widget<Text>(hint).data,
        'Or use Import from, above, for Pleco or Wiktionary.',
      );
      expect(tooltip, findsOneWidget);
      await tester.tap(find.text('Import from'));
      await tester.pumpAndSettle();
      // The text first; the XML says it is the one with progress.
      final text = find.text('Pleco flashcards (Traditional, .txt)');
      final xml = find.text(
        'Pleco flashcards with progress (Traditional, .xml)',
      );
      expect(tester.getTopLeft(text).dy, lessThan(tester.getTopLeft(xml).dy));
      await tester.tap(text);
      await tester.pumpAndSettle();
      expect(picker.extensions, ['txt']);

      await tester.tap(find.text('Import from'));
      await tester.pumpAndSettle();
      await tester.tap(xml);
      await tester.pumpAndSettle();
      expect(picker.extensions, ['xml']);
    });

    testWidgets('is read for the region picked, again when it changes', (
      tester,
    ) async {
      FilePickerPlatform.instance = _FakePicker({
        'flash.xml':
            '<plecoflash><cards><card><entry>'
            '<headword charset="sc">学生</headword>'
            '<headword charset="tc">學生</headword>'
            '<pron>xue2sheng5</pron><defn>noun student</defn>'
            '</entry></card></cards></plecoflash>',
      });
      await open(tester, 'zh-tw');
      Future<void> read() async {
        for (var i = 0; i < 20; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        await tester.pumpAndSettle();
      }

      await tester.tap(find.text('Import from'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.text('Pleco flashcards with progress (Traditional, .xml)'),
      );
      await read();
      expect(find.textContaining('ZH-TW · Pleco (Taiwan) · '), findsOneWidget);

      await tester.tap(find.text('Editor'));
      await tester.pumpAndSettle();
      await pickLanguage(tester, 'zh-CN');
      await read();
      expect(find.textContaining('ZH-CN · Pleco · '), findsOneWidget);
      await tester.tap(find.text('Editor'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(hint).data,
        'Or use Import from, above, for Pleco or Wiktionary.',
      );
    });

    testWidgets('names the words the dictionary has no meaning for, whole at '
        'every size', (tester) async {
      FilePickerPlatform.instance = _FakePicker({
        'flash.txt':
            '// Verbs\n采取[採取]\tcai3qu3\tverb adopt\n'
            '畅谈[暢談]\tchang4tan2\t\n孕育[孕育]\tyun4yu4\t\n',
      });
      for (final size in const [
        Size(360, 640),
        Size(750, 832),
        Size(832, 750),
        Size(1440, 900),
      ]) {
        await open(tester, 'zh-cn');
        tester.view.physicalSize = size;
        // About a phone's normal text: the test font is twice as wide.
        tester.platformDispatcher.textScaleFactorTestValue = 0.5;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Import from'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pleco flashcards (.txt)'));
        final note = find.text(
          '2 words have no meaning in the dictionary: 畅谈 chàngtán, 孕育 yùnyù. '
          'They are imported without one, for you to fill in later.',
        );
        for (var i = 0; i < 40 && note.evaluate().isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        await tester.pumpAndSettle();

        expect(note, findsOneWidget, reason: '$size');
        expect(tester.takeException(), isNull, reason: '$size');
        final box = tester.getRect(note);
        expect(box.left, greaterThanOrEqualTo(0), reason: '$size');
        expect(box.right, lessThanOrEqualTo(size.width), reason: '$size');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('says how many cards have no Cantonese reading, whole at every '
        'size, and imports them once Mandarin is picked', (tester) async {
      const without =
          '老师[老師]\tlao3shi1\tnoun made-up\n'
          '朋友[朋友]\tpeng2you5\tnoun made-up\n';
      const note =
          '2 cards have no Cantonese reading, so they were left out. '
          'To import them as Mandarin, change Language.';
      Future<void> settle(Finder finder) async {
        for (var i = 0; i < 40 && finder.evaluate().isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        await tester.pumpAndSettle();
      }

      for (final (text, shown) in [
        ('学校[學校]\txue2xiao4{hok6 haau6}\tnoun made-up\n$without', note),
        // None has one: nothing to import, and why.
        (without, 'No cards to import. $note'),
      ]) {
        FilePickerPlatform.instance = _FakePicker({'flash.txt': text});
        for (final size in const [
          Size(360, 640),
          Size(750, 832),
          Size(832, 750),
          Size(1440, 900),
        ]) {
          await open(tester, 'yue');
          tester.view.physicalSize = size;
          tester.platformDispatcher.textScaleFactorTestValue = 0.5;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Import from'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Pleco flashcards (Traditional, .txt)'));
          await settle(find.text(shown));

          expect(find.text(shown), findsOneWidget, reason: '$size');
          expect(tester.takeException(), isNull, reason: '$size');
          final box = tester.getRect(find.text(shown));
          expect(box.left, greaterThanOrEqualTo(0), reason: '$size');
          expect(box.right, lessThanOrEqualTo(size.width), reason: '$size');
          if (text != without) {
            expect(
              find.textContaining('YUE · Pleco (Cantonese) · '),
              findsOneWidget,
            );
          }
          if (size.width == 360 && text != without) {
            await tester.tap(find.text('Editor'));
            await tester.pumpAndSettle();
            await pickLanguage(tester, 'zh-CN');
            await settle(find.textContaining('ZH-CN · Pleco · '));
            expect(find.textContaining('ZH-CN · Pleco · '), findsOneWidget);
            expect(find.text(note), findsNothing);
          }
          await tester.pumpWidget(const SizedBox());
        }
      }
    });

    testWidgets('is only in the tooltip for another language, or none', (
      tester,
    ) async {
      for (final shown in ['nl', null]) {
        await open(tester, shown);

        expect(hint, findsNothing, reason: '$shown');
        expect(find.text('Import from'), findsNothing, reason: '$shown');
        expect(tooltip, findsOneWidget, reason: '$shown');
        // A new screen for each: the same one isn't built again.
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('shows once Mandarin is picked, with no Chinese lessons', (
      tester,
    ) async {
      await open(tester, null);
      expect(find.text('Detect from the text'), findsOneWidget);

      await pickLanguage(tester, 'zh-CN');

      expect(find.text('Mandarin (Mainland)'), findsOneWidget);
      expect(find.text('Import from'), findsOneWidget);
      expect(hint, findsOneWidget);
      // The languages with only Wiktionary's words.
      for (final language in ['es', 'vi']) {
        await pickLanguage(tester, language);
        expect(
          tester.widget<Text>(hint).data,
          'Or use Import from, above, for Wiktionary.',
        );
      }
      // Cantonese has both, as Mandarin does.
      await pickLanguage(tester, 'yue');
      expect(
        tester.widget<Text>(hint).data,
        'Or use Import from, above, for Pleco or Wiktionary.',
      );
      // Japanese and Korean have a dictionary in its place.
      await pickLanguage(tester, 'ja');
      expect(
        tester.widget<Text>(hint).data,
        'Or use Import from, above, for JMdict.',
      );
      await pickLanguage(tester, 'ko');
      expect(
        tester.widget<Text>(hint).data,
        'Or use Import from, above, for Korean Basic Dictionary.',
      );
    });

    testWidgets('is not offered when adding vocabulary to a lesson', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: YamlImportView(vocabularyOnly: true)),
      );
      await tester.pumpAndSettle();

      expect(hint, findsNothing);
      expect(find.byKey(const ValueKey('import-language')), findsNothing);
    });
  });

  group('the import language', () {
    const latin = '# Saludos\n\n## Vocabulary\n\n- hola — hello\n';
    const han = '# 水\n\n## Vocabulary\n\n- 水 — water\n';

    // Reads what was typed or picked: storage and an isolate, a few times
    // over, while the screen shows its progress.
    Future<void> parse(WidgetTester tester) async {
      await tester.pump(const Duration(milliseconds: 301));
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
    }

    Future<_ShownLanguage> open(
      WidgetTester tester,
      String? shown,
      Size size,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
      });
      final provider = _ShownLanguage(shown);
      addTearDown(provider.dispose);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: provider,
          child: const MaterialApp(home: YamlImportView()),
        ),
      );
      await tester.pumpAndSettle();
      return provider;
    }

    String languages(WidgetTester tester) => tester
        .widget<Text>(find.byKey(const ValueKey('preview-languages')))
        .data!;

    testWidgets('fits at every size, with the longest name', (tester) async {
      for (final size in const [
        Size(360, 640),
        Size(750, 832),
        Size(832, 750),
        Size(1440, 900),
      ]) {
        await open(tester, 'zh-tw', size);
        expect(tester.takeException(), isNull, reason: '$size');
        final field = tester.getRect(
          find.byKey(const ValueKey('import-language')),
        );
        final from = tester.getRect(find.byKey(const ValueKey('import-from')));
        final name = tester.getRect(find.text('e.g. Unit 2::Lesson 1'));
        expect(field.bottom, lessThan(name.top), reason: '$size');
        // A phone has no room for the full name beside the menu.
        expect(
          find.text(
            size.width < 700
                ? 'Mandarin (Taiwan)'
                : 'Mandarin Chinese (Taiwan)',
          ),
          findsOneWidget,
          reason: '$size',
        );
        expect(from.left, greaterThan(field.right), reason: '$size');
        expect(from.right, lessThanOrEqualTo(size.width), reason: '$size');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('reads kanji alone as the language shown, and again as the '
        'one picked, leaving the app\'s', (tester) async {
      final provider = await open(tester, 'ja', const Size(1440, 900));
      await tester.enterText(find.byType(TextField).last, han);
      await parse(tester);
      expect(languages(tester), startsWith('JA · '));

      await pickLanguage(tester, 'zh-TW');
      await parse(tester);

      expect(languages(tester), startsWith('ZH-TW · '));
      expect(provider.activeLanguage, 'ja');
    });

    testWidgets('is asked for when the text cannot be in the one shown', (
      tester,
    ) async {
      await open(tester, 'ja', const Size(1440, 900));
      await tester.enterText(find.byType(TextField).last, latin);
      await parse(tester);
      expect(
        find.byKey(const ValueKey('unknown-language-banner')),
        findsOneWidget,
      );

      await pickLanguage(tester, 'es');
      await parse(tester);

      expect(languages(tester), startsWith('ES · '));
    });

    testWidgets('lists the official languages first, learned or not', (
      tester,
    ) async {
      const official = ['ko', 'ja', 'zh-CN', 'zh-TW'];
      for (final (learned, next) in [
        (<String>[], ['es', 'fr', 'de', 'it', 'pt', 'ru', 'vi', 'yue']),
        // One being learned stays, though nothing can be imported for it.
        (
          ['zh-tw', 'en', 'es'],
          ['en', 'es', 'fr', 'de', 'it', 'pt', 'ru', 'vi', 'yue'],
        ),
      ]) {
        final provider = await open(tester, null, const Size(360, 640));
        provider.learned = learned;
        // Built again with them.
        await pickLanguage(tester, 'ja');
        await tester.tap(find.byKey(const ValueKey('import-language')));
        await tester.pumpAndSettle();
        final items = [
          for (final item in tester.widgetList<PopupMenuItem<String>>(
            find.byWidgetPredicate(
              (widget) => widget is PopupMenuItem<String>,
              skipOffstage: false,
            ),
          ))
            item.value!,
        ];
        // The last is for any other, by its code.
        expect(items, [...official, ...next, '']);
        expect(
          find.text('Other languages…', skipOffstage: false),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('names only languages with something to import from', (
      tester,
    ) async {
      for (final tag in LessonLanguageDialog.choices) {
        expect(
          LanguageSupport.of(tag).importFormats(tag),
          isNotEmpty,
          reason: tag,
        );
      }
      for (final tag in ['en', 'id', 'tr', 'nl']) {
        expect(LanguageSupport.of(tag).importFormats(tag), isEmpty);
        expect(LessonLanguageDialog.languageTag(tag), tag);
      }
      // The question about a lesson's language names the same ones.
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: LessonLanguageDialog())),
      );
      expect(
        [
          for (final chip in tester.widgetList<ActionChip>(
            find.byType(ActionChip),
          ))
            (chip.key! as ValueKey<String>).value,
        ],
        [
          for (final tag in LessonLanguageDialog.choices)
            'lesson-language-$tag',
        ],
      );
    });

    testWidgets('decides the example in the empty editor', (tester) async {
      await open(tester, 'ja', const Size(1440, 900));
      String hint() => tester
          .widget<TextField>(find.byType(TextField).last)
          .decoration!
          .hintText!;
      expect(hint(), contains('- 学校 (がっこう) - school\n'));
      await pickLanguage(tester, 'zh-TW');
      expect(hint(), contains('- 學校 (xuéxiào) - school\n'));
      await pickLanguage(tester, 'es');
      expect(hint(), contains('- word - school\n'));
    });

    testWidgets('can be one given by its code', (tester) async {
      await open(tester, 'ja', const Size(360, 640));
      await pickLanguage(tester, 'other');
      expect(find.text('Import language'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('lesson-language-other')),
        'nl',
      );
      await tester.tap(find.text('Use code'));
      await tester.pumpAndSettle();
      expect(find.text('Dutch'), findsOneWidget);
    });

    testWidgets('applies to picked files that do not state theirs, read '
        'again when another is picked', (tester) async {
      FilePickerPlatform.instance = _FakePicker({
        'han.md': han,
        'stated.md':
            '---\ntarget: ko\nvocabulary:\n  a:\n    - target: 물\n'
            '      meaning: water\n---\n# Stated\n',
        'latin.md': latin,
      });
      await open(tester, 'ja', const Size(1440, 900));
      await pickLanguage(tester, 'zh-TW');
      void expectRead(String han, String latin) {
        for (final (title, language) in [
          ('水', han),
          ('Saludos', latin),
          ('Stated', 'KO'),
        ]) {
          final tile = tester.widget<ListTile>(
            find.ancestor(
              of: find.text(title),
              matching: find.byType(ListTile),
            ),
          );
          expect((tile.subtitle! as Text).data, startsWith('$language · '));
        }
      }

      await tester.tap(find.text('Files'));
      await parse(tester);
      expectRead('ZH-TW', 'ZH-TW');

      await pickLanguage(tester, 'ja');
      await parse(tester);
      expectRead('JA', 'JA');
      expect(tester.takeException(), isNull);
    });
  });

  group('the lessons checked at first', () {
    const pleco =
        '// A\n学生[學生]\txue2sheng5\tnoun student\n'
        '// B\n老师[老師]\tlao3shi1\tnoun teacher\n';
    const markdown = {
      'a.md': '# A\n\n## Vocabulary\n\n- 水 - water\n',
      'b.md': '# B\n\n## Vocabulary\n\n- 茶 - tea\n',
    };

    Future<void> open(
      WidgetTester tester,
      Size size,
      Map<String, String> files,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      // The test font is about twice as wide as a phone's.
      tester.platformDispatcher.textScaleFactorTestValue = 0.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      FilePickerPlatform.instance = _FakePicker(files);
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
      });
      final provider = _ShownLanguage('zh-cn');
      addTearDown(provider.dispose);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: provider,
          child: const MaterialApp(home: YamlImportView()),
        ),
      );
      await tester.pumpAndSettle();
    }

    final checkAll = find.widgetWithText(TextButton, 'Check all');
    final uncheckAll = find.widgetWithText(TextButton, 'Uncheck all');

    Future<void> read(WidgetTester tester) async {
      for (var i = 0; i < 100 && checkAll.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
    }

    // How many of the two lessons are checked, with the buttons to match.
    void expectChecked(WidgetTester tester, Size size, int count) {
      expect(
        [
          for (final box in tester.widgetList<Checkbox>(find.byType(Checkbox)))
            box.value,
        ].where((checked) => checked!),
        hasLength(count),
      );
      expect(find.byType(Checkbox), findsNWidgets(2));
      expect(
        find.text(size.width < 700 ? 'Save $count' : 'Import $count Lessons'),
        findsOneWidget,
      );
      expect(tester.widget<TextButton>(checkAll).enabled, count < 2);
      expect(tester.widget<TextButton>(uncheckAll).enabled, count > 0);
      expect(tester.takeException(), isNull);
    }

    Future<void> tapOn(WidgetTester tester, Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Finder filesButton(Size size) => size.width < 700
        ? find.byTooltip(
            'Import Markdown, YAML, or ZIP files, or a Pleco export (Chinese)',
          )
        : find.text('Files');

    for (final size in const [Size(360, 640), Size(1440, 900)]) {
      testWidgets('are all of them from an Import from file, at $size', (
        tester,
      ) async {
        await open(tester, size, {'flash.txt': pleco});
        await tapOn(tester, find.text('Import from'));
        await tester.tap(find.text('Pleco flashcards (.txt)'));
        await read(tester);
        expectChecked(tester, size, 2);

        await tapOn(tester, find.byType(Checkbox).first);
        expectChecked(tester, size, 1);
        await tapOn(tester, uncheckAll);
        expectChecked(tester, size, 0);
        await tapOn(tester, checkAll);
        expectChecked(tester, size, 2);

        // Another language reads the export again: still from the menu.
        if (size.width < 700) await tapOn(tester, find.text('Editor'));
        await pickLanguage(tester, 'zh-TW');
        await read(tester);
        expectChecked(tester, size, 2);
      });

      // By how the import was started, not by the app or the file type.
      testWidgets('are all of them from any other entry, at $size', (
        tester,
      ) async {
        await open(tester, size, markdown);
        tester
            .widget<ImportLanguageRow>(find.byType(ImportLanguageRow))
            .onFormat(
              const ImportFormat(
                app: 'Another app',
                name: 'Another app',
                extensions: ['md'],
              ),
            );
        await read(tester);
        expectChecked(tester, size, 2);
      });

      testWidgets('are none from the file button, at $size', (tester) async {
        for (final files in [
          {'flash.txt': pleco},
          markdown,
        ]) {
          await open(tester, size, files);
          await tester.tap(filesButton(size));
          await read(tester);
          expectChecked(tester, size, 0);
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets('cannot be changed by the buttons while files are read or '
          'imported, at $size', (tester) async {
        await open(tester, size, markdown);
        await tester.tap(filesButton(size));
        await tester.pump();
        await tester.pump();
        // The list and its buttons come once the files are read.
        if (size.width >= 700) {
          // A phone shows it on the Editor tab.
          expect(find.byType(LinearProgressIndicator), findsOneWidget);
        }
        expect(checkAll, findsNothing);
        expect(uncheckAll, findsNothing);
        await read(tester);

        // With one checked, both would be enabled if not for the import.
        await tapOn(tester, find.byType(Checkbox).first);
        expectChecked(tester, size, 1);
        await tester.tap(
          find.text(size.width < 700 ? 'Save 1' : 'Import 1 Lessons'),
        );
        await tester.pump();
        expect(tester.widget<TextButton>(checkAll).enabled, isFalse);
        expect(tester.widget<TextButton>(uncheckAll).enabled, isFalse);
        for (var i = 0; i < 10; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
      });
    }
  });

  testWidgets('hides folder import where there are no desktop folders', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() {
      YamlImportView.debugSupportsFolderImport = null;
      tester.binding.setSurfaceSize(null);
    });
    YamlImportView.debugSupportsFolderImport = false;

    await tester.pumpWidget(const MaterialApp(home: YamlImportView()));
    await tester.pumpAndSettle();

    expect(find.text('Files'), findsOneWidget);
    expect(find.text('Folder'), findsNothing);
    expect(find.byIcon(Icons.folder_open_outlined), findsNothing);
  });

  testWidgets('starts with empty Markdown input and import disabled', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MaterialApp(home: YamlImportView()));
    await tester.pumpAndSettle();

    expect(find.text('e.g. Unit 2::Lesson 1'), findsOneWidget);
    expect(tester.widgetList<TextField>(find.byType(TextField)).length, 2);
    final markdownInput = tester
        .widgetList<TextField>(find.byType(TextField))
        .last;
    expect(markdownInput.maxLines, isNull);
    expect(markdownInput.expands, isTrue);
    expect(markdownInput.style?.fontFamily, 'monospace');
    expect(markdownInput.controller?.text, isEmpty);
    // The placeholder is a lesson in Markdown, with no YAML: a title, text
    // and a ## Vocabulary list the words are read from.
    final hint = markdownInput.decoration!.hintText!;
    expect(hint, startsWith('# Lesson 1\n'));
    expect(hint, isNot(contains('---')));
    // Easy to type: a hyphen, not an em dash.
    expect(hint, isNot(contains('—')));
    expect(find.text('Markdown'), findsOneWidget);
    // The Files tab's drop hint mentions YAML frontmatter too: find the
    // editor's own line.
    expect(
      find.textContaining('List words under a ## Vocabulary heading'),
      findsOneWidget,
    );
    expect(
      find.textContaining('YAML frontmatter with vocabulary:, or plain YAML'),
      findsOneWidget,
    );
    // Pasted HTML is converted, as in the lesson editor.
    expect(find.byType(MarkdownTextField), findsOneWidget);
    // With no language known, it says what goes where.
    expect(hint, contains('- word (reading) - student\n'));
    expect(find.text('Enter Markdown to see preview'), findsOneWidget);

    final importButton = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Import Markdown'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(importButton.onPressed, isNull);
  });

  testWidgets('parses Markdown frontmatter in the text editor', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MaterialApp(home: YamlImportView()));
    await tester.enterText(find.byType(TextField).last, '''
---
vocabulary:
  nouns:
    - ko: 배
      en: pear
---
# Lesson 7: Markdown import

The full lesson body.
''');
    await tester.pump(const Duration(milliseconds: 301));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pump();
    // The parse lands in a microtask after that frame: build it.
    await tester.pump();

    expect(
      find.text('Import Markdown'),
      findsOneWidget,
      reason: tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data)
          .join('\n'),
    );
    expect(find.text('Lesson 7: Markdown import'), findsOneWidget);
  });

  testWidgets('keeps the preview while typing and parses once it pauses', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    Future<void> waitForParse() async {
      await tester.pump(const Duration(milliseconds: 301));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      await tester.pump();
      // The parse lands in a microtask after that frame: build it.
      await tester.pump();
    }

    FilledButton importButton() => tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Import Markdown'),
        matching: find.byType(FilledButton),
      ),
    );

    await tester.pumpWidget(const MaterialApp(home: YamlImportView()));
    const lesson =
        '---\nvocabulary:\n  nouns:\n    - ko: 배\n      en: pear\n---\n';
    await tester.enterText(find.byType(TextField).last, '$lesson# Lesson A\n');
    await waitForParse();
    expect(find.text('Lesson A'), findsOneWidget);
    expect(importButton().onPressed, isNotNull);

    // Typing: no progress bar, no cleared preview and no Import button
    // turning grey on each key. Import parses the new text first instead.
    await tester.enterText(find.byType(TextField).last, '$lesson# Lesson AB\n');
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Lesson A'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('Parsing lesson...'), findsNothing);
    expect(importButton().onPressed, isNotNull);

    await waitForParse();
    expect(find.text('Lesson AB'), findsOneWidget);
    expect(importButton().onPressed, isNotNull);
  });

  testWidgets('a button pressed while typing acts on the text as it is', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MaterialApp(home: YamlImportView()));
    const start = '---\nvocabulary:\n---\n# Lesson\n\n## Vocabulary\n\n';
    await tester.enterText(
      find.byType(TextField).last,
      '$start- 학교 - school\n',
    );
    await tester.pump(const Duration(milliseconds: 301));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Move words to frontmatter'), findsOneWidget);

    // A word typed just now, before the preview has caught up, still moves.
    await tester.enterText(
      find.byType(TextField).last,
      '$start- 학교 - school\n- 책 - book\n',
    );
    await tester.pump();
    await tester.tap(find.text('Move words to frontmatter'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pump();
    await tester.pump();

    final text = tester
        .widgetList<TextField>(find.byType(TextField))
        .last
        .controller!
        .text;
    expect(text, contains('target: 학교'));
    expect(text, contains('target: 책'));
  });

  testWidgets('offers to add a vocabulary to Markdown with no words', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    Future<void> waitForParse() async {
      await tester.pump(const Duration(milliseconds: 301));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      await tester.pump();
      // The parse lands in a microtask after that frame: build it.
      await tester.pump();
    }

    await tester.pumpWidget(const MaterialApp(home: YamlImportView()));
    // As pasted from a web page: a rule that YAML reads as a new document.
    await tester.enterText(
      find.byType(TextField).last,
      '# 인사\n\nHello is **안녕하세요**.\n\n---\n\nMore text.\n',
    );
    await waitForParse();

    expect(find.textContaining('Parse Error'), findsNothing);
    expect(find.textContaining('no words to study yet'), findsOneWidget);
    // No AI key here: only the button that needs none.
    expect(find.text('Generate vocabulary list with AI'), findsNothing);

    await tester.tap(find.text('Continue without words'));
    await waitForParse();

    final text = tester
        .widgetList<TextField>(find.byType(TextField))
        .last
        .controller!
        .text;
    expect(text, startsWith('---\ntarget: ko\nvocabulary:\n---\n'));
    expect(find.textContaining('no words to study yet'), findsNothing);
    expect(find.text('인사'), findsWidgets);
  });

  group('listing the words with AI fails', () {
    const lesson = '# あいさつ\n\nHello is **こんにちは**.\n';
    setUp(setUpSecretStorage);

    /// The import screen with [lesson] typed in it, on the Words tab where
    /// there are tabs. DeepSeek answers each request with the next of
    /// [replies].
    Future<AppProvider> open(
      WidgetTester tester,
      Size size,
      List<http.Response> replies,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final original = DeepSeekService.newClient;
      DeepSeekService.newClient = () =>
          MockClient((_) async => replies.removeAt(0));
      addTearDown(() => DeepSeekService.newClient = original);
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
      });
      final provider = AppProvider();
      addTearDown(provider.dispose);
      for (var i = 0; i < 100 && provider.isLoading; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.runAsync(() => provider.setDeepSeekApiKey('k'));
      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: provider,
          child: const MaterialApp(home: YamlImportView()),
        ),
      );
      if (find.byType(TextField).evaluate().length < 2) {
        await tester.tap(find.text('Tap to write Markdown'));
        await tester.pumpAndSettle();
      }
      await tester.enterText(find.byType(TextField).last, lesson);
      return provider;
    }

    Future<void> until(WidgetTester tester, Finder finder) async {
      for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(finder, findsOneWidget);
    }

    String text(WidgetTester tester) => tester
        .widgetList<TextField>(find.byType(TextField, skipOffstage: false))
        .last
        .controller!
        .text;

    final generate = find.text('Generate vocabulary list with AI');
    final failed = find.textContaining('Could not list the words with AI');
    final retry = find.text('Retry');

    http.Response words() => http.Response.bytes(
      utf8.encode(
        jsonEncode({
          'choices': [
            {
              'message': {
                'content': jsonEncode({
                  'words': [
                    {'section': 'phrases', 'word': 'こんにちは', 'meaning': 'hello'},
                  ],
                }),
              },
              'finish_reason': 'stop',
            },
          ],
        }),
      ),
      200,
    );

    testWidgets('the lesson stays as it was, and Retry asks again', (
      tester,
    ) async {
      await open(tester, const Size(1440, 900), [
        http.Response('busy', 503),
        words(),
      ]);
      await until(tester, generate);
      await tester.tap(generate);
      await until(tester, failed);
      expect(text(tester), lesson);
      expect(find.text('Continue without words'), findsOneWidget);

      await tester.tap(retry);
      for (var i = 0; i < 100 && text(tester) == lesson; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(text(tester), contains('target: こんにちは'));
      await tester.pump(const Duration(seconds: 1));
      expect(failed, findsNothing);
    });

    testWidgets('editing the lesson takes the error away', (tester) async {
      await open(tester, const Size(1440, 900), [http.Response('busy', 503)]);
      await until(tester, generate);
      await tester.tap(generate);
      await until(tester, failed);
      await tester.enterText(find.byType(TextField).last, '$lesson\nMore.\n');
      await until(tester, generate);
      expect(failed, findsNothing);
    });

    testWidgets('a rejected key can be replaced without leaving the lesson', (
      tester,
    ) async {
      final provider = await open(tester, const Size(1440, 900), [
        http.Response('bad', 401),
      ]);
      await until(tester, generate);
      await tester.tap(generate);
      await until(tester, failed);
      expect(find.textContaining('rejected your API key'), findsOneWidget);
      expect(provider.canUseAi, isFalse);
      expect(retry, findsNothing);
      expect(generate, findsNothing);
      expect(find.text('Continue without words'), findsOneWidget);

      await tester.tap(find.text('Enter new API key'));
      await tester.pumpAndSettle();
      await enterApiKey(tester, 'good');
      await tester.pumpAndSettle();
      expect(failed, findsNothing);
      expect(generate, findsOneWidget);
      expect(text(tester), lesson);
    });
  });

  testWidgets('asks for the language of a lesson that does not show it', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    Future<void> waitForParse() async {
      await tester.pump(const Duration(milliseconds: 301));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      await tester.pump();
      await tester.pump();
    }

    await tester.pumpWidget(const MaterialApp(home: YamlImportView()));
    await tester.enterText(
      find.byType(TextField).last,
      '# Saludos\n\n## Vocabulary\n\n- hola — hello\n',
    );
    await waitForParse();

    // Not read as Korean, and not a parse error: the language is asked for.
    expect(find.textContaining('Parse Error'), findsNothing);
    expect(find.byKey(const ValueKey('unknown-language-banner')), findsOne);
    // Text was entered: no placeholder under the banner (#309).
    expect(find.text('Enter Markdown to see preview'), findsNothing);

    await tester.tap(find.text('Choose language'));
    await tester.pumpAndSettle();
    expect(find.text('Which language is this lesson in?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('lesson-language-es')));
    await tester.pumpAndSettle();
    await waitForParse();

    expect(find.byKey(const ValueKey('unknown-language-banner')), findsNothing);
    expect(find.text('Saludos'), findsWidgets);
    // The lesson doesn't say what its meanings are in: no EN is assumed.
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('preview-languages'))).data,
      startsWith('ES · '),
    );
  });

  group('the parsed words', () {
    Future<void> open(WidgetTester tester, Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: YamlImportView()));
      await tester.pumpAndSettle();
    }

    final tabs = find.byType(Tab);

    // The editor's own Edit | Preview switch shows the lesson's text
    // rendered: the tab with the words read from it has another name.
    testWidgets('are the Words tab on a phone, not a second Preview', (
      tester,
    ) async {
      await open(tester, const Size(360, 640));

      // The Words tab's name is beside its dot, not in Tab.text.
      expect(
        [
          for (final tab in tabs.evaluate())
            tester
                .widget<Text>(
                  find.descendant(
                    of: find.byWidget(tab.widget),
                    matching: find.byType(Text),
                  ),
                )
                .data,
        ],
        ['Editor', 'Words'],
      );
      expect(
        find.descendant(
          of: find.byType(TabBar),
          matching: find.text('Preview'),
        ),
        findsNothing,
      );

      await tester.tap(find.text('Words'));
      await tester.pumpAndSettle();
      expect(find.text('Validation & Preview'), findsOneWidget);
      expect(find.text('Enter Markdown to see preview'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    // A dot on the Words tab says a parse filled or updated it while the
    // Editor tab was shown; opening the tab clears it.
    testWidgets('mark the Words tab when filled or updated unseen', (
      tester,
    ) async {
      await open(tester, const Size(360, 640));
      bool dot() => tester
          .widget<Visibility>(
            find.byKey(const ValueKey('import-words-updated')),
          )
          .visible;
      Future<void> type(String text) async {
        await tester.enterText(find.byType(TextField).last, text);
        await tester.pump(const Duration(milliseconds: 301));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 500)),
        );
        await tester.pump();
        // The parse lands in a microtask after that frame: build it.
        await tester.pump();
      }

      Future<void> show(String tab) async {
        await tester.tap(find.text(tab));
        await tester.pumpAndSettle();
      }

      const lesson =
          '---\ntarget: ja\nvocabulary:\n  nouns:\n'
          '    - target: 水\n      reading: みず\n      meaning: water\n---\n';
      expect(dot(), isFalse);

      await type('$lesson# Drinks\n');
      expect(dot(), isTrue, reason: 'filled');

      await show('Words');
      expect(dot(), isFalse, reason: 'seen');
      expect(find.text('Drinks'), findsOneWidget);

      await show('Editor');
      expect(dot(), isFalse, reason: 'nothing new');
      await type('$lesson# Cold drinks\n');
      expect(dot(), isTrue, reason: 'updated');

      // A parse error changes the tab too.
      await show('Words');
      await show('Editor');
      await type('vocabulary: [');
      expect(dot(), isTrue, reason: 'error');
      expect(tester.takeException(), isNull);
    });

    // Wider, the editor and the words are side by side as before: no tabs.
    for (final size in const [
      Size(750, 832),
      Size(832, 750),
      Size(1440, 900),
    ]) {
      testWidgets('are beside the editor at $size, without tabs', (
        tester,
      ) async {
        await open(tester, size);

        expect(tabs, findsNothing);
        expect(find.text('Validation & Preview'), findsOneWidget);
        expect(find.text('Enter Markdown to see preview'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('warns that ## Vocabularies is not a Vocabulary section', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MaterialApp(home: YamlImportView()));
    await tester.enterText(
      find.byType(TextField).last,
      '---\nvocabulary:\n---\n# Lesson\n\n## Vocabularies\n\n- 학교 - school\n',
    );
    await tester.pump(const Duration(milliseconds: 301));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pump();
    // The parse lands in a microtask after that frame: build it.
    await tester.pump();

    expect(
      find.textContaining('The heading "## Vocabularies" is read as lesson'),
      findsOneWidget,
    );
  });

  testWidgets('warns of a ## Vocabulary section and moves its words', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    Future<void> waitForParse() async {
      await tester.pump(const Duration(milliseconds: 301));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      await tester.pump();
      // The parse lands in a microtask after that frame: build it.
      await tester.pump();
    }

    await tester.pumpWidget(const MaterialApp(home: YamlImportView()));
    await tester.enterText(find.byType(TextField).last, '''
---
vocabulary:
---
# Lesson 8

## Vocabulary

- 학교 — school
''');
    await waitForParse();

    expect(
      find.textContaining('## Vocabulary section will be removed'),
      findsOneWidget,
    );
    expect(
      find.textContaining('1 word in it is not in the frontmatter'),
      findsOneWidget,
    );
    expect(find.text('Move with AI'), findsNothing);

    await tester.tap(find.text('Move words to frontmatter'));
    await waitForParse();

    final text = tester
        .widgetList<TextField>(find.byType(TextField))
        .last
        .controller!
        .text;
    expect(text, contains('- target: 학교'));
    expect(text, isNot(contains('## Vocabulary')));
    expect(
      find.textContaining('## Vocabulary section will be removed'),
      findsNothing,
    );
  });

  testWidgets('prefills the lesson name and YAML when adding to a lesson', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: YamlImportView(
          initialLessonName: 'Unit 2::Lesson 1',
          initialYaml:
              'vocabulary:\n  nouns:\n    - ko: "새"\n      en: "new"\n',
        ),
      ),
    );
    await tester.pumpAndSettle();

    final fields = tester
        .widgetList<TextField>(find.byType(TextField))
        .map((field) => field.controller?.text)
        .toList();
    expect(fields, contains('Unit 2::Lesson 1'));
    expect(
      fields.any((text) => text?.contains('vocabulary:') ?? false),
      isTrue,
    );
  });

  testWidgets('previews prefilled YAML on open when asked to', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: YamlImportView(
          initialLessonName: 'Lesson 1',
          initialYaml:
              'vocabulary:\n  nouns:\n    - ko: "배"\n      en: "pear"\n',
          previewInitialYaml: true,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 301));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pump();
    // The parse lands in a microtask after that frame: build it.
    await tester.pump();

    final importButton = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Import Markdown'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(importButton.onPressed, isNotNull);
    expect(
      find.descendant(of: find.byType(Card), matching: find.text('pear')),
      findsOneWidget,
    );
  });

  testWidgets('vocabulary only: no Markdown, files or other lesson', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: YamlImportView(
          initialLessonName: 'Lesson 1',
          vocabularyOnly: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Add Vocabulary'), findsWidgets);
    expect(find.text('Files'), findsNothing);
    expect(find.text('Folder'), findsNothing);
    final nameField = tester.widget<TextField>(find.byType(TextField).first);
    expect(nameField.readOnly, isTrue);

    Future<void> enter(String text) async {
      await tester.enterText(find.byType(TextField).last, text);
      await tester.pump(const Duration(milliseconds: 301));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      await tester.pump();
      // The parse lands in a microtask after that frame: build it.
      await tester.pump();
    }

    FilledButton addButton() => tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Add Vocabulary').last,
        matching: find.byType(FilledButton),
      ),
    );

    const yaml = 'vocabulary:\n  nouns:\n    - ko: 배\n      en: pear\n';
    await enter('---\n$yaml---\n# New lesson text\n');
    expect(find.textContaining('Markdown'), findsWidgets);
    expect(
      find.textContaining('it would replace the lesson\'s text'),
      findsOneWidget,
    );
    expect(addButton().onPressed, isNull);

    await enter(yaml);
    expect(addButton().onPressed, isNotNull);
  });

  testWidgets('explains that an existing lesson name adds to that lesson', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MaterialApp(home: YamlImportView()));
    await tester.pumpAndSettle();

    expect(find.textContaining('existing lesson'), findsOneWidget);
  });

  testWidgets('does not force the editor line height (CJK clipping)', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MaterialApp(home: YamlImportView()));
    await tester.pumpAndSettle();

    final markdownInput = tester
        .widgetList<TextField>(find.byType(TextField))
        .last;
    expect(markdownInput.strutStyle?.forceStrutHeight, isNot(true));
  });

  testWidgets('keeps desktop YAML content not overlapping top border', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: YamlImportView(initialYaml: 'target: zh-TW\nvocabulary:\n'),
      ),
    );
    await tester.pumpAndSettle();

    final border = find
        .byWidgetPredicate(
          (widget) =>
              widget is InputDecorator &&
              widget.decoration.border is OutlineInputBorder,
        )
        .last;
    final fieldTop = tester.getTopLeft(border).dy;
    final editable = tester
        .state<EditableTextState>(find.byType(EditableText).last)
        .renderEditable;
    final caretTop = editable
        .localToGlobal(
          editable.getLocalRectForCaret(const TextPosition(offset: 0)).topLeft,
        )
        .dy;
    expect(caretTop, greaterThanOrEqualTo(fieldTop));
  });

  group('leaving with text not imported (#280)', () {
    Future<void> openPushed(WidgetTester tester, YamlImportView view) async {
      await tester.binding.setSurfaceSize(const Size(1200, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () =>
                    Navigator.of(context)
                        .push(MaterialPageRoute<void>(builder: (_) => view)),
                child: const Text('Open import'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open import'));
      await tester.pumpAndSettle();
    }

    /// Waits out transitions with the clock, not pumpAndSettle: a parse of
    /// typed text may be showing its progress.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    Future<void> pressBack(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      await settle(tester);
    }

    testWidgets('back with nothing typed leaves without asking', (
      tester,
    ) async {
      await openPushed(tester, const YamlImportView());

      await pressBack(tester);

      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byType(YamlImportView), findsNothing);
    });

    testWidgets('back with typed text asks; Keep editing keeps it', (
      tester,
    ) async {
      await openPushed(tester, const YamlImportView());
      await tester.enterText(find.byType(TextField).last, '# Typed lesson');
      await tester.pump();

      await pressBack(tester);
      expect(find.text('Discard changes?'), findsOneWidget);
      expect(
        find.text('The text you typed or pasted hasn\'t been imported.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Keep editing'));
      await settle(tester);

      expect(find.byType(YamlImportView), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField).last).controller?.text,
        '# Typed lesson',
      );
    });

    testWidgets('Discard leaves', (tester) async {
      await openPushed(tester, const YamlImportView());
      await tester.enterText(find.byType(TextField).last, '# Typed lesson');
      await tester.pump();

      await tester.tap(find.byType(BackButton));
      await settle(tester);
      await tester.tap(find.text('Discard'));
      await settle(tester);

      expect(find.byType(YamlImportView), findsNothing);
      expect(find.text('Open import'), findsOneWidget);
    });

    testWidgets('prefilled text left as it was leaves without asking', (
      tester,
    ) async {
      await openPushed(
        tester,
        const YamlImportView(
          initialLessonName: 'Lesson 1',
          initialYaml:
              'vocabulary:\n  nouns:\n    - ko: "새"\n      en: "new"\n',
          vocabularyOnly: true,
        ),
      );

      await pressBack(tester);

      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byType(YamlImportView), findsNothing);
    });
  });
}

/// Picks [tag] (or `other`) in the Language field.
Future<void> pickLanguage(WidgetTester tester, String tag) async {
  await tester.tap(find.byKey(const ValueKey('import-language')));
  await tester.pumpAndSettle();
  final item = find.byKey(ValueKey('import-language-$tag'));
  await tester.ensureVisible(item);
  await tester.pumpAndSettle();
  await tester.tap(item);
  // Not settled: picked files are being read again, with their progress.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// The app showing the lessons of [shown], a language key.
class _ShownLanguage extends AppProvider {
  _ShownLanguage(this.shown);

  final String? shown;
  List<String> learned = const [];

  @override
  String? get activeLanguage => shown;

  @override
  List<String> get languages => learned;
}

/// Picks [files], texts by name, and keeps the [extensions] asked for.
class _FakePicker extends FilePickerPlatform {
  _FakePicker([this.files = const {}]);

  final Map<String, String> files;
  List<String>? extensions;

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    extensions = allowedExtensions;
    return [
      for (final MapEntry(key: name, value: text) in files.entries)
        _PickedFile(name, text),
    ];
  }
}

final class _PickedFile extends PlatformFile {
  _PickedFile(this.name, this.text);

  @override
  final String name;
  final String text;

  @override
  Uri get uri => Uri.parse('content://picked/$name');

  @override
  Future<Uint8List> readAsBytes() async => utf8.encode(text);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

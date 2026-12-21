import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';
import 'package:lingua_srs/views/yaml_import_view.dart';
import 'package:lingua_srs/widgets/markdown/markdown_text_field.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/library_files.dart';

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
      await tester.binding.setSurfaceSize(const Size(600, 800));
      YamlImportView.debugSupportsFolderImport = false;
      addTearDown(() {
        YamlImportView.debugSupportsFolderImport = null;
        tester.binding.setSurfaceSize(null);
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

    testWidgets('is named under the editor while Mandarin is shown', (
      tester,
    ) async {
      await open(tester, 'zh-tw');

      expect(hint, findsOneWidget);
      expect(
        tester.widget<Text>(hint).data,
        'Or pick a Pleco flashcard export (.xml) with the file button above.',
      );
      expect(tooltip, findsOneWidget);
    });

    testWidgets('is only in the tooltip for another language, or none', (
      tester,
    ) async {
      for (final shown in ['ko', null]) {
        await open(tester, shown);

        expect(hint, findsNothing, reason: '$shown');
        expect(tooltip, findsOneWidget, reason: '$shown');
      }
    });

    testWidgets('is not offered when adding vocabulary to a lesson', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: YamlImportView(vocabularyOnly: true)),
      );
      await tester.pumpAndSettle();

      expect(hint, findsNothing);
    });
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
    final parsedHint = YamlParserService.parseLessonYaml(hint);
    expect(parsedHint.wordsFromSection, isTrue);
    expect(parsedHint.lesson.title, 'Lesson 1');
    expect(parsedHint.lesson.targetLanguage, 'ko');
    expect(
      parsedHint.lesson.vocabularies.map((v) => '${v.pos}|${v.targetWord}'),
      ['nouns|학교', 'nouns|학생', 'verbs|가다'],
    );
    final school = parsedHint.lesson.vocabularies.first;
    expect(school.notes, 'Optional notes about the word.');
    expect(parsedHint.lesson.vocabularies[1].hanja, '學生');
    expect(parsedHint.sentences, hasLength(2));
    expect(
      parsedHint.sentences.first.notes,
      'Optional notes about the sentence.',
    );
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
      find.descendant(
        of: find.byKey(const ValueKey('preview-languages')),
        matching: find.text('ES'),
      ),
      findsOneWidget,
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
      find.descendant(of: find.byType(ListTile), matching: find.text('pear')),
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

/// The app showing the lessons of [shown], a language key.
class _ShownLanguage extends AppProvider {
  _ShownLanguage(this.shown);

  final String? shown;

  @override
  String? get activeLanguage => shown;
}

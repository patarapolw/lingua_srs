import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/views/yaml_import_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/library_files.dart';

/// Importing from the import screen: what it asks once the lessons are in.
void main() {
  keepLibraryInPreferences();

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory storageDirectory;

  setUp(() {
    storageDirectory = Directory.systemTemp.createTempSync(
      'lingua_srs_yaml_import_test_',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
          if (call.method == 'getApplicationSupportDirectory') {
            return storageDirectory.path;
          }
          throw MissingPluginException('Unexpected method: ${call.method}');
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    if (storageDirectory.existsSync()) {
      await storageDirectory.delete(recursive: true);
    }
  });

  /// A Japanese lesson with 食べる meaning [meaning].
  String lesson(String title, String meaning) =>
      '---\ntarget: ja\nmeaning: en\nvocabulary:\n  verbs:\n'
      '    - target: 食べる\n      reading: たべる\n'
      '      meaning: $meaning\n---\n# $title\n';

  /// The import screen over a screen that opened it, with 食べる "to eat"
  /// saved, and 食べる "eat; consume" typed in to import.
  Future<AppProvider> openWithDuplicate(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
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
    await tester.runAsync(() => provider.importYaml(lesson('Food', 'to eat')));

    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const YamlImportView(),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).last,
      lesson('More food', 'eat; consume'),
    );
    await tester.pump(const Duration(milliseconds: 301));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pump();
    await tester.pump();
    return provider;
  }

  Future<void> waitUntil(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 100 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(done(), isTrue, reason: 'never happened');
  }

  bool asking() => find.text('Duplicate words').evaluate().isNotEmpty;

  bool closed() => find.byType(YamlImportView).evaluate().isEmpty;

  group('duplicate words, asked before importing (#501)', () {
    testWidgets('asks before saving anything; one tap imports and merges, '
        'keeping the saved word', (tester) async {
      final provider = await openWithDuplicate(tester);
      final savedId = provider.lessons.single.vocabularies.single.id;

      await tester.tap(find.text('Import Markdown'));
      await waitUntil(tester, asking);
      expect(find.text('食べる (たべる) — eat; consume'), findsOneWidget);
      expect(provider.lessons, hasLength(1), reason: 'nothing saved yet');

      await tester.tap(find.text('Import and merge (1)'));
      await waitUntil(tester, closed);
      await tester.pumpAndSettle();

      expect(provider.lessons, hasLength(2));
      final [food, more] = [
        for (final lesson in provider.lessons) lesson.vocabularies.single,
      ];
      expect(food.id, savedId);
      expect(more.id, savedId);
      expect(more.translation, 'eat; consume'); // each keeps its wording
      expect(provider.mergeHistory.single.source, 'import');
      expect(find.textContaining('Merged 1 word'), findsOneWidget);
    });

    testWidgets('Back imports nothing and stays on the screen', (tester) async {
      final provider = await openWithDuplicate(tester);

      await tester.tap(find.text('Import Markdown'));
      await waitUntil(tester, asking);
      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();

      expect(find.byType(YamlImportView), findsOneWidget);
      expect(provider.lessons, hasLength(1));
      // The import can be pressed again.
      final import = tester.widget<FilledButton>(
        find.ancestor(
          of: find.text('Import Markdown'),
          matching: find.byType(FilledButton),
        ),
      );
      expect(import.onPressed, isNotNull);
    });

    testWidgets('a pair unticked is imported as a word of its own', (
      tester,
    ) async {
      final provider = await openWithDuplicate(tester);

      await tester.tap(find.text('Import Markdown'));
      await waitUntil(tester, asking);
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Import'));
      await waitUntil(tester, closed);
      await tester.pumpAndSettle();

      expect(provider.lessons, hasLength(2));
      final [food, more] = [
        for (final lesson in provider.lessons) lesson.vocabularies.single,
      ];
      expect(more.id, isNot(food.id));
      expect(provider.mergeHistory, isEmpty);
    });
  });

  // On a phone, the words are on a tab of their own: Save first shows the
  // words not looked at yet, and imports them on a second tap.
  group('on a phone, Save shows unread words first', () {
    Future<AppProvider> openOnPhone(WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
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
      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: provider,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const YamlImportView(),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return provider;
    }

    Future<void> type(
      WidgetTester tester,
      String text, {
      bool wait = true,
    }) async {
      await tester.enterText(find.byType(TextField).last, text);
      if (!wait) return;
      await tester.pump(const Duration(milliseconds: 301));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      await tester.pump();
      await tester.pump();
    }

    int tab(WidgetTester tester) =>
        tester.widget<TabBar>(find.byType(TabBar)).controller!.index;

    Future<void> showTab(WidgetTester tester, String name) async {
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
    }

    const hint = 'Check the words, then tap Save again to import.';

    testWidgets('the first Save opens Words; the second imports', (
      tester,
    ) async {
      final provider = await openOnPhone(tester);
      await type(tester, lesson('Food', 'to eat'));
      expect(tab(tester), 0);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(tab(tester), 1, reason: 'the words are shown');
      expect(find.text(hint), findsOneWidget);
      expect(find.text('Food'), findsOneWidget);
      expect(provider.lessons, isEmpty, reason: 'nothing imported yet');

      await tester.tap(find.text('Save'));
      await waitUntil(tester, closed);
      await tester.pumpAndSettle();
      expect(provider.lessons.single.displayTitle, 'Food');
    });

    testWidgets('words already looked at import on the first Save', (
      tester,
    ) async {
      final provider = await openOnPhone(tester);
      await type(tester, lesson('Food', 'to eat'));
      await showTab(tester, 'Words');
      await showTab(tester, 'Editor');

      await tester.tap(find.text('Save'));
      await waitUntil(tester, closed);
      await tester.pumpAndSettle();
      expect(find.text(hint), findsNothing);
      expect(provider.lessons.single.displayTitle, 'Food');
    });

    testWidgets('an edit since they were looked at is shown first again', (
      tester,
    ) async {
      final provider = await openOnPhone(tester);
      await type(tester, lesson('Food', 'to eat'));
      await showTab(tester, 'Words');
      await showTab(tester, 'Editor');
      // Save before the edit is parsed: it is parsed first, then shown.
      await type(tester, lesson('More food', 'to eat'), wait: false);

      await tester.tap(find.text('Save'));
      await waitUntil(tester, () => tab(tester) == 1);
      await tester.pumpAndSettle();
      expect(find.text('More food'), findsOneWidget);
      expect(find.text(hint), findsOneWidget);
      expect(provider.lessons, isEmpty);
    });

    testWidgets('text that no longer parses shows its error on Words', (
      tester,
    ) async {
      final provider = await openOnPhone(tester);
      await type(tester, lesson('Food', 'to eat'));
      await showTab(tester, 'Words');
      await showTab(tester, 'Editor');
      // An example without its **emphasis**, saved before it is parsed.
      await type(
        tester,
        '---\ntarget: ja\nvocabulary:\n  nouns:\n    - target: 水\n'
        '      meaning: water\n      examples:\n'
        '        - target: 水をください。\n          meaning: Water, please.\n'
        '---\n# Broken\n',
        wait: false,
      );

      await tester.tap(find.text('Save'));
      await waitUntil(tester, () => tab(tester) == 1);
      await tester.pumpAndSettle();
      expect(find.textContaining('Parse Error'), findsOneWidget);
      expect(find.text(hint), findsNothing, reason: 'nothing to import');
      expect(provider.lessons, isEmpty);
    });
  });
}

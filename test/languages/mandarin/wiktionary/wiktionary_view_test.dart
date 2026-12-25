import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_store.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/views/yaml_import_view.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/app_harness.dart';
import '../../../support/wiktionary_sample.dart';

/// What is Wiktionary's own; the tag page itself is tested with JMdict and
/// krdict.
void main() {
  setUpAppHarness();
  tearDown(() => WiktionaryStore.of = WiktionaryStore.new);

  /// Lets the page's isolates finish.
  Future<void> work(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 200 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(done(), isTrue, reason: 'never finished');
    await tester.pumpAndSettle();
  }

  bool shows(Finder finder) => finder.evaluate().isNotEmpty;
  final version = find.byKey(const ValueKey('wiktionary-version'));
  final create = find.byKey(const ValueKey('wiktionary-create'));
  Finder tag(String code) => find.byKey(ValueKey('wiktionary-tag-$code'));

  Future<AppProvider> openPage(
    WidgetTester tester,
    Size size,
    String language,
  ) async {
    final provider = await loadedProvider(tester);
    await seed(tester, provider, 'Mine', 'nouns', '水', 'w', language: language);
    await pumpWith(tester, provider, const YamlImportView());
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import from'));
    await tester.pumpAndSettle();
    // By its start: in the tests' wide font, the menu is wider than a phone.
    await tester.tapAt(
      tester.getTopLeft(find.text('Wiktionary')) + const Offset(4, 4),
    );
    await tester.pump();
    return provider;
  }

  Future<void> pick(WidgetTester tester, String code) async {
    await tester.scrollUntilVisible(
      tag(code),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(tag(code));
    await tester.pumpAndSettle();
    await tester.tap(tag(code));
    await tester.pumpAndSettle();
  }

  for (final (language, region, words) in const [
    ('zh-CN', 'Mainland', ['苹果', '垃圾']),
    ('zh-TW', 'Taiwan', ['蘋果', '垃圾']),
  ]) {
    testWidgets('$language: downloads once, then makes lessons in its '
        'characters', (tester) async {
      final store = MemoryWiktionaryStore();
      WiktionaryStore.of = (_) => store;
      final provider = await openPage(tester, const Size(1440, 900), language);
      await work(tester, () => shows(find.textContaining('MB)')));
      // The licence asks for its authors and a link.
      expect(find.text('English Wiktionary'), findsOneWidget);
      expect(find.text('CC BY-SA 4.0'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('wiktionary-download')));
      await work(tester, () => shows(version));
      expect(store.kept, isNotNull);
      // No tag is ticked to start with: few words have a level.
      expect(find.text('Pick tags to find words.'), findsOneWidget);
      await pick(tester, 'partOfSpeech:noun');
      expect(find.text('23 words, 1 lesson'), findsOneWidget);
      await pick(tester, 'example:any');
      expect(find.text('2 words, 1 lesson'), findsOneWidget);
      await tester.tap(create);
      await work(tester, () => shows(find.text('Check all')));
      await tester.tap(find.text('Check all'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import 1 Lessons'));
      await work(tester, () => provider.lessonsIn(language).length == 2);
      final made = provider.lessonsIn(language).last;
      expect(made.folderPath, [
        'Wiktionary Mandarin Chinese ($region)',
        'with an example sentence + noun',
      ]);
      expect([for (final word in made.vocabularies) word.targetWord], words);
    });
  }

  testWidgets('fits every size, and large text', (tester) async {
    final store = MemoryWiktionaryStore(kept: wiktionarySampleFile());
    WiktionaryStore.of = (_) => store;
    for (final (size, scale) in const [
      (Size(360, 640), 1.0),
      (Size(360, 640), 1.3),
      (Size(750, 832), 1.0),
      (Size(832, 750), 1.0),
      (Size(1440, 900), 1.0),
    ]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await openPage(tester, size, 'zh-CN');
      await work(tester, () => shows(version));
      await pick(tester, 'usage:chengyu');
      final reason = '$size at $scale';
      expect(tester.takeException(), isNull, reason: reason);
      for (final label in tester.renderObjectList<RenderParagraph>(
        find.descendant(
          of: find.byType(FilterChip),
          matching: find.byType(RichText),
        ),
      )) {
        expect(label.didExceedMaxLines, isFalse, reason: reason);
        expect(label.size.width, lessThanOrEqualTo(size.width), reason: reason);
      }
      final button = tester.getRect(create);
      expect(button.right, lessThanOrEqualTo(size.width), reason: reason);
      expect(button.bottom, lessThanOrEqualTo(size.height), reason: reason);
      await tester.pumpWidget(const SizedBox());
    }
  });
}

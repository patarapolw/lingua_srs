import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/korean/krdict/krdict_data.dart';
import 'package:lingua_srs/languages/korean/krdict/krdict_store.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/views/yaml_import_view.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/app_harness.dart';
import '../../../support/krdict_sample.dart';

void main() {
  setUpAppHarness();
  tearDown(() => KrdictStore.instance = KrdictStore());

  /// Lets reading in another isolate end, and what follows show.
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
  final version = find.byKey(const ValueKey('krdict-version'));
  final downloadButton = find.byKey(const ValueKey('krdict-download'));
  Finder tag(String code) => find.byKey(ValueKey('krdict-tag-$code'));
  final create = find.byKey(const ValueKey('krdict-create'));

  Future<AppProvider> openPage(WidgetTester tester, Size size) async {
    final provider = await loadedProvider(tester);
    await seed(tester, provider, 'Mine', 'nouns', '물', 'water', language: 'ko');
    await pumpWith(tester, provider, const YamlImportView());
    // After pumpWith, which sets a size of its own.
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import from'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Korean Basic Dictionary'));
    await tester.pump();
    return provider;
  }

  Future<void> pick(WidgetTester tester, String code) async {
    // From the top: the search below only goes down.
    tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .jumpTo(0);
    await tester.pumpAndSettle();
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

  testWidgets('downloads once, then makes lessons to preview and import', (
    tester,
  ) async {
    final store = MemoryKrdictStore();
    KrdictStore.instance = store;
    final provider = await openPage(tester, const Size(1440, 900));
    await work(tester, () => shows(find.textContaining('MB)')));
    expect(
      find.textContaining('National Institute of Korean Language'),
      findsOneWidget,
    );
    // The names of its tags are not krdict's.
    expect(find.textContaining('were translated by AI'), findsOneWidget);
    await tester.tap(downloadButton);
    await work(tester, () => shows(version));
    expect(store.kept, isNotNull);
    expect(
      find.text('11 words, version 2026-12-19. On this device.'),
      findsOneWidget,
    );

    // Beginner words are ticked to start with.
    expect(tester.widget<FilterChip>(tag(KrdictTag.beginner)).selected, isTrue);
    expect(find.text('7 words, 1 lesson'), findsOneWidget);
    await pick(tester, 'meaning:식생활');
    expect(find.text('1 word, 1 lesson'), findsOneWidget);
    await pick(tester, KrdictTag.beginner);
    expect(find.text('2 words, 1 lesson'), findsOneWidget);
    await tester.tap(create);
    await work(tester, () => shows(find.text('Check all')));

    // Nothing is saved before the person says so.
    expect(provider.lessonsIn('ko'), hasLength(1));
    await tester.tap(find.text('Check all'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import 1 Lessons'));
    await work(tester, () => provider.lessonsIn('ko').length == 2);
    final made = provider.lessonsIn('ko').last;
    expect(made.folderPath, [
      'Korean Basic Dictionary',
      'food and drink (식생활)',
    ]);
    expect(
      [for (final word in made.vocabularies) word.targetWord],
      ['음식', '갈비탕'],
    );
    expect(made.vocabularies.first.hanja, '飮食');
  });

  testWidgets('says to untick beginner when no word is a beginner\'s, and '
      'finds idioms', (tester) async {
    KrdictStore.instance = MemoryKrdictStore(kept: krdictSampleFile());
    await openPage(tester, const Size(1440, 900));
    await work(tester, () => shows(version));
    await pick(tester, 'unit:관용구');
    expect(
      find.text('No beginner words here. Untick beginner to see one.'),
      findsOneWidget,
    );
    expect(tester.widget<FilledButton>(create).onPressed, isNull);
    await pick(tester, KrdictTag.beginner);
    expect(find.text('1 word, 1 lesson'), findsOneWidget);
  });

  testWidgets('tags can be searched in English or Korean', (tester) async {
    KrdictStore.instance = MemoryKrdictStore(kept: krdictSampleFile());
    await openPage(tester, const Size(1440, 900));
    await work(tester, () => shows(version));
    final search = find.byKey(const ValueKey('krdict-search'));
    await tester.enterText(search, '음식');
    await tester.pump();
    expect(tag('meaning:식생활 > 음식'), findsOneWidget);
    expect(tag('topic:음식 주문하기'), findsOneWidget);
    expect(tag('meaning:자연'), findsNothing);
    await tester.enterText(search, 'weather');
    await tester.pump();
    expect(tag('meaning:자연 > 기상 및 기후'), findsOneWidget);
    expect(tag('topic:날씨와 계절'), findsOneWidget);
  });

  testWidgets('a later visit opens the kept dictionary with no network', (
    tester,
  ) async {
    KrdictStore.instance = MemoryKrdictStore(
      kept: krdictSampleFile(),
      offline: true,
    );
    await openPage(tester, const Size(360, 640));
    await work(tester, () => shows(version));
    expect(downloadButton, findsNothing);
    await tester.tap(find.text('Update'));
    await work(tester, () => shows(find.byKey(const ValueKey('krdict-error'))));
    expect(version, findsOneWidget);
  });

  testWidgets('fits every size, and large text', (tester) async {
    KrdictStore.instance = MemoryKrdictStore(kept: krdictSampleFile());
    for (final (size, scale) in const [
      (Size(360, 640), 1.0),
      (Size(360, 640), 1.3),
      (Size(750, 832), 1.0),
      (Size(832, 750), 1.0),
      (Size(1440, 900), 1.0),
    ]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await openPage(tester, size);
      await work(tester, () => shows(version));
      // The longest labels: a meaning with its group, a topic.
      await pick(tester, 'meaning:식생활 > 음식');
      await pick(tester, 'topic:음식 주문하기');
      final reason = '$size at $scale';
      expect(tester.takeException(), isNull, reason: reason);
      for (final label in tester.renderObjectList<RenderParagraph>(
        find.descendant(
          of: find.byType(FilterChip),
          matching: find.byType(RichText),
        ),
      )) {
        expect(
          label.didExceedMaxLines,
          isFalse,
          reason: '${label.text.toPlainText()} at $reason',
        );
        expect(
          label.size.width,
          lessThanOrEqualTo(size.width),
          reason: '${label.text.toPlainText()} at $reason',
        );
      }
      final button = tester.getRect(create);
      expect(button.right, lessThanOrEqualTo(size.width), reason: reason);
      expect(button.bottom, lessThanOrEqualTo(size.height), reason: reason);
      final search = find.byKey(const ValueKey('krdict-search'));
      if (shows(search)) {
        expect(tester.getSize(search).width, lessThanOrEqualTo(720));
      }
      await tester.pumpWidget(const SizedBox());
    }
  });
}

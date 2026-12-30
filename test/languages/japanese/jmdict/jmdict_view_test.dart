import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_data.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_store.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/views/yaml_import_view.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/app_harness.dart';
import '../../../support/jmdict_sample.dart';

void main() {
  setUpAppHarness();
  tearDown(() => JmdictStore.instance = JmdictStore());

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
  final version = find.byKey(const ValueKey('jmdict-version'));
  final downloadButton = find.byKey(const ValueKey('jmdict-download'));
  Finder tag(String code) => find.byKey(ValueKey('jmdict-tag-$code'));
  final create = find.byKey(const ValueKey('jmdict-create'));

  Future<AppProvider> openPage(WidgetTester tester, Size size) async {
    final provider = await loadedProvider(tester);
    await seed(tester, provider, 'Food', 'nouns', '水', 'water');
    await pumpWith(tester, provider, const YamlImportView());
    // After pumpWith, which sets a size of its own.
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpAndSettle();
    expect(MediaQuery.sizeOf(tester.element(find.byType(Scaffold))), size);
    await tester.tap(find.text('Import from'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('JMdict'));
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
    final store = MemoryJmdictStore();
    JmdictStore.instance = store;
    final provider = await openPage(tester, const Size(1440, 900));
    await work(tester, () => shows(find.textContaining('MB)')));
    await tester.tap(downloadButton);
    await work(tester, () => shows(version));
    expect(store.kept, isNotNull);

    // Common words are ticked to start with, and can be unticked.
    expect(tester.widget<FilterChip>(tag('common')).selected, isTrue);
    expect(find.text('3 words, 1 lesson'), findsOneWidget);
    await pick(tester, 'food');
    expect(find.text('1 word, 1 lesson'), findsOneWidget);
    await pick(tester, 'common');
    expect(find.text('3 words, 1 lesson'), findsOneWidget);
    await tester.tap(create);
    await work(tester, () => shows(find.text('Check all')));
    expect(find.textContaining('JMdict'), findsWidgets);

    // Nothing is saved before the person says so.
    expect(provider.lessonsIn('ja'), hasLength(1));
    await tester.tap(find.text('Check all'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import 1 Lessons'));
    await work(tester, () => provider.lessonsIn('ja').length == 2);
    final made = provider.lessonsIn('ja').last;
    expect(made.folderPath, ['JMdict', 'food, cooking']);
    expect(made.vocabularies, hasLength(3));
  });

  testWidgets('a later visit opens the kept dictionary with no network', (
    tester,
  ) async {
    JmdictStore.instance = MemoryJmdictStore(
      kept: jmdictSampleFile(),
      offline: true,
    );
    await openPage(tester, const Size(360, 640));
    await work(tester, () => shows(version));
    expect(tester.widget<FilterChip>(tag('common')).selected, isTrue);
    expect(downloadButton, findsNothing);
    expect(find.byKey(const ValueKey('jmdict-error')), findsNothing);

    // Updating fails, and keeps it.
    await tester.tap(find.text('Update'));
    await work(tester, () => shows(find.byKey(const ValueKey('jmdict-error'))));
    expect(version, findsOneWidget);

    await tester.tap(find.text('Remove'));
    await work(tester, () => shows(downloadButton));
  });

  testWidgets('Update takes a file of the same date made another way, once', (
    tester,
  ) async {
    // As with its words in a better order.
    final better = jmdictFile(jmdictSample.$2.reversed.toList());
    final store = MemoryJmdictStore(kept: jmdictSampleFile(), offered: better);
    JmdictStore.instance = store;
    await openPage(tester, const Size(360, 640));
    await work(tester, () => shows(version));

    await tester.tap(find.text('Update'));
    await work(tester, () => listEquals(store.kept, better));
    expect(find.text('JMdict is up to date.'), findsNothing);

    await tester.tap(find.text('Update'));
    await work(tester, () => shows(find.text('JMdict is up to date.')));
    expect(store.kept, better);
  });

  testWidgets('a damaged file can be downloaded again', (tester) async {
    JmdictStore.instance = MemoryJmdictStore(
      kept: jmdictSampleFile().sublist(0, 200),
    );
    await openPage(tester, const Size(360, 640));
    await work(tester, () => shows(find.textContaining('MB)')));
    expect(find.textContaining('can\'t be read'), findsOneWidget);
    await tester.tap(downloadButton);
    await work(tester, () => shows(version));
    expect(find.textContaining('can\'t be read'), findsNothing);
  });

  testWidgets('nouns can be picked, and lessons default to '
      '100 words', (tester) async {
    JmdictStore.instance = MemoryJmdictStore(kept: jmdictSampleFile());
    await openPage(tester, const Size(1440, 900));
    await work(tester, () => shows(version));
    expect(tag('any-verb'), findsOneWidget);
    expect(tag('vs'), findsOneWidget);
    await pick(tester, 'common');
    await pick(tester, 'n');
    expect(find.text('4 words, 1 lesson'), findsOneWidget);
    expect(find.text('100'), findsOneWidget);
  });

  testWidgets('a tag of another kind changes the counts, and back', (
    tester,
  ) async {
    JmdictStore.instance = MemoryJmdictStore(kept: jmdictSampleFile());
    await openPage(tester, const Size(1440, 900));
    await work(tester, () => shows(version));
    Finder counted(String code, int count) => find.descendant(
      of: tag(code),
      matching: find.textContaining(RegExp(' · $count\$')),
    );
    // Common words, ticked to start with, narrow the nouns down.
    expect(counted('n', 2), findsOneWidget);
    await pick(tester, 'common');
    expect(counted('n', 4), findsOneWidget);
    await pick(tester, 'food');
    expect(counted('n', 3), findsOneWidget);
    // Food and medicine are one kind: ticking food leaves medicine as it was.
    expect(counted('med', 1), findsOneWidget);
    await pick(tester, 'food');
    expect(counted('n', 4), findsOneWidget);
  });

  testWidgets('tags with over 50 lessons of words can\'t be created', (
    tester,
  ) async {
    JmdictStore.instance = MemoryJmdictStore(
      kept: jmdictFile([
        for (var i = 1; i <= 5001; i++)
          JmdictEntry(
            id: i,
            kanji: '語$i',
            kana: 'ご',
            rank: JmdictRank.unmarked,
            senses: [
              JmdictSense(
                tags: ['n', if (i <= 5000) 'food'],
                glosses: ['word $i'],
              ),
            ],
          ),
      ]),
    );
    await openPage(tester, const Size(360, 640));
    await work(tester, () => shows(version));
    await pick(tester, 'food');
    expect(find.text('5,000 words, 50 lessons'), findsOneWidget);
    await pick(tester, 'food');
    await pick(tester, 'n');
    expect(
      find.text('5,001 words. Add other kinds of tags to reduce them.'),
      findsOneWidget,
    );
    expect(find.textContaining(RegExp(r'\d lessons')), findsNothing);
    expect(tester.widget<FilledButton>(create).onPressed, isNull);
    // Narrowed by another kind of tag, they fit.
    await pick(tester, 'food');
    expect(find.text('5,000 words, 50 lessons'), findsOneWidget);
    expect(tester.widget<FilledButton>(create).onPressed, isNotNull);
  });

  testWidgets('says to untick common words when no word is common', (
    tester,
  ) async {
    JmdictStore.instance = MemoryJmdictStore(kept: jmdictSampleFile());
    await openPage(tester, const Size(360, 640));
    await work(tester, () => shows(version));
    // しんどい is the only Kansai word, and isn't marked common.
    await pick(tester, 'ksb');
    expect(
      find.text('No common words here. Untick common words to see one.'),
      findsOneWidget,
    );
    expect(tester.widget<FilledButton>(create).onPressed, isNull);
    await pick(tester, 'common');
    expect(find.text('1 word, 1 lesson'), findsOneWidget);
    // No word at all has these, common or not.
    await pick(tester, 'common');
    await pick(tester, 'food');
    expect(find.text('No word has all of these tags.'), findsOneWidget);
  });

  testWidgets('a ticked tag stays in sight during a search', (tester) async {
    JmdictStore.instance = MemoryJmdictStore(kept: jmdictSampleFile());
    await openPage(tester, const Size(360, 640));
    await work(tester, () => shows(version));
    await tester.enterText(find.byKey(const ValueKey('jmdict-search')), 'ksb');
    await tester.pump();
    await pick(tester, 'ksb');
    // The hint names common words, which have to be there to untick.
    expect(
      find.text('No common words here. Untick common words to see one.'),
      findsOneWidget,
    );
    await pick(tester, 'common');
    expect(find.text('1 word, 1 lesson'), findsOneWidget);
    expect(find.byKey(const ValueKey('jmdict-tag-food')), findsNothing);
    // Unticked, it stays, to be ticked again.
    expect(tag('common'), findsOneWidget);
    await pick(tester, 'common');
    expect(
      find.text('No common words here. Untick common words to see one.'),
      findsOneWidget,
    );
  });

  testWidgets('a tag unticked during a search stays until it is cleared', (
    tester,
  ) async {
    JmdictStore.instance = MemoryJmdictStore(kept: jmdictSampleFile());
    await openPage(tester, const Size(1440, 900));
    await work(tester, () => shows(version));
    Future<void> type(String text) async {
      // The search is at the top, out of the list once a tag is scrolled to.
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('jmdict-search')), text);
      await tester.pump();
    }

    await pick(tester, 'n');
    await type('food');
    await pick(tester, 'food');
    await pick(tester, 'n');
    expect(tag('n'), findsOneWidget);
    // A new search starts afresh: noun is unticked, and doesn't match it.
    await type('');
    await type('food');
    expect(tag('n'), findsNothing);
    expect(tag('food'), findsOneWidget);
  });

  testWidgets('words that need more room than the folder has make none', (
    tester,
  ) async {
    JmdictStore.instance = MemoryJmdictStore(
      kept: jmdictFile([
        for (var i = 1; i <= 101; i++)
          JmdictEntry(
            id: i,
            kanji: '語$i',
            kana: 'ご',
            rank: JmdictRank.unmarked,
            senses: [
              JmdictSense(tags: const ['food'], glosses: ['word $i']),
            ],
          ),
      ]),
    );
    final provider = await openPage(tester, const Size(360, 640));
    await tester.runAsync(() async {
      for (var i = 1; i <= 49; i++) {
        await provider.importYaml('''
target: ja
unit: 'JMdict::food, cooking'
title: Lesson $i
vocabulary:
  nouns:
    - target: 物$i
      meaning: thing $i
''');
      }
    });
    await work(tester, () => shows(version));
    await pick(tester, 'food');
    await tester.tap(create);
    await work(tester, () => shows(find.textContaining('room for 1 more')));
    expect(create, findsOneWidget);
  });

  testWidgets('a full folder of 50 lessons takes no more', (tester) async {
    JmdictStore.instance = MemoryJmdictStore(kept: jmdictSampleFile());
    final provider = await openPage(tester, const Size(360, 640));
    await tester.runAsync(() async {
      for (var i = 1; i <= 50; i++) {
        await provider.importYaml('''
target: ja
unit: 'JMdict::food, cooking'
title: Lesson $i
vocabulary:
  nouns:
    - target: 語$i
      meaning: word $i
''');
      }
    });
    await work(tester, () => shows(version));
    await pick(tester, 'common');
    await pick(tester, 'food');
    expect(find.textContaining('already have 50 lessons'), findsOneWidget);
    expect(tester.widget<FilledButton>(create).onPressed, isNull);
    // Another choice of tags is another folder.
    await pick(tester, 'common');
    expect(tester.widget<FilledButton>(create).onPressed, isNotNull);
  });

  testWidgets('says so when every word is already in a lesson', (tester) async {
    JmdictStore.instance = MemoryJmdictStore(kept: jmdictSampleFile());
    final provider = await openPage(tester, const Size(1440, 900));
    await seed(tester, provider, 'Mine', 'adjectives', 'しんどい', 'tired');
    await work(tester, () => shows(version));
    await pick(tester, 'common');
    await pick(tester, 'ksb');
    await tester.tap(create);
    await work(
      tester,
      () => shows(find.text('Your lessons already have all of these words.')),
    );
  });

  testWidgets('fits every size, and large text', (tester) async {
    JmdictStore.instance = MemoryJmdictStore(kept: jmdictSampleFile());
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
      await pick(tester, 'food');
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
      }
      final button = tester.getRect(create);
      expect(button.right, lessThanOrEqualTo(size.width), reason: reason);
      expect(button.bottom, lessThanOrEqualTo(size.height), reason: reason);
      final search = find.byKey(const ValueKey('jmdict-search'));
      if (shows(search)) {
        expect(tester.getSize(search).width, lessThanOrEqualTo(720));
      }
      await tester.pumpWidget(const SizedBox());
    }
  });
}

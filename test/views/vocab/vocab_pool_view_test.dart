import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/services/audio/tts_voice.dart';
import 'package:lingua_srs/views/ai/recent_ai_discussions_view.dart';
import 'package:lingua_srs/views/sentence_pool_view.dart';
import 'package:lingua_srs/views/vocab/vocab_edit_dialog.dart';
import 'package:lingua_srs/views/vocab/vocab_pool_view.dart';
import 'package:lingua_srs/widgets/adaptive_scaffold.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/library_files.dart';
import '../../support/secret_storage_mock.dart';

/// Lesson tabs must not touch real audio plugins.
class _FakeAudioService extends ChangeNotifier implements AudioService {
  @override
  TtsVoiceUsed? get lastVoice => null;
  @override
  bool get isPlaying => false;
  @override
  String? get currentlyPlayingKey => null;
  @override
  bool get usesOfflineTts => true;
  @override
  void prefetchAudios(List<String?> urls) {}
  @override
  String getTtsUrl(String text, {String? language}) => '';
  @override
  Future<void> stop() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(setUpSecretStorage);
  keepLibraryInPreferences();
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory storageDirectory;

  setUp(() {
    storageDirectory = Directory.systemTemp.createTempSync(
      'lingua_srs_vocab_pool_view_test_',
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

  Future<AppProvider> loadedProvider(WidgetTester tester) async {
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
    expect(
      provider.isLoading,
      isFalse,
      reason: 'provider never finished loading',
    );
    return provider;
  }

  /// Imports a lesson with the given words, each `(pos, ko, en)`.
  Future<void> importLesson(
    WidgetTester tester,
    AppProvider provider,
    String title,
    List<(String, String, String)> words,
  ) async {
    final byPos = <String, List<String>>{};
    for (final (pos, ko, en) in words) {
      byPos.putIfAbsent(pos, () => []).add('    - ko: $ko\n      en: $en');
    }
    final sections = [
      for (final e in byPos.entries) '  ${e.key}:\n${e.value.join('\n')}',
    ].join('\n');
    final yaml = '---\nvocabulary:\n$sections\n---\n# $title\n';
    await tester.runAsync(() => provider.importYaml(yaml));
  }

  Future<void> pumpWith(
    WidgetTester tester,
    AppProvider provider,
    Widget home, {
    Size size = const Size(1200, 2400),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppProvider>.value(value: provider),
          ChangeNotifierProvider<AudioService>(
            create: (_) => _FakeAudioService(),
          ),
        ],
        child: MaterialApp(home: home),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<AppProvider> seeded(WidgetTester tester) async {
    final provider = await loadedProvider(tester);
    await importLesson(tester, provider, 'Food', [
      ('verbs', '먹다', 'to eat'),
      ('verbs', '마시다', 'to drink'),
      ('nouns', '사과', 'apple'),
    ]);
    await importLesson(tester, provider, 'Travel', [
      ('verbs', '먹다', 'to eat'),
      ('nouns', '공항', 'airport'),
    ]);
    return provider;
  }

  group('VocabPoolView', () {
    testWidgets('Suspended lists words with a suspended card, latest first, '
        'and a chip unsuspends one', (tester) async {
      final provider = await seeded(tester);
      VocabItem word(String ko) => provider.lessons
          .expand((lesson) => lesson.vocabularies)
          .firstWhere((vocab) => vocab.targetWord == ko);
      await pumpWith(tester, provider, const VocabPoolView());
      expect(find.textContaining('Suspended ('), findsNothing);

      final apple = word('사과').cardTargetToNative;
      final airport = word('공항').cardTargetToNative;
      await tester.runAsync(() => provider.setCardSuspended(apple, true));
      await tester.runAsync(() => provider.setCardSuspended(airport, true));
      // 사과 was suspended first, whatever the clock says.
      apple.suspendedAt = airport.suspendedAt!.subtract(
        const Duration(minutes: 1),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Suspended (2)'));
      await tester.pumpAndSettle();
      expect(find.text('2 of 4 words'), findsOneWidget);
      expect(find.text('먹다'), findsNothing);
      expect(
        tester.getTopLeft(find.text('공항')).dy,
        lessThan(tester.getTopLeft(find.text('사과')).dy),
        reason: 'the latest suspended comes first',
      );

      await tester.tap(find.text('KO ➔ EN (Suspended)').first);
      await tester.pumpAndSettle();
      expect(airport.isSuspended, isFalse);
      expect(find.text('Suspended (1)'), findsOneWidget);
      expect(find.text('공항'), findsNothing);
      expect(find.text('사과'), findsOneWidget);
    });

    testWidgets('shows a message when there is no vocabulary', (tester) async {
      final provider = await loadedProvider(tester);
      await pumpWith(tester, provider, const VocabPoolView());

      expect(find.text('Vocab Pool'), findsOneWidget);
      expect(find.text('The Vocab Pool is currently empty.'), findsOneWidget);
      expect(find.text('0 words'), findsOneWidget);
    });

    testWidgets('lists each distinct word once, with its lessons', (
      tester,
    ) async {
      final provider = await seeded(tester);
      await pumpWith(tester, provider, const VocabPoolView());

      // 먹다 is in both lessons but is one word.
      expect(find.text('4 words'), findsOneWidget);
      expect(find.text('먹다'), findsOneWidget);
      expect(find.text('마시다'), findsOneWidget);
      expect(find.text('사과'), findsOneWidget);
      expect(find.text('공항'), findsOneWidget);
      expect(find.text('Food · Travel'), findsOneWidget);
      expect(find.text('Food'), findsNWidgets(2)); // 마시다, 사과
    });

    testWidgets('searches in Korean', (tester) async {
      final provider = await seeded(tester);
      await pumpWith(tester, provider, const VocabPoolView());

      await tester.enterText(find.byType(TextField), '사과');
      await tester.pump();

      // The search field also holds 사과, so look only inside the cards.
      expect(
        find.descendant(of: find.byType(Card), matching: find.text('사과')),
        findsOneWidget,
      );
      expect(find.text('먹다'), findsNothing);
      expect(find.text('1 of 4 words'), findsOneWidget);
    });

    testWidgets('searches in English', (tester) async {
      final provider = await seeded(tester);
      await pumpWith(tester, provider, const VocabPoolView());

      await tester.enterText(find.byType(TextField), 'airport');
      await tester.pump();

      expect(find.text('공항'), findsOneWidget);
      expect(find.text('먹다'), findsNothing);
      expect(find.text('1 of 4 words'), findsOneWidget);
    });

    testWidgets('says so when nothing matches, and clearing restores all', (
      tester,
    ) async {
      final provider = await seeded(tester);
      await pumpWith(tester, provider, const VocabPoolView());

      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pump();
      expect(find.text('No vocabulary matched your query.'), findsOneWidget);
      expect(find.text('0 of 4 words'), findsOneWidget);

      await tester.tap(find.byTooltip('Clear search'));
      await tester.pump();
      expect(find.text('No vocabulary matched your query.'), findsNothing);
      expect(find.text('4 words'), findsOneWidget);
    });

    testWidgets('filters by part of speech', (tester) async {
      final provider = await seeded(tester);
      await pumpWith(tester, provider, const VocabPoolView());

      await tester.tap(find.widgetWithText(FilterChip, 'verbs'));
      await tester.pump();
      expect(find.text('먹다'), findsOneWidget);
      expect(find.text('마시다'), findsOneWidget);
      expect(find.text('사과'), findsNothing);
      expect(find.text('2 of 4 words'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilterChip, 'All'));
      await tester.pump();
      expect(find.text('사과'), findsOneWidget);
      expect(find.text('4 words'), findsOneWidget);
    });

    testWidgets('shows underscores in a part of speech as spaces', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      await importLesson(tester, provider, 'Places', [
        ('proper_nouns', '서울', 'Seoul'),
      ]);
      await pumpWith(tester, provider, const VocabPoolView());

      expect(find.widgetWithText(FilterChip, 'proper nouns'), findsOneWidget);
      expect(find.text('proper_nouns'), findsNothing);
      expect(find.text('proper nouns'), findsNWidgets(2)); // chip and badge

      // Filtering still works on the stored spelling.
      await tester.tap(find.widgetWithText(FilterChip, 'proper nouns'));
      await tester.pump();
      expect(find.text('서울'), findsOneWidget);
    });

    testWidgets('lists the part of speech with the most words first', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      await importLesson(tester, provider, 'Mixed', [
        ('verbs', '먹다', 'to eat'),
        ('nouns', '사과', 'apple'),
        ('nouns', '공항', 'airport'),
        ('nouns', '학교', 'school'),
        ('proper_nouns', '서울', 'Seoul'),
        ('proper_nouns', '부산', 'Busan'),
      ]);
      await pumpWith(tester, provider, const VocabPoolView());

      double left(String label) =>
          tester.getTopLeft(find.widgetWithText(FilterChip, label)).dx;
      expect(left('All'), lessThan(left('nouns')));
      expect(left('nouns'), lessThan(left('proper nouns')));
      expect(left('proper nouns'), lessThan(left('verbs')));
    });

    group('swiping a word', () {
      final panelDelete = find.byIcon(Icons.delete_outline);

      Iterable<VocabItem> copiesOf(AppProvider provider, String word) =>
          provider.lessons
              .expand((lesson) => lesson.vocabularies)
              .where((vocab) => vocab.targetWord == word);

      Future<void> swipe(WidgetTester tester, String word) async {
        await tester.drag(find.text(word), const Offset(-600, 0));
        await tester.pumpAndSettle();
      }

      testWidgets('tiles stay as wide as the list, open or closed', (
        tester,
      ) async {
        final provider = await seeded(tester);
        await pumpWith(tester, provider, const VocabPoolView());
        final tile = find.ancestor(
          of: find.text('공항'),
          matching: find.byType(Card),
        );
        final list = tester.getSize(find.byType(ListView).last).width;

        // Only the list's 16px padding on each side is left over.
        expect(tester.getSize(tile).width, list - 32);
      });

      testWidgets('reveals only Delete, without asking', (tester) async {
        final provider = await seeded(tester);
        await pumpWith(tester, provider, const VocabPoolView());

        await swipe(tester, '공항');

        expect(panelDelete, findsOneWidget);
        expect(find.byIcon(Icons.restart_alt), findsNothing);
        expect(find.byType(AlertDialog), findsNothing);
      });

      testWidgets('Delete lists every lesson, and Cancel keeps the word', (
        tester,
      ) async {
        final provider = await seeded(tester);
        await pumpWith(tester, provider, const VocabPoolView());

        await swipe(tester, '먹다');
        await tester.tap(panelDelete);
        await tester.pumpAndSettle();

        expect(find.text('Delete "먹다"?'), findsOneWidget);
        expect(find.textContaining('• Food'), findsOneWidget);
        expect(find.textContaining('• Travel'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        expect(copiesOf(provider, '먹다'), hasLength(2));
        expect(find.text('4 words'), findsOneWidget);
      });

      testWidgets('confirming Delete removes the word from every lesson', (
        tester,
      ) async {
        final provider = await seeded(tester);
        await pumpWith(tester, provider, const VocabPoolView());

        await swipe(tester, '먹다');
        await tester.tap(panelDelete);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
        await tester.pumpAndSettle();

        expect(copiesOf(provider, '먹다'), isEmpty);
        expect(find.text('먹다'), findsNothing);
        expect(find.text('3 words'), findsOneWidget);
        expect(find.text('마시다'), findsOneWidget);
      });

      testWidgets('confirming Delete removes the sentences only the word '
          'used', (tester) async {
        final provider = await seeded(tester);
        final copies = copiesOf(provider, '먹다');
        final sentence = Sentence(
          targetText: '밥을 먹어요.',
          translationText: 'I eat rice.',
          lessonId: provider.lessons.first.id,
        );
        await tester.runAsync(() => provider.addSentenceToPool(sentence));
        for (final copy in copies) {
          copy.sentenceIds.add(sentence.id);
        }
        await pumpWith(tester, provider, const VocabPoolView());

        await swipe(tester, '먹다');
        await tester.tap(panelDelete);
        await tester.pumpAndSettle();
        expect(find.text('1 sentence used only by this word'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
        await tester.pumpAndSettle();

        expect(copiesOf(provider, '먹다'), isEmpty);
        expect(provider.sentences, isNot(contains(sentence)));
      });

      testWidgets('a single-lesson word says it leaves that lesson', (
        tester,
      ) async {
        final provider = await seeded(tester);
        await pumpWith(tester, provider, const VocabPoolView());

        await swipe(tester, '공항');
        await tester.tap(panelDelete);
        await tester.pumpAndSettle();

        expect(find.textContaining('removed from this lesson'), findsOneWidget);
        expect(find.textContaining('• Travel'), findsOneWidget);
      });
    });

    testWidgets('tapping a word opens its editor', (tester) async {
      final provider = await seeded(tester);
      await pumpWith(tester, provider, const VocabPoolView());

      await tester.tap(find.text('공항'));
      await tester.pumpAndSettle();

      expect(find.byType(VocabEditDialog), findsOneWidget);
    });
  });

  group('Sentence Pool swipe', () {
    final panelDelete = find.byIcon(Icons.delete_outline);

    Future<AppProvider> withSentences(WidgetTester tester) async {
      final provider = await seeded(tester);
      await tester.runAsync(() async {
        final apple = await provider.addSentenceToPool(
          Sentence(targetText: '사과를 먹어요', translationText: 'I eat an apple'),
        );
        await provider.addSentenceToPool(
          Sentence(
            targetText: '공항에 가요',
            translationText: 'I go to the airport',
          ),
        );
        final vocab = provider.lessons
            .expand((lesson) => lesson.vocabularies)
            .firstWhere((v) => v.targetWord == '사과');
        await provider.linkSentenceToVocab(vocab, apple.id);
      });
      await pumpWith(tester, provider, const SentencePoolView());
      return provider;
    }

    Future<void> swipe(WidgetTester tester, String text) async {
      await tester.drag(find.text(text), const Offset(-600, 0));
      await tester.pumpAndSettle();
    }

    testWidgets('says "1 vocab" for one word and "2 vocabs" for two', (
      tester,
    ) async {
      final provider = await withSentences(tester);
      expect(find.text('1 vocab'), findsOneWidget);
      expect(find.text('1 vocabs'), findsNothing);

      await tester.runAsync(() async {
        final apple = provider.sentences.firstWhere(
          (sentence) => sentence.targetText == '사과를 먹어요',
        );
        final airport = provider.lessons
            .expand((lesson) => lesson.vocabularies)
            .firstWhere((vocab) => vocab.targetWord == '공항');
        await provider.linkSentenceToVocab(airport, apple.id);
      });
      await tester.pumpAndSettle();

      expect(find.text('2 vocabs'), findsOneWidget);
    });

    testWidgets('reveals Delete without asking', (tester) async {
      await withSentences(tester);

      await swipe(tester, '사과를 먹어요');

      expect(panelDelete, findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('Delete asks first, and Cancel keeps the sentence', (
      tester,
    ) async {
      final provider = await withSentences(tester);

      await swipe(tester, '사과를 먹어요');
      await tester.tap(panelDelete);
      await tester.pumpAndSettle();
      expect(find.text('Delete this sentence?'), findsOneWidget);
      expect(
        find.textContaining('removed as an example from 1 word.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(provider.sentences, hasLength(2));
      expect(find.text('사과를 먹어요'), findsOneWidget);
      expect(panelDelete, findsNothing);
    });

    testWidgets('confirming deletes it from the pool and from its words', (
      tester,
    ) async {
      final provider = await withSentences(tester);

      await swipe(tester, '사과를 먹어요');
      await tester.tap(panelDelete);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(find.text('사과를 먹어요'), findsNothing);
      expect(find.text('공항에 가요'), findsOneWidget);
      expect(find.text('1 sentence'), findsOneWidget);
      expect(provider.sentences.map((s) => s.targetText), ['공항에 가요']);
      final apple = provider.lessons
          .expand((lesson) => lesson.vocabularies)
          .firstWhere((v) => v.targetWord == '사과');
      expect(apple.sentenceIds, isEmpty);
    });

    testWidgets('a sentence no word uses is deleted without a usage note', (
      tester,
    ) async {
      await withSentences(tester);

      await swipe(tester, '공항에 가요');
      await tester.tap(panelDelete);
      await tester.pumpAndSettle();

      expect(find.textContaining('removed as an example'), findsNothing);
      expect(find.textContaining('will be deleted.'), findsOneWidget);
    });
  });

  group('Desktop actions menu', () {
    Future<AppProvider> withSentence(WidgetTester tester) async {
      final provider = await seeded(tester);
      await tester.runAsync(
        () => provider.addSentenceToPool(
          Sentence(targetText: '사과를 먹어요', translationText: 'I eat an apple'),
        ),
      );
      return provider;
    }

    testWidgets('Vocab Pool tiles have a menu on a wide screen', (
      tester,
    ) async {
      final provider = await seeded(tester);
      await pumpWith(tester, provider, const VocabPoolView());

      expect(find.byTooltip('More'), findsNWidgets(4));
      await tester.tap(find.byTooltip('More').first);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Delete "'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('4 words'), findsOneWidget);
    });

    testWidgets('the Vocab Pool menu deletes after confirming', (tester) async {
      final provider = await seeded(tester);
      await pumpWith(tester, provider, const VocabPoolView());

      final card = find.ancestor(
        of: find.text('공항'),
        matching: find.byType(Card),
      );
      await tester.tap(
        find.descendant(of: card, matching: find.byTooltip('More')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(find.text('공항'), findsNothing);
      expect(find.text('3 words'), findsOneWidget);
    });

    testWidgets('Sentence Pool tiles have a menu that confirms first', (
      tester,
    ) async {
      final provider = await withSentence(tester);
      await pumpWith(tester, provider, const SentencePoolView());

      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete this sentence?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(find.text('사과를 먹어요'), findsNothing);
      expect(provider.sentences, isEmpty);
    });

    testWidgets('the menu is hidden on a narrow screen', (tester) async {
      final provider = await withSentence(tester);
      for (final home in [const VocabPoolView(), const SentencePoolView()]) {
        await pumpWith(tester, provider, home, size: const Size(420, 900));
        expect(find.byTooltip('More'), findsNothing);
      }
    });

    testWidgets('tapping a tile still opens it beside the menu', (
      tester,
    ) async {
      final provider = await seeded(tester);
      await pumpWith(tester, provider, const VocabPoolView());

      await tester.tap(find.text('공항'));
      await tester.pumpAndSettle();

      expect(find.byType(VocabEditDialog), findsOneWidget);
    });
  });

  group('Search box', () {
    String? hint(WidgetTester tester) =>
        tester.widget<TextField>(find.byType(TextField)).decoration?.hintText;

    testWidgets('has the whole width on a narrow screen', (tester) async {
      final provider = await seeded(tester);
      for (final home in [const VocabPoolView(), const SentencePoolView()]) {
        await pumpWith(tester, provider, home, size: const Size(360, 800));

        // Full width minus the 16 padding on each side, so no hint collapses.
        expect(tester.getSize(find.byType(TextField)).width, 360 - 32);
      }
    });

    testWidgets('Vocab Pool shows its count as a line under the box', (
      tester,
    ) async {
      final provider = await seeded(tester);
      await pumpWith(
        tester,
        provider,
        const VocabPoolView(),
        size: const Size(360, 800),
      );

      final caption = find.text('4 words');
      expect(find.byType(Chip), findsNothing);
      expect(caption, findsOneWidget);
      expect(
        tester.getTopLeft(caption).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.byType(TextField)).dy),
      );
      // The part-of-speech chips come after the caption, on their own line.
      expect(
        tester.getTopLeft(find.widgetWithText(FilterChip, 'All')).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(caption).dy),
      );

      await tester.enterText(find.byType(TextField), '사과');
      await tester.pump();
      expect(find.text('1 of 4 words'), findsOneWidget);
    });

    testWidgets('Vocab Pool says "1 word" for a single one', (tester) async {
      final provider = await loadedProvider(tester);
      await importLesson(tester, provider, 'One', [('nouns', '사과', 'apple')]);
      await pumpWith(
        tester,
        provider,
        const VocabPoolView(),
        size: const Size(360, 800),
      );

      expect(find.text('1 word'), findsOneWidget);
    });

    testWidgets('Sentence Pool shows its count as a line under the box', (
      tester,
    ) async {
      final provider = await seeded(tester);
      await tester.runAsync(() async {
        await provider.addSentenceToPool(
          Sentence(targetText: '사과를 먹어요', translationText: 'I eat an apple'),
        );
        await provider.addSentenceToPool(
          Sentence(
            targetText: '공항에 가요',
            translationText: 'I go to the airport',
          ),
        );
      });
      await pumpWith(
        tester,
        provider,
        const SentencePoolView(),
        size: const Size(360, 800),
      );

      expect(find.byType(Chip), findsNothing);
      expect(hint(tester), 'Search sentences');
      expect(find.text('2 sentences'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('2 sentences')).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.byType(TextField)).dy),
      );
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('2 sentences'),
        ),
        findsNothing,
      );
    });

    testWidgets('Sentence Pool says "1 sentence" for a single one', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      await tester.runAsync(
        () => provider.addSentenceToPool(
          Sentence(targetText: '사과를 먹어요', translationText: 'I eat an apple'),
        ),
      );
      await pumpWith(
        tester,
        provider,
        const SentencePoolView(),
        size: const Size(360, 800),
      );

      expect(find.text('1 sentence'), findsOneWidget);
    });

    testWidgets('shares the row with the count on a wide screen', (
      tester,
    ) async {
      final provider = await seeded(tester);
      for (final home in [const VocabPoolView(), const SentencePoolView()]) {
        await pumpWith(tester, provider, home);

        final field = find.byType(TextField);
        final chip = find.byType(Chip);
        expect(
          tester.getTopLeft(chip).dx,
          greaterThanOrEqualTo(tester.getTopRight(field).dx),
        );
        expect(
          tester.getCenter(chip).dy,
          closeTo(tester.getCenter(field).dy, 1),
        );
      }
    });

    testWidgets('hints say what is searched', (tester) async {
      final provider = await seeded(tester);
      await pumpWith(tester, provider, const VocabPoolView());
      expect(hint(tester), 'Search words or meanings');

      await pumpWith(tester, provider, const SentencePoolView());
      expect(hint(tester), 'Search sentences');
    });
  });

  group('Sentence Pool rows', () {
    testWidgets('have no edit button, but tapping one edits it', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      await tester.runAsync(
        () => provider.addSentenceToPool(
          Sentence(targetText: '사과를 먹어요', translationText: 'I eat an apple'),
        ),
      );
      await pumpWith(tester, provider, const SentencePoolView());

      expect(find.byTooltip('Edit Sentence'), findsNothing);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);

      await tester.tap(find.text('I eat an apple'));
      await tester.pumpAndSettle();

      expect(find.text('Edit Sentence'), findsOneWidget); // the dialog title
    });
  });

  group('Vocab Pool tab', () {
    testWidgets('is in the navigation rail on wide screens', (tester) async {
      final provider = await seeded(tester);
      await pumpWith(
        tester,
        provider,
        const AdaptiveScaffold(),
        size: const Size(1400, 900),
      );

      await tester.tap(find.text('Vocab Pool'));
      await tester.pumpAndSettle();

      expect(find.byType(VocabPoolView), findsOneWidget);
      expect(find.text('4 words'), findsOneWidget);
    });

    testWidgets('is in the bottom bar on narrow screens', (tester) async {
      final provider = await seeded(tester);
      await pumpWith(
        tester,
        provider,
        const AdaptiveScaffold(),
        size: const Size(420, 900),
      );

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Vocab'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(VocabPoolView), findsOneWidget);
      expect(find.text('4 words'), findsOneWidget);
    });

    testWidgets('swiping moves between all main tabs', (tester) async {
      final provider = await seeded(tester);
      await pumpWith(
        tester,
        provider,
        const AdaptiveScaffold(),
        size: const Size(420, 900),
      );

      await tester.dragFrom(const Offset(380, 450), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(find.byType(VocabPoolView), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        1,
      );

      await tester.dragFrom(const Offset(380, 450), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(find.byType(SentencePoolView), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );

      await tester.dragFrom(const Offset(380, 450), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(find.byType(RecentAiDiscussionsView), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        3,
      );
    });
  });
}

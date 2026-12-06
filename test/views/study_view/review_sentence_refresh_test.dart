import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/services/audio/tts_voice.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';
import 'package:lingua_srs/views/ai/ai_discussion_dialog.dart';
import 'package:lingua_srs/views/study_view.dart';
import 'package:lingua_srs/views/vocab/vocab_edit_dialog.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/library_files.dart';
import '../../support/secret_storage_mock.dart';

/// A study screen must not touch real audio plugins.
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
  final storageDirectory = Directory.systemTemp.createTempSync(
    'lingua_srs_review_sentence_refresh_test_',
  );
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(pathProviderChannel, (call) async {
        if (call.method == 'getApplicationSupportDirectory') {
          return storageDirectory.path;
        }
        throw MissingPluginException('Unexpected method: ${call.method}');
      });
  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    await storageDirectory.delete(recursive: true);
  });

  Future<AppProvider> newProvider() async {
    SharedPreferences.setMockInitialValues({
      'lingua_srs_windows_legacy_migration_complete': true,
      'lingua_srs_lessons': '[]',
      'lingua_srs_sentences': '[]',
    });
    final provider = AppProvider();
    addTearDown(provider.dispose);
    while (provider.isLoading) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    provider.lessons.clear();
    provider.sentences.clear();
    return provider;
  }

  Sentence poolSentence(AppProvider provider, String target) {
    final sentence = Sentence(targetText: target, translationText: target);
    provider.sentences.add(sentence);
    return sentence;
  }

  VocabItem vocabWith(List<Sentence> linked, {String word = 'apple'}) =>
      VocabItem(
        targetWord: word,
        translation: word,
        pos: 'nouns',
        sentenceIds: linked.map((s) => s.id).toList(),
      );

  StudyCardItem itemFor(VocabItem vocab, Sentence? sentence) => StudyCardItem(
    vocab: vocab,
    card: SrsCard(direction: CardDirection.targetToNative),
    lesson: Lesson(targetLanguage: 'ko', title: 'L'),
    sentence: sentence,
  );

  group('AppProvider.refreshSentenceForVocab', () {
    test('keeps the current sentence while it is still linked', () async {
      final provider = await newProvider();
      final a = poolSentence(provider, 'first');
      final b = poolSentence(provider, 'second');
      final vocab = vocabWith([a, b]);

      // Deselecting a sentence that is not on screen leaves the card alone.
      vocab.sentenceIds = [a.id];
      for (var i = 0; i < 20; i++) {
        expect(provider.refreshSentenceForVocab(vocab, a), same(a));
      }
    });

    test('swaps the current sentence out once it is deselected', () async {
      final provider = await newProvider();
      final a = poolSentence(provider, 'first');
      final b = poolSentence(provider, 'second');
      final vocab = vocabWith([a, b]);

      vocab.sentenceIds = [b.id];

      for (var i = 0; i < 20; i++) {
        expect(provider.refreshSentenceForVocab(vocab, a), same(b));
      }
    });

    test('never picks the deselected sentence among several left', () async {
      final provider = await newProvider();
      final a = poolSentence(provider, 'first');
      final b = poolSentence(provider, 'second');
      final c = poolSentence(provider, 'third');
      final vocab = vocabWith([a, b, c]);

      vocab.sentenceIds = [b.id, c.id];

      for (var i = 0; i < 50; i++) {
        final picked = provider.refreshSentenceForVocab(vocab, a);
        expect(picked, anyOf(same(b), same(c)));
      }
    });

    test('swaps the sentence out when it is gone from the pool', () async {
      final provider = await newProvider();
      final a = poolSentence(provider, 'first');
      final b = poolSentence(provider, 'second');
      final vocab = vocabWith([a, b]);

      provider.sentences.remove(a);

      for (var i = 0; i < 20; i++) {
        expect(provider.refreshSentenceForVocab(vocab, a), same(b));
      }
    });

    test('is null when nothing is linked or matches the word', () async {
      final provider = await newProvider();
      final a = poolSentence(provider, 'unrelated');
      final vocab = vocabWith([a]);

      vocab.sentenceIds = [];

      expect(provider.refreshSentenceForVocab(vocab, a), isNull);
    });

    test('falls back to a pool sentence containing the word', () async {
      final provider = await newProvider();
      final a = poolSentence(provider, 'unrelated');
      final fallback = poolSentence(provider, 'I ate an apple');
      final vocab = vocabWith([a]);

      vocab.sentenceIds = [];

      expect(provider.refreshSentenceForVocab(vocab, a), same(fallback));
    });

    test('shows a newly linked sentence on a card that had none', () async {
      final provider = await newProvider();
      final a = poolSentence(provider, 'unrelated');
      final vocab = vocabWith([]);

      vocab.sentenceIds = [a.id];

      expect(provider.refreshSentenceForVocab(vocab, null), same(a));
    });
  });

  group('AppProvider.nextSentenceForVocab', () {
    test('steps through the linked sentences and wraps around', () async {
      final provider = await newProvider();
      final a = poolSentence(provider, 'first');
      final b = poolSentence(provider, 'second');
      final c = poolSentence(provider, 'third');
      final vocab = vocabWith([a, b, c]);

      expect(provider.sentenceChoiceCountForVocab(vocab), 3);
      expect(provider.nextSentenceForVocab(vocab, a), same(b));
      expect(provider.nextSentenceForVocab(vocab, b), same(c));
      expect(provider.nextSentenceForVocab(vocab, c), same(a));
    });

    test('starts from the first when the card shows none', () async {
      final provider = await newProvider();
      final a = poolSentence(provider, 'first');
      final b = poolSentence(provider, 'second');
      final vocab = vocabWith([a, b]);

      expect(provider.nextSentenceForVocab(vocab, null), same(a));
    });

    test('starts from the first when the shown one is unlinked', () async {
      final provider = await newProvider();
      final a = poolSentence(provider, 'first');
      final b = poolSentence(provider, 'second');
      final c = poolSentence(provider, 'third');
      final vocab = vocabWith([a, b, c]);

      vocab.sentenceIds = [b.id, c.id];

      expect(provider.nextSentenceForVocab(vocab, a), same(b));
    });

    test('keeps the only sentence and is null with none', () async {
      final provider = await newProvider();
      final a = poolSentence(provider, 'first');
      final vocab = vocabWith([a]);

      expect(provider.sentenceChoiceCountForVocab(vocab), 1);
      expect(provider.nextSentenceForVocab(vocab, a), same(a));

      vocab.sentenceIds = [];
      expect(provider.sentenceChoiceCountForVocab(vocab), 0);
      expect(provider.nextSentenceForVocab(vocab, a), isNull);
    });

    test('steps through pool sentences containing the word', () async {
      final provider = await newProvider();
      final a = poolSentence(provider, 'an apple');
      final b = poolSentence(provider, 'two apples');
      poolSentence(provider, 'a pear');
      final vocab = vocabWith([]);

      expect(provider.sentenceChoiceCountForVocab(vocab), 2);
      expect(provider.nextSentenceForVocab(vocab, a), same(b));
      expect(provider.nextSentenceForVocab(vocab, b), same(a));
    });
  });

  group('refreshStaleSentences', () {
    test('replaces the deselected sentence from the current card', () async {
      final provider = await newProvider();
      final a = poolSentence(provider, 'first');
      final b = poolSentence(provider, 'second');
      final vocab = vocabWith([a, b]);
      final answered = itemFor(vocab, a);
      final current = itemFor(vocab, a);
      final requeued = itemFor(vocab, a);
      final queue = [answered, current, requeued];

      vocab.sentenceIds = [b.id];
      final changed = refreshStaleSentences(
        provider: provider,
        queue: queue,
        fromIndex: 1,
        vocab: vocab,
      );

      expect(changed, isTrue);
      expect(current.sentence, same(b));
      expect(requeued.sentence, same(b));
      // A card already answered keeps what was shown when it was answered.
      expect(answered.sentence, same(a));
    });

    test('leaves cards of other vocab alone', () async {
      final provider = await newProvider();
      final a = poolSentence(provider, 'first');
      final b = poolSentence(provider, 'second');
      final vocab = vocabWith([a, b]);
      final other = vocabWith([a, b], word: 'pear');
      final otherItem = itemFor(other, a);
      final current = itemFor(vocab, a);

      vocab.sentenceIds = [b.id];
      refreshStaleSentences(
        provider: provider,
        queue: [current, otherItem],
        fromIndex: 0,
        vocab: vocab,
      );

      expect(current.sentence, same(b));
      expect(otherItem.sentence, same(a));
    });

    test('changes nothing when the shown sentence is still linked', () async {
      final provider = await newProvider();
      final a = poolSentence(provider, 'first');
      final b = poolSentence(provider, 'second');
      final vocab = vocabWith([a, b]);
      final current = itemFor(vocab, a);

      vocab.sentenceIds = [a.id];
      final changed = refreshStaleSentences(
        provider: provider,
        queue: [current],
        fromIndex: 0,
        vocab: vocab,
      );

      expect(changed, isFalse);
      expect(current.sentence, same(a));
    });

    test('shows a newly linked sentence on cards that had none', () async {
      final provider = await newProvider();
      final a = poolSentence(provider, 'unrelated');
      final vocab = vocabWith([]);
      final answered = itemFor(vocab, null);
      final current = itemFor(vocab, null);
      final requeued = itemFor(vocab, null);

      vocab.sentenceIds = [a.id];
      final changed = refreshStaleSentences(
        provider: provider,
        queue: [answered, current, requeued],
        fromIndex: 1,
        vocab: vocab,
      );

      expect(changed, isTrue);
      expect(current.sentence, same(a));
      expect(requeued.sentence, same(a));
      expect(answered.sentence, isNull);
    });

    test('drops the sentence when none remain for the word', () async {
      final provider = await newProvider();
      final a = poolSentence(provider, 'unrelated');
      final vocab = vocabWith([a]);
      final current = itemFor(vocab, a);

      vocab.sentenceIds = [];
      final changed = refreshStaleSentences(
        provider: provider,
        queue: [current],
        fromIndex: 0,
        vocab: vocab,
      );

      expect(changed, isTrue);
      expect(current.sentence, isNull);
    });
  });

  group('Editing a card in review', () {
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
      expect(provider.isLoading, isFalse, reason: 'provider never loaded');
      return provider;
    }

    /// Save when it writes to storage.
    Future<void> saveAndWait(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      for (
        var i = 0;
        i < 50 && find.byType(VocabEditDialog).evaluate().isNotEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();
    }

    testWidgets('changing the sentence shows the word\'s other one', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      const yaml =
          '---\nvocabulary:\n  nouns:\n    - ko: 한라봉\n      en: hallabong\n'
          '      examples:\n'
          '        - ko: "**한라봉** 하나"\n          en: "One hallabong"\n'
          '        - ko: "**한라봉** 둘"\n          en: "Two hallabongs"\n'
          '---\n# Lesson\n';
      final lesson = (await tester.runAsync(() => provider.importYaml(yaml)))!;
      final vocab = lesson.vocabularies.single;
      final sentences = [
        for (final id in vocab.sentenceIds) provider.getSentenceById(id)!,
      ];
      expect(sentences, hasLength(2));

      tester.view.physicalSize = const Size(1200, 2400);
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
          child: MaterialApp(home: StudyView(lessonId: lesson.id)),
        ),
      );
      await tester.pump();
      await tester.pump();

      Finder changeButton() => find.byWidgetPredicate(
        (w) =>
            w is IconButton &&
            (w.tooltip?.startsWith('Change sentence') ?? false),
      );
      // On the front the button is centred on the sentence box's top-left
      // corner, and the box keeps the card's full width.
      expect(changeButton(), findsOneWidget);
      Rect boxRect() => tester.getRect(
        find
            .descendant(
              of: find.byKey(const ValueKey('sentence-box')),
              matching: find.byType(Container),
            )
            .first,
      );
      void expectOnCorner() {
        final button = tester.getRect(changeButton());
        final box = boxRect();
        expect(button.center.dy, closeTo(box.top, 1));
        expect(button.center.dx, closeTo(box.left, 1));
        // A full 48 px tap area, all of it hit-testable, even the part
        // outside the box.
        expect(button.size, const Size.square(48));
        for (final corner in [button.topLeft, button.bottomRight]) {
          final at = Offset.lerp(button.center, corner, 0.9)!;
          expect(
            tester
                .hitTestOnBinding(at)
                .path
                .any((e) => e.target == tester.renderObject(changeButton())),
            isTrue,
          );
        }
      }

      expectOnCorner();
      expect(
        boxRect().width,
        greaterThan(tester.getSize(find.byType(Card).first).width / 2),
      );

      await tester.tap(find.textContaining('Show Answer'));
      await tester.pumpAndSettle();

      Finder showing(Sentence s) =>
          find.textContaining(s.targetText, findRichText: true);
      final onScreen = sentences.singleWhere(
        (s) => showing(s).evaluate().isNotEmpty,
      );
      final other = sentences.singleWhere((s) => !identical(s, onScreen));

      expect(changeButton(), findsOneWidget);
      expectOnCorner();
      await tester.tap(changeButton());
      await tester.pumpAndSettle();

      expect(showing(onScreen), findsNothing);
      expect(showing(other), findsWidgets);
      // The word keeps both sentences.
      expect(vocab.sentenceIds, hasLength(2));

      // Changing again wraps back to the first.
      await tester.tap(changeButton());
      await tester.pumpAndSettle();
      expect(showing(onScreen), findsWidgets);
      expect(showing(other), findsNothing);
    });

    testWidgets('the sentence box is in the same place with one sentence', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      // Two words, each with a sentence on the front in the same direction:
      // one word with two sentences, one with a single sentence.
      const yaml =
          '---\nvocabulary:\n  nouns:\n'
          '    - ko: 사과\n      en: apple\n'
          '      examples:\n'
          '        - ko: "**사과** 하나"\n          en: "One apple"\n'
          '        - ko: "**사과** 둘"\n          en: "Two apples"\n'
          '    - ko: 배\n      en: pear\n'
          '      examples:\n'
          '        - ko: "**배** 하나"\n          en: "One pear"\n'
          '---\n# Lesson\n';
      final lesson = (await tester.runAsync(() => provider.importYaml(yaml)))!;
      final apple = lesson.vocabularies.firstWhere((v) => v.targetWord == '사과');
      final pear = lesson.vocabularies.firstWhere((v) => v.targetWord == '배');
      Sentence first(VocabItem v) =>
          provider.getSentenceById(v.sentenceIds.first)!;

      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final boxFinder = find.descendant(
        of: find.byKey(const ValueKey('sentence-box')),
        matching: find.byType(Container),
      );
      Finder changeButton() => find.byWidgetPredicate(
        (w) =>
            w is IconButton &&
            (w.tooltip?.startsWith('Change sentence') ?? false),
      );

      /// The sentence box's place on [vocab]'s target-to-native front.
      Future<Rect> frontBox(VocabItem vocab) async {
        await tester.pumpWidget(
          MultiProvider(
            key: ValueKey(vocab.id),
            providers: [
              ChangeNotifierProvider<AppProvider>.value(value: provider),
              ChangeNotifierProvider<AudioService>(
                create: (_) => _FakeAudioService(),
              ),
            ],
            child: MaterialApp(
              home: StudyView(
                lessonId: lesson.id,
                // A preview shows exactly these cards.
                previewCards: [
                  StudyCardItem(
                    vocab: vocab,
                    card: vocab.cardTargetToNative,
                    lesson: lesson,
                    sentence: first(vocab),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
        return tester.getRect(boxFinder.first);
      }

      final withButton = await frontBox(apple);
      expect(changeButton(), findsOneWidget);
      final withoutButton = await frontBox(pear);
      expect(changeButton(), findsNothing);

      expect(withoutButton.top, withButton.top);
      expect(withoutButton.height, withButton.height);
    });

    testWidgets('deselecting the sentence on screen shows the other one', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      const yaml =
          '---\nvocabulary:\n  nouns:\n    - ko: 감귤\n      en: tangerine\n'
          '      examples:\n'
          '        - ko: "**감귤** 하나"\n          en: "One tangerine"\n'
          '        - ko: "**감귤** 둘"\n          en: "Two tangerines"\n'
          '---\n# Lesson\n';
      final lesson = (await tester.runAsync(() => provider.importYaml(yaml)))!;
      final vocab = lesson.vocabularies.single;
      final sentences = [
        for (final id in vocab.sentenceIds) provider.getSentenceById(id)!,
      ];
      expect(sentences, hasLength(2));

      tester.view.physicalSize = const Size(1200, 2400);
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
          child: MaterialApp(home: StudyView(lessonId: lesson.id)),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.tap(find.textContaining('Show Answer'));
      await tester.pumpAndSettle();

      Finder showing(Sentence s) =>
          find.textContaining(s.targetText, findRichText: true);
      // Which of the two the card picked at random.
      final onScreen = sentences.singleWhere(
        (s) => showing(s).evaluate().isNotEmpty,
      );
      final other = sentences.singleWhere((s) => !identical(s, onScreen));

      final toolbarEdit = find.byWidgetPredicate(
        (w) => w is IconButton && (w.tooltip?.startsWith('Edit card') ?? false),
      );
      if (toolbarEdit.evaluate().isNotEmpty) {
        await tester.tap(toolbarEdit);
      } else {
        await tester.tap(find.byTooltip('More'));
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('Edit card'));
      }
      await tester.pumpAndSettle();
      expect(find.byType(VocabEditDialog), findsOneWidget);

      final unlink = find
          .byTooltip('Unlink from word')
          .at(vocab.sentenceIds.indexOf(onScreen.id));
      await tester.ensureVisible(unlink);
      await tester.tap(unlink);
      await tester.pumpAndSettle();
      await saveAndWait(tester);
      // _disposeAfterRouteExit keeps a 1s timer for the closed dialog.
      await tester.pump(const Duration(seconds: 1));

      expect(vocab.sentenceIds, [other.id]);
      expect(showing(onScreen), findsNothing);
      expect(showing(other), findsWidgets);
    });

    testWidgets('a sentence added in Ask AI shows on a card that had none', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      const yaml =
          '---\nvocabulary:\n  nouns:\n    - ko: 천혜향\n      en: cheonhyehyang\n'
          '---\n# Lesson\n';
      final lesson = (await tester.runAsync(() => provider.importYaml(yaml)))!;
      final vocab = lesson.vocabularies.single;
      expect(provider.getRandomSentenceForVocab(vocab), isNull);
      await tester.runAsync(() => provider.setShowAi(true));

      tester.view.physicalSize = const Size(1200, 2400);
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
          child: MaterialApp(home: StudyView(lessonId: lesson.id)),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.tap(find.textContaining('Show Answer'));
      await tester.pumpAndSettle();

      const added = '천혜향 하나 주세요';
      Finder showing() => find.textContaining(added, findRichText: true);
      expect(showing(), findsNothing);

      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ask AI'));
      await tester.pumpAndSettle();
      expect(find.byType(AiDiscussionDialog), findsOneWidget);

      // What adding an example the AI suggested does, without the network.
      final ExampleSentence example = (
        sentence: Sentence(
          targetText: added,
          translationText: 'One cheonhyehyang, please',
        ),
        emphasis: const SentenceEmphasis(target: '', translation: ''),
      );
      await tester.runAsync(
        () => provider.addSuggestedExamples(vocab, [example]),
      );
      expect(vocab.sentenceIds, hasLength(1));

      Navigator.of(tester.element(find.byType(AiDiscussionDialog))).pop();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(AiDiscussionDialog), findsNothing);
      expect(showing(), findsWidgets);
    });

    testWidgets('a second sentence added to the word on screen can be '
        'changed to', (tester) async {
      final provider = await loadedProvider(tester);
      const yaml =
          '---\nvocabulary:\n  nouns:\n    - ko: 레드향\n      en: red hyang\n'
          '      examples:\n'
          '        - ko: "**레드향** 하나"\n          en: "One red hyang"\n'
          '---\n# Lesson\n';
      final lesson = (await tester.runAsync(() => provider.importYaml(yaml)))!;
      final vocab = lesson.vocabularies.single;

      tester.view.physicalSize = const Size(1200, 2400);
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
          child: MaterialApp(home: StudyView(lessonId: lesson.id)),
        ),
      );
      await tester.pump();
      await tester.pump();
      Finder changeButton() => find.byWidgetPredicate(
        (w) =>
            w is IconButton &&
            (w.tooltip?.startsWith('Change sentence') ?? false),
      );
      expect(changeButton(), findsNothing);

      // The screen keeps whether the word has another sentence between
      // builds (#403); a change to the app's data must still show here.
      final ExampleSentence example = (
        sentence: Sentence(
          targetText: '레드향 둘',
          translationText: 'Two red hyangs',
        ),
        emphasis: const SentenceEmphasis(target: '', translation: ''),
      );
      await tester.runAsync(
        () => provider.addSuggestedExamples(vocab, [example]),
      );
      await tester.pump();

      expect(vocab.sentenceIds, hasLength(2));
      expect(changeButton(), findsOneWidget);
    });
  });
}

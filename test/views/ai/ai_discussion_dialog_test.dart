import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingua_srs/models/ai_discussion_message.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/question_offer_entry.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/suggested_question_tap.dart';
import 'package:lingua_srs/models/typed_question.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/ai/ai_discussion_search.dart';
import 'package:lingua_srs/services/ai/ai_question_suggestions.dart';
import 'package:lingua_srs/services/ai/deepseek_service.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/services/audio/tts_voice.dart';
import 'package:lingua_srs/services/ai/new_word_suggestions.dart';
import 'package:lingua_srs/services/ai/question_log.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:lingua_srs/views/ai/ai_discussion_dialog.dart';
import 'package:lingua_srs/views/ai/ai_error_notice.dart';
import 'package:lingua_srs/views/ai/all_questions_sheet.dart';
import 'package:lingua_srs/widgets/ai/ai_question_chip.dart';
import 'package:lingua_srs/views/vocab/split_update_dialog.dart';
import 'package:lingua_srs/views/vocab/vocab_edit_dialog.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/enter_api_key.dart';
import '../../support/library_files.dart';
import '../../support/secret_storage_mock.dart';

/// The dialog must not touch real audio plugins.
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

/// Has one chat, whose messages are kept as they are: a provider dates one
/// added without a time.
class _ProviderWithChat extends AppProvider {
  _ProviderWithChat(this.messages);

  final List<AiDiscussionMessage> messages;

  @override
  List<AiDiscussionMessage> getAiDiscussion(String discussionId) => messages;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(setUpSecretStorage);
  keepLibraryInPreferences();
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory storageDirectory;

  setUp(() {
    storageDirectory = Directory.systemTemp.createTempSync(
      'lingua_srs_ai_discussion_dialog_test_',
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

  /// A loaded provider with an API key and one Korean word, 사과.
  Future<AppProvider> loadedProvider(
    WidgetTester tester, {
    AppProvider Function() create = AppProvider.new,
  }) async {
    SharedPreferences.setMockInitialValues({
      'lingua_srs_windows_legacy_migration_complete': true,
      'lingua_srs_lessons': '[]',
      'lingua_srs_sentences': '[]',
    });
    final provider = create();
    addTearDown(provider.dispose);
    for (var i = 0; i < 100 && provider.isLoading; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(provider.isLoading, isFalse);
    await tester.runAsync(() => provider.setDeepSeekApiKey('k'));
    provider.lessons
      ..clear()
      ..add(
        Lesson(
          targetLanguage: 'ko',
          title: 'Words',
          vocabularies: [
            VocabItem(
              id: 'v-apple',
              targetWord: '사과',
              translation: 'apple',
              pos: 'nouns',
            ),
          ],
        ),
      );
    return provider;
  }

  /// Opens the chat about 사과; with [vocab], as a chat opened with its word.
  Future<void> openDialog(
    WidgetTester tester,
    AppProvider provider, {
    VocabItem? vocab,
    String targetWord = '사과',
    String targetLanguage = 'ko',
    List<String> categories = const [],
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
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => AiDiscussionDialog(
                    discussionId: 'v-apple:new',
                    targetWord: targetWord,
                    translation: 'apple',
                    targetLanguage: targetLanguage,
                    meaningLanguage: 'en',
                    categories: categories,
                    vocab: vocab,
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
  }

  /// Sends the question in the field and waits until it is saved. The answer
  /// fails, as tests have no network, which does not matter here.
  Future<void> send(WidgetTester tester, AppProvider provider) async {
    await tester.tap(find.byTooltip('Send question'));
    for (
      var i = 0;
      i < 100 && provider.getAiDiscussion('v-apple:new').isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    // The count is saved right after the question.
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(provider.getAiDiscussion('v-apple:new'), isNotEmpty);
  }

  final mnemonic = AiQuestionSuggestions.mnemonic('사과');

  testWidgets('a suggestion tapped and sent as it is counts as a tap', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    await openDialog(tester, provider);

    await tester.tap(find.text(mnemonic));
    await tester.pump();
    await send(tester, provider);

    final count = provider.suggestedQuestionTaps.values.single;
    expect(count.source, SuggestedQuestionSource.fixed);
    expect(count.template, AiQuestionSuggestions.mnemonic('{word}'));
    expect(count.uses, 1);
    expect(count.turn, SuggestedQuestionTurn.first);
    expect(provider.typedQuestions, isEmpty);
  });

  testWidgets('a flick on a question or on the code in an answer scrolls the '
      'chat (#583)', (tester) async {
    final provider = await loadedProvider(tester);
    final code = [for (var i = 0; i < 40; i++) '  notes: 寿司 $i'].join('\n');
    await tester.runAsync(() async {
      await provider.addAiDiscussionMessage(
        'v-apple:new',
        AiDiscussionMessage(role: 'user', content: 'Question\n' * 40),
      );
      await provider.addAiDiscussionMessage(
        'v-apple:new',
        AiDiscussionMessage(role: 'assistant', content: '```yaml\n$code\n```'),
      );
    });
    await openDialog(tester, provider, size: const Size(360, 640));

    final chat = tester
        .widget<ListView>(
          find.descendant(
            of: find.byType(AiDiscussionDialog),
            matching: find.byType(ListView),
          ),
        )
        .controller!;
    final middle = tester.getCenter(find.byType(ListView));
    for (final from in [chat.position.maxScrollExtent - 100, 100.0]) {
      chat.jumpTo(from);
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(middle);
      for (var i = 0; i < 2; i++) {
        await gesture.moveBy(const Offset(0, 40));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(chat.offset, lessThan(from - 30));
      await gesture.up();
      await tester.pumpAndSettle();
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('a suggestion tapped after an answer counts as a follow-up '
      '(#340)', (tester) async {
    final provider = await loadedProvider(tester);
    await tester.runAsync(() async {
      await provider.addAiDiscussionMessage(
        'v-apple:new',
        const AiDiscussionMessage(role: 'user', content: 'Is it a fruit?'),
      );
      await provider.addAiDiscussionMessage(
        'v-apple:new',
        const AiDiscussionMessage(role: 'assistant', content: 'Yes.'),
      );
    });
    await openDialog(tester, provider);
    final followUps = find.text('Suggested next questions');
    if (find
        .text(AiQuestionSuggestions.similarIdea)
        .hitTestable()
        .evaluate()
        .isEmpty) {
      await tester.tap(followUps);
      await tester.pumpAndSettle();
    }

    await tester.tap(
      find.text(AiQuestionSuggestions.similarIdea).hitTestable(),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Send question'));
    for (var i = 0; i < 100 && provider.suggestedQuestionTaps.isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }

    final count = provider.suggestedQuestionTaps.values.single;
    expect(count.turn, SuggestedQuestionTurn.followUp);
    expect(count.template, AiQuestionSuggestions.similarIdea);
    // It does not move the question up a new chat's first questions.
    expect(provider.suggestedQuestionTaps.keys.single, contains(':followUp:'));
  });

  testWidgets('a suggestion edited before it is sent counts as typed', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    await openDialog(tester, provider);

    await tester.tap(find.text(mnemonic));
    await tester.pump();
    await tester.enterText(
      find.byType(TextField),
      'Give me a short mnemonic for "사과".',
    );
    await send(tester, provider);

    expect(provider.suggestedQuestionTaps, isEmpty);
    expect(
      provider.typedQuestions.values.single.template,
      'Give me a short mnemonic for "{word}".',
    );
  });

  testWidgets('a new chat offers the questions tapped most first (#481)', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final otherUses = AiQuestionSuggestions.otherUses('사과');
    // Tapped in chats about other words: the count is per question.
    for (final word in ['먹다', '학교']) {
      await tester.runAsync(
        () => provider.recordSuggestedQuestionTap(
          question: AiQuestionSuggestions.otherUses(word),
          subject: word,
          language: 'ko',
          scope: TypedQuestionScope.word,
          source: SuggestedQuestionSource.fixed,
          turn: SuggestedQuestionTurn.first,
        ),
      );
    }
    await openDialog(tester, provider);

    final chips = [
      for (final chip in tester.widgetList<AiQuestionChip>(
        find.byType(AiQuestionChip),
      ))
        chip.label,
    ];
    expect(chips.take(2), [otherUses, mnemonic]);
    expect(
      tester.getTopLeft(find.text(otherUses)).dy,
      lessThan(tester.getTopLeft(find.text(mnemonic)).dy),
    );
  });

  group('a kanji entry (#639)', () {
    final components = find.text(
      'What are the components of "食", and how can I remember it?',
    );
    final wordMnemonic = find.text(AiQuestionSuggestions.mnemonic('食'));

    for (final size in const [
      Size(360, 640),
      Size(750, 832),
      Size(832, 750),
      Size(1440, 900),
    ]) {
      testWidgets('at ${size.width.toInt()} × ${size.height.toInt()}, a new '
          'chat offers questions about a kanji', (tester) async {
        final provider = await loadedProvider(tester);
        await openDialog(
          tester,
          provider,
          targetWord: '食',
          targetLanguage: 'ja',
          categories: const ['Kanji'],
          size: size,
        );
        expect(tester.takeException(), isNull);
        expect(components, findsOneWidget);
        expect(wordMnemonic, findsNothing);
        expect(
          find.text('Ask a question about this kanji or sentence.'),
          findsOneWidget,
        );
        expect(find.text('Ask about the kanji or sentence…'), findsOneWidget);
        await tester.ensureVisible(components);
        await tester.pumpAndSettle();
        await tester.tap(components);
        await tester.pump();
        final field = tester.widget<TextField>(find.byType(TextField));
        expect(field.controller!.text, contains('components of "食"'));
      });
    }

    testWidgets('the same character as a word gets the word questions', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      await openDialog(
        tester,
        provider,
        targetWord: '食',
        targetLanguage: 'ja',
        categories: const ['nouns'],
      );
      expect(components, findsNothing);
      expect(wordMnemonic, findsOneWidget);
      expect(
        find.text('Ask a question about this word or sentence.'),
        findsOneWidget,
      );
      expect(
        find.text('Ask about the vocabulary or sentence…'),
        findsOneWidget,
      );
    });
  });

  group('the More… chip (#482)', () {
    const origin = 'Is "사과" Sino-Korean (Hanja) or native Korean?';
    final more = find.text(AiDiscussionDialog.moreQuestionsLabel);
    final sheet = find.byType(AllQuestionsSheet);

    testWidgets('lists the questions the chips leave out', (tester) async {
      final provider = await loadedProvider(tester);
      await openDialog(tester, provider);

      // Korean's own questions are not chips on an empty chat.
      expect(find.text(origin), findsNothing);
      await tester.tap(more);
      await tester.pumpAndSettle();

      final inSheet = find.descendant(of: sheet, matching: find.text(origin));
      expect(inSheet, findsOneWidget);
      expect(
        find.descendant(of: sheet, matching: find.text(mnemonic)),
        findsOneWidget,
      );
    });

    testWidgets('a question picked from it goes in the field, as a chip', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      await openDialog(tester, provider);

      await tester.tap(more);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: sheet, matching: find.text(origin)));
      await tester.pumpAndSettle();

      expect(sheet, findsNothing);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, origin);
      expect(provider.getAiDiscussion('v-apple:new'), isEmpty);

      await send(tester, provider);
      final count = provider.suggestedQuestionTaps.values.single;
      expect(count.source, SuggestedQuestionSource.fixed);
      expect(
        count.template,
        'Is "{word}" Sino-Korean (Hanja) or native Korean?',
      );
      expect(provider.typedQuestions, isEmpty);
    });

    testWidgets('typed questions past the chips are there, and can go', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final typed = [
        'How formal is {word}?',
        'Is {word} used in the north?',
        'Is {word} slang?',
      ];
      for (final question in typed) {
        await tester.runAsync(
          () => provider.recordTypedQuestion(
            question: question.replaceAll('{word}', '사과'),
            subject: '사과',
            language: 'ko',
            scope: TypedQuestionScope.word,
          ),
        );
      }
      await openDialog(tester, provider);
      await tester.tap(more);
      await tester.pumpAndSettle();

      for (final question in typed) {
        expect(
          find.descendant(
            of: sheet,
            matching: find.text(question.replaceAll('{word}', '사과')),
          ),
          findsOneWidget,
        );
      }
      final remove = find.descendant(
        of: sheet,
        matching: find.byTooltip(AiQuestionChip.removeTooltip),
      );
      expect(remove, findsNWidgets(3));

      await tester.runAsync(() async {
        await tester.tap(remove.first);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(remove, findsNWidgets(2));
      expect(provider.typedQuestions, hasLength(2));
    });

    testWidgets('on a narrow phone with large text, chip and list fit', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final provider = await loadedProvider(tester);
      await openDialog(tester, provider, size: const Size(360, 640));
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(more);
      await tester.pumpAndSettle();
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final quiz = find.descendant(
        of: sheet,
        matching: find.text('Quiz me on "사과" with 3 short questions.'),
      );
      await tester.scrollUntilVisible(
        quiz,
        100,
        scrollable: find
            .descendant(of: sheet, matching: find.byType(Scrollable))
            .first,
      );
      await tester.ensureVisible(quiz);
      await tester.pumpAndSettle();
      expect(quiz.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    // The foldable unfolded and on its side, and a desktop window (Windows,
    // a browser): the sheet keeps to a readable width, not the window's.
    for (final size in const [
      Size(750, 832),
      Size(832, 750),
      Size(1440, 900),
    ]) {
      testWidgets('at ${size.width.toInt()} × ${size.height.toInt()}, the '
          'list fits and keeps to a readable width', (tester) async {
        final provider = await loadedProvider(tester);
        await openDialog(tester, provider, size: size);
        await tester.ensureVisible(more);
        await tester.pumpAndSettle();
        await tester.tap(more);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final rect = tester.getRect(sheet);
        expect(rect.width, lessThanOrEqualTo(640));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(size.width));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(
          find.descendant(of: sheet, matching: find.text(origin)).hitTestable(),
          findsOneWidget,
        );
      });
    }

    testWidgets('it shows after an answer too', (tester) async {
      final provider = await loadedProvider(tester);
      await openDialog(tester, provider);
      await tester.tap(find.text(mnemonic));
      await tester.pump();
      await send(tester, provider);
      await tester.pumpAndSettle();

      final followUps = find.text('Suggested next questions');
      expect(followUps, findsOneWidget);
      if (more.evaluate().isEmpty) {
        await tester.tap(followUps);
        await tester.pumpAndSettle();
      }
      await tester.tap(more);
      await tester.pumpAndSettle();

      // The question asked is not offered again.
      expect(
        find.descendant(of: sheet, matching: find.text(mnemonic)),
        findsNothing,
      );
      expect(
        find.descendant(of: sheet, matching: find.text(origin)),
        findsOneWidget,
      );
    });
  });

  testWidgets('an answer suggesting a new word opens it in the editor', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final lesson = provider.lessons.single;
    final apple = lesson.vocabularies.single;
    await tester.runAsync(() async {
      await provider.addAiDiscussionMessage(
        'v-apple:new',
        const AiDiscussionMessage(role: 'user', content: 'Does it mean sorry?'),
      );
      await provider.addAiDiscussionMessage(
        'v-apple:new',
        const AiDiscussionMessage(
          role: 'assistant',
          content:
              '사과 (謝過) also means an apology, another word.\n\n'
              '${NewWordSuggestions.summaryTag}\n\n'
              '```yaml\n'
              'new_word:\n'
              '  ko: "사과"\n'
              '  en: "apology"\n'
              '  examples:\n'
              '    - ko: "**사과**를 받았어요."\n'
              '      en: "I got an **apology**."\n'
              '```\n\n'
              '</details>\n',
        ),
      );
    });
    await openDialog(tester, provider, vocab: apple);

    final button = find.text('Add "사과" (apology) as a new word');
    expect(button, findsOneWidget);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.text('Copy of 사과'), findsOneWidget);
    Finder inEditor(Type type, String text) => find.descendant(
      of: find.byType(VocabEditDialog),
      matching: find.widgetWithText(type, text),
    );
    expect(inEditor(TextField, 'apology'), findsOneWidget);

    await tester.tap(inEditor(FilledButton, 'Save'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(VocabEditDialog), findsNothing);
    expect(lesson.vocabularies, hasLength(2));
    final added = lesson.vocabularies.last;
    expect(added.translation, 'apology');
    expect(apple.translation, 'apple');
    final sentence = provider.getSentenceById(added.sentenceIds.single)!;
    expect(sentence.targetText, '사과를 받았어요.');
    expect(added.sentenceEmphasis.values.single.target, '**사과**를 받았어요.');
    expect(apple.sentenceIds, isEmpty);
    expect(find.text('Added "사과" as a new word.'), findsOneWidget);
  });

  group('a new word from the chat of 行 (#377)', () {
    const splitSenses = '''
---
target: zh-CN
vocabulary:
  verbs:
    - zh: 行
      pinyin: xing2
      en: to walk; to go
      examples:
        - zh: 我们**行**走了很久。
          en: We **walked** for a long time.
        - zh: 我在银**行**工作。
          en: I work at a bank.
        - zh: 人**行**道
          en: sidewalk
---
# Split senses
''';

    /// An answer about 银行 that suggests háng, "row; firm", as a new word,
    /// with the saved 银行 example (number 2) and one new sentence.
    const answer =
        '在“银行”里，行读 háng，意思是“行业、商号”。\n\n'
        '${NewWordSuggestions.summaryTag}\n\n'
        '```yaml\n'
        'new_word:\n'
        '  zh: "行"\n'
        '  en: "row; line of business; firm, a sense that has a long gloss"\n'
        '  reading: "hang2"\n'
        '  notes: "Read háng in 银行 and 行业."\n'
        '  examples_of_this_word: [2]\n'
        '  examples:\n'
        '    - zh: "这家银**行**很大。"\n'
        '      en: "This **bank** is big."\n'
        '```\n\n'
        '</details>\n';

    Future<(AppProvider, VocabItem)> chatOfXing(WidgetTester tester) async {
      final provider = await loadedProvider(tester);
      final lesson = (await tester.runAsync(
        () => provider.importYaml(splitSenses),
      ))!;
      final xing = lesson.vocabularies.single;
      await tester.runAsync(() async {
        final id = AiDiscussionIds.forVocab(xing.id);
        await provider.addAiDiscussionMessage(
          id,
          const AiDiscussionMessage(
            role: 'user',
            content: 'What does 行 mean in 银行?',
          ),
        );
        await provider.addAiDiscussionMessage(
          id,
          const AiDiscussionMessage(role: 'assistant', content: answer),
        );
      });
      return (provider, xing);
    }

    Future<void> openChat(
      WidgetTester tester,
      AppProvider provider,
      VocabItem xing, {
      Size size = const Size(1200, 2400),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppProvider>.value(value: provider),
            ChangeNotifierProvider<AudioService>(
              create: (_) => _FakeAudioService(),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => AiDiscussionDialog(
                      discussionId: AiDiscussionIds.forVocab(xing.id),
                      targetWord: '行',
                      translation: 'to walk; to go',
                      targetLanguage: 'zh-CN',
                      meaningLanguage: 'en',
                      vocab: xing,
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
    }

    const label =
        'Add "行" (row; line of business; firm, a sense that has a long '
        'gloss) as a new word';

    testWidgets('a sense split off before says so when the chat opens again', (
      tester,
    ) async {
      final (provider, xing) = await chatOfXing(tester);
      final lesson = provider.lessons.firstWhere(
        (lesson) => lesson.title == 'Split senses',
      );
      await tester.runAsync(() async {
        // Saved with another meaning than the AI gave it.
        final hang = xing.copyAsNewWord()..translation = 'row';
        await provider.addVocabToLesson(lesson.id, hang);
        await provider.recordSplit(
          original: xing,
          word: hang,
          lessonId: lesson.id,
          suggestion: NewWordSuggestions.fromAnswer(
            answer,
            targetLanguage: 'zh-CN',
          ),
        );
      });
      await openChat(tester, provider, xing);
      expect(find.text('Added "行" as a new word.'), findsOneWidget);
    });

    testWidgets('the copy has the new sense, and saving keeps 行 as it was', (
      tester,
    ) async {
      final (provider, xing) = await chatOfXing(tester);
      await openChat(tester, provider, xing);

      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();

      expect(find.text('Copy of 行'), findsOneWidget);
      Finder field(String text) => find.descendant(
        of: find.byType(VocabEditDialog),
        matching: find.widgetWithText(TextField, text),
      );
      expect(field('hang2'), findsOneWidget);
      // Notes show as Markdown until they are edited.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('vocab-notes')),
          matching: find.textContaining('Read háng', findRichText: true),
        ),
        findsWidgets,
      );

      await tester.tap(
        find.descendant(
          of: find.byType(VocabEditDialog),
          matching: find.widgetWithText(FilledButton, 'Save'),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(VocabEditDialog), findsNothing);

      final words = provider.lessons
          .firstWhere((lesson) => lesson.title == 'Split senses')
          .vocabularies;
      expect(words, hasLength(2));
      final added = words.last;
      expect(added.targetWord, '行');
      expect(added.reading, 'hang2');
      expect(added.notes, contains('Read háng in 银行 and 行业.'));
      expect(added.cardTargetToNative.status, SrsStatus.isNew);
      // Only the saved 银行 example, then the AI's new sentence, bolded.
      expect(
        [
          for (final id in added.sentenceIds)
            provider.getSentenceById(id)!.targetText,
        ],
        ['我在银行工作。', '这家银行很大。'],
      );
      expect(
        [
          for (final id in added.sentenceIds)
            added.sentenceEmphasis[id]?.target,
        ],
        ['我在银**行**工作。', '这家银**行**很大。'],
      );
      expect(find.text('Added "行" as a new word.'), findsOneWidget);

      // The offer to update 行 "to walk" (#478): the 银行 example the AI
      // gave háng starts ticked. Skipped here.
      final offer = find.byType(SplitUpdateDialog);
      expect(offer, findsOneWidget);
      final ticks = tester.widgetList<CheckboxListTile>(
        find.descendant(of: offer, matching: find.byType(CheckboxListTile)),
      );
      expect([for (final tile in ticks) tile.value], [true]);
      await tester.tap(
        find.descendant(
          of: offer,
          matching: find.widgetWithText(TextButton, 'Skip'),
        ),
      );
      await tester.pumpAndSettle();

      // 行 "to walk" keeps its meaning and its three examples.
      expect(xing.translation, 'to walk; to go');
      expect(xing.reading, 'xing2');
      expect(xing.sentenceIds, hasLength(3));
    });

    testWidgets('on a narrow phone, the button label wraps, not cut off', (
      tester,
    ) async {
      final (provider, xing) = await chatOfXing(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openChat(tester, provider, xing, size: const Size(360, 640));

      expect(tester.takeException(), isNull);
      final text = find.text(label);
      await tester.ensureVisible(text);
      await tester.pumpAndSettle();
      final paragraph = tester.renderObject<RenderParagraph>(text);
      expect(paragraph.didExceedMaxLines, isFalse);
      final rect = tester.getRect(text);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(360));
      // Wrapped onto more than one line.
      expect(rect.height, greaterThan(40));
    });
  });

  group('the system prompt sent', () {
    /// The system prompts of the requests sent to DeepSeek, which answers
    /// each with an error.
    List<String> captureSystemPrompts() {
      final prompts = <String>[];
      final original = DeepSeekService.newClient;
      DeepSeekService.newClient = () => MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final messages = (body['messages'] as List).cast<Map>();
        prompts.add(messages.first['content'] as String);
        return http.Response('{}', 500);
      });
      addTearDown(() => DeepSeekService.newClient = original);
      return prompts;
    }

    Future<void> ask(WidgetTester tester, AppProvider provider) async {
      await tester.enterText(find.byType(TextField), 'What is it?');
      await tester.pump();
      await send(tester, provider);
      await tester.pumpAndSettle();
    }

    const firstLine = 'This is the first answer about "사과"';
    const laterLine = 'only when the learner asks about them';

    testWidgets('says a kanji entry is a kanji, and nothing of it for a word', (
      tester,
    ) async {
      const note = '"食" is a kanji the learner studies on its own, not a word';
      for (final (section, isKanji) in [('kanji', true), ('nouns', false)]) {
        final prompts = captureSystemPrompts();
        final provider = await loadedProvider(tester);
        await openDialog(
          tester,
          provider,
          targetWord: '食',
          targetLanguage: 'ja',
          categories: [section],
        );
        await ask(tester, provider);
        expect(
          prompts.first,
          isKanji ? contains(note) : isNot(contains('kanji')),
          reason: section,
        );
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('has the word\'s reading, and asks the first answer for '
        'other common senses', (tester) async {
      final prompts = captureSystemPrompts();
      final provider = await loadedProvider(tester);
      final vocab = provider.lessons.single.vocabularies.single
        ..reading = 'sagwa';
      await openDialog(tester, provider, vocab: vocab);
      await ask(tester, provider);

      expect(prompts, hasLength(1));
      expect(
        prompts.single,
        contains('"사과" (reading: "sagwa") is saved with the meaning'),
      );
      expect(prompts.single, contains(firstLine));
      expect(prompts.single, isNot(contains(laterLine)));
    });

    testWidgets('after an answer, mentions them only when asked', (
      tester,
    ) async {
      final prompts = captureSystemPrompts();
      final provider = await loadedProvider(tester);
      for (final (role, text) in [('user', 'Hi?'), ('assistant', 'Hello.')]) {
        await tester.runAsync(
          () => provider.addAiDiscussionMessage(
            'v-apple:new',
            AiDiscussionMessage(role: role, content: text),
          ),
        );
      }
      await openDialog(tester, provider);
      await tester.enterText(find.byType(TextField), 'What is it?');
      await tester.tap(find.byTooltip('Send question'));
      for (var i = 0; i < 100 && prompts.isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();

      expect(prompts, hasLength(1));
      expect(prompts.single, contains(laterLine));
      expect(prompts.single, isNot(contains(firstLine)));
    });
  });

  group('asking a question again', () {
    const id = 'v-apple:new';
    const question = 'What is it?';

    /// Answers each streamed request with the next of [replies], and keeps
    /// the messages sent. The questions suggested after an answer fail.
    List<List<Map>> fakeReplies(
      List<FutureOr<http.Response> Function()> replies,
    ) {
      final sent = <List<Map>>[];
      final original = DeepSeekService.newClient;
      DeepSeekService.newClient = () => MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (body['stream'] != true) return http.Response('{}', 500);
        sent.add((body['messages'] as List).cast<Map>());
        return replies[sent.length - 1]();
      });
      addTearDown(() => DeepSeekService.newClient = original);
      return sent;
    }

    http.Response answer(String text, {String? finish = 'stop'}) {
      final event = jsonEncode({
        'choices': [
          {
            'delta': {'content': text},
            'finish_reason': finish,
          },
        ],
      });
      return http.Response.bytes(utf8.encode('data: $event\n\n'), 200);
    }

    http.Response failure() => http.Response('{}', 500);

    Future<void> save(
      WidgetTester tester,
      AppProvider provider,
      List<(String, String)> messages,
    ) async {
      for (final (role, content) in messages) {
        await tester.runAsync(
          () => provider.addAiDiscussionMessage(
            id,
            AiDiscussionMessage(role: role, content: content),
          ),
        );
      }
    }

    Future<void> until(WidgetTester tester, bool Function() done) async {
      for (var i = 0; i < 100 && !done(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(done(), isTrue);
      await tester.pumpAndSettle();
    }

    List<(String, String)> saved(AppProvider provider) => [
      for (final message in provider.getAiDiscussion(id))
        (message.role, message.content),
    ];

    String field(WidgetTester tester) =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;

    final hint = find.textContaining('No answer yet', findRichText: true);

    testWidgets('Retry after a failure sends the question again, saved and '
        'counted once', (tester) async {
      final sent = fakeReplies([failure, () => answer('An apple.')]);
      final provider = await loadedProvider(tester);
      await openDialog(tester, provider);
      await tester.enterText(find.byType(TextField), question);
      await send(tester, provider);
      await until(tester, () => hint.evaluate().isNotEmpty);
      expect(find.textContaining('Could not get an answer'), findsOneWidget);
      expect(saved(provider), [('user', question)]);

      await tester.tap(find.byTooltip('Retry'));
      await until(tester, () => saved(provider).length == 2);

      expect(saved(provider), [('user', question), ('assistant', 'An apple.')]);
      expect(sent, hasLength(2));
      expect(sent.last.map((m) => m['content']).skip(1), [question]);
      expect(provider.typedQuestions.values.single.uses, 1);
      expect(find.textContaining('Could not get an answer'), findsNothing);
      expect(hint, findsNothing);
      expect(find.byTooltip('Retry'), findsNothing);
      expect(find.byTooltip('Ask again'), findsOneWidget);
    });

    testWidgets('a chat opened with an unanswered question offers Retry', (
      tester,
    ) async {
      fakeReplies([() => answer('Again.')]);
      final provider = await loadedProvider(tester);
      await save(tester, provider, [
        ('user', 'First?'),
        ('assistant', 'Yes.'),
        ('user', question),
      ]);
      await openDialog(tester, provider);
      expect(hint, findsOneWidget);
      expect(find.byTooltip('Ask again'), findsOneWidget);
      await tester.tap(find.byTooltip('Retry'));
      await until(tester, () => saved(provider).length == 4);
      expect(saved(provider).last, ('assistant', 'Again.'));
    });

    testWidgets('Ask again puts an answered question in the field; the new '
        'answer comes last, and it counts as neither typed nor tapped', (
      tester,
    ) async {
      final sent = fakeReplies([() => answer('Second.')]);
      final provider = await loadedProvider(tester);
      await save(tester, provider, [
        ('user', question),
        ('assistant', 'First.'),
      ]);
      await openDialog(tester, provider);
      await tester.tap(find.byTooltip('Ask again'));
      await tester.pumpAndSettle();
      expect(field(tester), question);
      expect(sent, isEmpty);

      await tester.tap(find.byTooltip('Send question'));
      await until(tester, () => saved(provider).length == 4);
      expect(saved(provider), [
        ('user', question),
        ('assistant', 'First.'),
        ('user', question),
        ('assistant', 'Second.'),
      ]);
      expect(provider.typedQuestions, isEmpty);
      expect(provider.suggestedQuestionTaps, isEmpty);
    });

    testWidgets('a question asked again and edited counts as typed', (
      tester,
    ) async {
      fakeReplies([() => answer('Second.')]);
      final provider = await loadedProvider(tester);
      await save(tester, provider, [
        ('user', question),
        ('assistant', 'First.'),
      ]);
      await openDialog(tester, provider);
      await tester.tap(find.byTooltip('Ask again'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'What else is it?');
      await tester.tap(find.byTooltip('Send question'));
      await until(tester, () => saved(provider).length == 4);
      expect(provider.typedQuestions.values.single.uses, 1);
    });

    testWidgets('part of an answer is not saved when the connection closes', (
      tester,
    ) async {
      fakeReplies([() => answer('An ap', finish: null)]);
      final provider = await loadedProvider(tester);
      await save(tester, provider, [('user', question)]);
      await openDialog(tester, provider);
      await tester.tap(find.byTooltip('Retry'));
      await until(
        tester,
        () => find.textContaining('connection closed').evaluate().isNotEmpty,
      );
      expect(saved(provider), [('user', question)]);
      expect(find.byTooltip('Retry'), findsOneWidget);
    });

    testWidgets(
      'an answer at the token limit is kept, and said to be cut off',
      (tester) async {
        fakeReplies([() => answer('An ap', finish: 'length')]);
        final provider = await loadedProvider(tester);
        await save(tester, provider, [('user', question)]);
        await openDialog(tester, provider);
        await tester.tap(find.byTooltip('Retry'));
        await until(tester, () => saved(provider).length == 2);
        expect(saved(provider).last, ('assistant', 'An ap'));
        expect(find.textContaining('cut off'), findsOneWidget);
        expect(find.byTooltip('Retry'), findsNothing);
      },
    );

    testWidgets('a rejected key can be replaced from the chat, then retried', (
      tester,
    ) async {
      fakeReplies([
        () => http.Response('{"error":"bad"}', 401),
        () => answer('An apple.'),
      ]);
      final provider = await loadedProvider(tester);
      expect(provider.canUseAi, isTrue);
      await save(tester, provider, [('user', question)]);
      await openDialog(tester, provider);
      await tester.tap(find.byTooltip('Retry'));
      await until(
        tester,
        () =>
            find.textContaining('Enter a new API key to').evaluate().isNotEmpty,
      );
      expect(provider.canUseAi, isFalse);
      expect(hint, findsNothing);

      await tester.tap(find.text(EnterApiKeyButton.label));
      await tester.pumpAndSettle();
      await enterApiKey(tester, 'good');
      expect(find.text(EnterApiKeyButton.label), findsNothing);
      expect(find.textContaining('rejected your API key'), findsNothing);
      expect(hint, findsOneWidget);
      await tester.tap(find.byTooltip('Retry'));
      await until(tester, () => saved(provider).length == 2);
      expect(saved(provider).last, ('assistant', 'An apple.'));
    });

    testWidgets('a chat closed and opened again while its answer is on its '
        'way waits for it', (tester) async {
      final reply = Completer<http.Response>();
      final sent = fakeReplies([() => reply.future]);
      final provider = await loadedProvider(tester);
      await save(tester, provider, [('user', question)]);
      await openDialog(tester, provider);
      await tester.tap(find.byTooltip('Retry'));
      await tester.pump();
      await tester.tap(find.byTooltip('Close'));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('open'));
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.byTooltip('Retry'), findsNothing);
      expect(hint, findsNothing);
      await tester.tap(find.byTooltip('Ask again'));
      await tester.pump();
      expect(field(tester), isEmpty);

      reply.complete(answer('An apple.'));
      await until(tester, () => saved(provider).length == 2);
      expect(sent, hasLength(1));
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });

    for (final size in const [
      Size(360, 640),
      Size(750, 832),
      Size(832, 750),
      Size(1440, 900),
    ]) {
      testWidgets('at ${size.width.toInt()} × ${size.height.toInt()}, the '
          'button is beside its question and adds no height', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final long = List.filled(12, 'What is it?').join(' ');
        final provider = await loadedProvider(tester);
        await save(tester, provider, [
          ('user', 'Hi?'),
          ('assistant', 'Yes.'),
          ('user', long),
        ]);
        await openDialog(tester, provider, size: size);
        expect(tester.takeException(), isNull);
        final list = find.byType(ListView);
        for (final (text, tooltip) in [(long, 'Retry'), ('Hi?', 'Ask again')]) {
          await tester.dragUntilVisible(
            find.byTooltip(tooltip),
            list,
            const Offset(0, 100),
          );
          await tester.pumpAndSettle();
          final button = tester.getRect(find.byTooltip(tooltip));
          final bubble = tester.getRect(
            find
                .ancestor(of: find.text(text), matching: find.byType(Container))
                .first,
          );
          expect(button.right, lessThanOrEqualTo(bubble.left));
          expect(button.left, greaterThanOrEqualTo(0));
          expect(button.bottom, lessThanOrEqualTo(bubble.bottom));
          expect(bubble.right, lessThanOrEqualTo(size.width));
        }
      });
    }
  });

  group('the day of the messages (#660)', () {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = DateTime(now.year, now.month, now.day - 1, 12);
    final old = DateTime(2025, 10, 12, 9, 14);

    AiDiscussionMessage message(String content, DateTime? time) =>
        AiDiscussionMessage(
          role: content.endsWith('?') ? 'user' : 'assistant',
          content: content,
          createdAt: time,
        );

    /// Opens the chat with [messages].
    Future<void> openWith(
      WidgetTester tester,
      List<AiDiscussionMessage> messages, {
      Size size = const Size(1200, 2400),
    }) async {
      final provider = await loadedProvider(
        tester,
        create: () => _ProviderWithChat(messages),
      );
      await openDialog(tester, provider, size: size);
    }

    /// The chat's day lines and messages, from top to bottom.
    List<String> shown(WidgetTester tester) {
      final texts = [
        for (final element in find.byType(RichText).evaluate())
          (element.widget as RichText).text.toPlainText(),
        for (final element in find.byType(EditableText).evaluate())
          (element.widget as EditableText).controller.text,
      ];
      final wanted = RegExp(r'^([QA]\d[?.]|Today|Yesterday|\d+ \w{3} \d{4})$');
      final found = {
        for (final text in texts.map((t) => t.trim()))
          if (wanted.hasMatch(text)) text,
      };
      final placed = [
        for (final text in found)
          for (final element in find.text(text).evaluate())
            (
              tester
                  .getTopLeft(find.byElementPredicate((e) => e == element))
                  .dy,
              text,
            ),
      ]..sort((a, b) => a.$1.compareTo(b.$1));
      return [
        for (final (i, entry) in placed.indexed)
          if (i == 0 || placed[i - 1] != entry) entry.$2,
      ];
    }

    testWidgets('a line names each day once, above its first message', (
      tester,
    ) async {
      await openWith(tester, [
        message('Q1?', old),
        message('A1.', old.add(const Duration(minutes: 1))),
        message('Q2?', old.add(const Duration(hours: 5))),
        message('A2.', old.add(const Duration(hours: 5))),
        message('Q3?', yesterday),
        message('A3.', yesterday),
        message('Q4?', today),
        message('A4.', today),
      ]);

      expect(shown(tester), [
        '12 Oct 2025',
        'Q1?',
        'A1.',
        'Q2?',
        'A2.',
        'Yesterday',
        'Q3?',
        'A3.',
        'Today',
        'Q4?',
        'A4.',
      ]);
    });

    testWidgets('messages without a time have no line, and do not repeat the '
        'one of their day', (tester) async {
      await openWith(tester, [
        message('Q1?', null),
        message('A1.', null),
        message('Q2?', old),
        message('A2.', null),
        message('Q3?', old),
      ]);

      expect(shown(tester), ['Q1?', 'A1.', '12 Oct 2025', 'Q2?', 'A2.', 'Q3?']);
    });

    for (final size in const [
      Size(360, 640),
      Size(750, 832),
      Size(832, 750),
      Size(1440, 900),
    ]) {
      testWidgets('at ${size.width.toInt()} × ${size.height.toInt()}, the line '
          'is centred on one line, and messages keep their sides', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await openWith(tester, [
          message('Q1?', old),
          message('A1.', old),
        ], size: size);

        expect(tester.takeException(), isNull);
        final list = tester.getRect(find.byType(ListView));
        final day = find.text('12 Oct 2025');
        await tester.dragUntilVisible(
          day,
          find.byType(ListView),
          const Offset(0, 100),
        );
        await tester.pumpAndSettle();
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: day, matching: find.byType(RichText)),
        );
        expect(tester.getRect(day).center.dx, closeTo(list.center.dx, 1));
        expect(
          paragraph
              .getBoxesForSelection(
                const TextSelection(baseOffset: 0, extentOffset: 11),
              )
              .map((box) => box.top)
              .toSet(),
          hasLength(1),
        );
        final question = tester.getRect(
          find
              .ancestor(of: find.text('Q1?'), matching: find.byType(Container))
              .first,
        );
        expect(question.right, closeTo(list.right, 1));
        expect(question.top, greaterThanOrEqualTo(tester.getRect(day).bottom));
        // The line and its gap, and no more.
        expect(question.top - tester.getRect(day).top, lessThan(40));
      });
    }
  });

  testWidgets('a chat without its word offers no new word', (tester) async {
    final provider = await loadedProvider(tester);
    await tester.runAsync(
      () => provider.addAiDiscussionMessage(
        'v-apple:new',
        const AiDiscussionMessage(
          role: 'assistant',
          content: '```yaml\nnew_word:\n  ko: "사과"\n  en: "apology"\n```\n',
        ),
      ),
    );
    await openDialog(tester, provider);

    expect(find.textContaining('as a new word'), findsNothing);
  });

  group('the question-offer log (#340)', () {
    setUp(() => QuestionLog.enabled = true);
    tearDown(() => QuestionLog.enabled = true);
    const origin = 'Is "사과" Sino-Korean (Hanja) or native Korean?';
    final more = find.text(AiDiscussionDialog.moreQuestionsLabel);
    final sheet = find.byType(AllQuestionsSheet);

    /// The log as saved, once the writes under way have landed.
    Future<List<QuestionOfferEntry>> savedLog(WidgetTester tester) async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      return (await tester.runAsync(StorageService.loadQuestionLog))!;
    }

    /// The labels of the question chips, in order, More… left out.
    List<String> chipLabels(WidgetTester tester) => [
      for (final chip in tester.widgetList<AiQuestionChip>(
        find.byType(AiQuestionChip),
      ))
        if (chip.label != AiDiscussionDialog.moreQuestionsLabel) chip.label,
    ];

    testWidgets('a chip sent as it is: what was shown, and its position', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final vocab = provider.lessons.single.vocabularies.single;
      await openDialog(tester, provider, vocab: vocab);
      final labels = chipLabels(tester);

      await tester.tap(find.text(mnemonic));
      await tester.pump();
      await send(tester, provider);

      final entry = (await savedLog(tester)).single;
      expect(entry.discussionId, 'v-apple:new');
      expect(entry.turn, 0);
      expect(entry.language, 'ko');
      expect(entry.scope, TypedQuestionScope.word);
      expect(entry.wordId, 'v-apple');
      expect(entry.lessonId, isNull);
      expect(entry.outcome, QuestionOfferOutcome.chip);
      expect(entry.chip, labels.indexOf(mnemonic));
      expect(entry.morePicked, isNull);
      expect(entry.panelOpened, isNull);
      expect(entry.moreOffered, more.evaluate().isNotEmpty);
      expect(entry.moreOpened, 0);
      expect(entry.shown, hasLength(labels.length));
      expect(entry.shown.map((chip) => chip.kind).toSet(), {
        OfferedChipKind.fixed,
      });
      // Counted before this tap, so none yet.
      expect(entry.shown.map((chip) => chip.recent).toSet(), {0});
      expect(
        entry.shown[entry.chip!].template,
        AiQuestionSuggestions.mnemonic('{word}'),
      );
    });

    testWidgets('a pick from More… sent as it is: the times opened and its '
        'position there', (tester) async {
      final provider = await loadedProvider(tester);
      await openDialog(tester, provider);

      // Opened once and closed with nothing picked, then again.
      await tester.tap(more);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      await tester.tap(more);
      await tester.pumpAndSettle();
      final listed = [
        for (final tile in tester.widgetList<ListTile>(
          find.descendant(of: sheet, matching: find.byType(ListTile)),
        ))
          (tile.title! as Text).data,
      ];
      await tester.tap(find.descendant(of: sheet, matching: find.text(origin)));
      await tester.pumpAndSettle();
      await send(tester, provider);

      final entry = (await savedLog(tester)).single;
      expect(entry.outcome, QuestionOfferOutcome.sheet);
      expect(entry.moreOffered, isTrue);
      expect(entry.moreOpened, 2);
      expect(entry.morePicked, listed.indexOf(origin));
      expect(entry.chip, isNull);
    });

    testWidgets('a chip changed before it is sent is edited', (tester) async {
      final provider = await loadedProvider(tester);
      await openDialog(tester, provider);
      final labels = chipLabels(tester);

      await tester.tap(find.text(mnemonic));
      await tester.pump();
      await tester.enterText(
        find.byType(TextField),
        'Give me a short mnemonic for "사과".',
      );
      await send(tester, provider);

      final edited = (await savedLog(tester)).single;
      expect(edited.outcome, QuestionOfferOutcome.edited);
      expect(edited.chip, labels.indexOf(mnemonic));
    });

    testWidgets('a question of one\'s own, with chips showing, is typed', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      await openDialog(tester, provider);

      await tester.enterText(find.byType(TextField), 'Is it formal?');
      await send(tester, provider);

      final entry = (await savedLog(tester)).single;
      expect(entry.outcome, QuestionOfferOutcome.typed);
      expect(entry.chip, isNull);
      expect(entry.shown, isNotEmpty);
    });

    testWidgets('a chat closed with nothing sent is closed, with the chip '
        'picked', (tester) async {
      final provider = await loadedProvider(tester);
      await openDialog(tester, provider);
      final labels = chipLabels(tester);
      await tester.tap(find.text(mnemonic));
      await tester.pump();

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(AiDiscussionDialog), findsNothing);

      final entry = (await savedLog(tester)).single;
      expect(entry.outcome, QuestionOfferOutcome.closed);
      expect(entry.turn, 0);
      expect(entry.chip, labels.indexOf(mnemonic));
      expect(provider.getAiDiscussion('v-apple:new'), isEmpty);
    });

    testWidgets('a follow-up turn has its index, the AI\'s questions with '
        'their text, and whether the panel was open', (tester) async {
      const suggested = 'Is 사과 also used to say sorry?';
      final original = DeepSeekService.newClient;
      DeepSeekService.newClient = () => MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (body['stream'] == true) {
          final event = jsonEncode({
            'choices': [
              {
                'delta': {'content': '사과 means apple.'},
              },
            ],
          });
          return http.Response.bytes(
            utf8.encode('data: $event\n\ndata: [DONE]\n\n'),
            200,
          );
        }
        final content = jsonEncode({
          'questions': [suggested],
        });
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': content},
                  'finish_reason': 'stop',
                },
              ],
            }),
          ),
          200,
        );
      });
      addTearDown(() => DeepSeekService.newClient = original);
      final provider = await loadedProvider(tester);
      await openDialog(tester, provider);

      await tester.enterText(find.byType(TextField), 'What is it?');
      await send(tester, provider);
      for (var i = 0; i < 100 && find.text(suggested).evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();
      expect(find.text(suggested), findsOneWidget);
      if (find.text(suggested).hitTestable().evaluate().isEmpty) {
        await tester.tap(find.text('Suggested next questions'));
        await tester.pumpAndSettle();
      }
      final labels = chipLabels(tester);
      await tester.tap(find.text(suggested).hitTestable());
      await tester.pump();
      await tester.tap(find.byTooltip('Send question'));
      for (
        var i = 0;
        i < 100 &&
            provider
                    .getAiDiscussion('v-apple:new')
                    .where((m) => m.role == 'user')
                    .length <
                2;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }

      final log = await savedLog(tester);
      expect(log.map((entry) => entry.outcome), [
        QuestionOfferOutcome.typed,
        QuestionOfferOutcome.chip,
      ]);
      final followUp = log.last;
      expect(followUp.turn, 1);
      expect(followUp.panelOpened, isTrue);
      expect(followUp.chip, labels.indexOf(suggested));
      final chip = followUp.shown[followUp.chip!];
      expect(chip.kind, OfferedChipKind.ai);
      expect(chip.text, suggested);
      expect(chip.template, isNull);
    });

    testWidgets('nothing is recorded when the log is off', (tester) async {
      QuestionLog.enabled = false;
      final provider = await loadedProvider(tester);
      await openDialog(tester, provider);

      await tester.tap(find.text(mnemonic));
      await tester.pump();
      await send(tester, provider);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      expect(await savedLog(tester), isEmpty);
      // The tap is still counted: that is for every build.
      expect(provider.suggestedQuestionTaps, hasLength(1));
    });
  });

  group('closing with a typed question (#280)', () {
    testWidgets('Close with an empty field closes without asking', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      await openDialog(tester, provider);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      expect(find.text('Discard your question?'), findsNothing);
      expect(find.byType(AiDiscussionDialog), findsNothing);
    });

    testWidgets('a suggestion tapped and not changed is not a draft', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      await openDialog(tester, provider);
      await tester.tap(find.text(mnemonic));
      await tester.pump();

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      expect(find.text('Discard your question?'), findsNothing);
      expect(find.byType(AiDiscussionDialog), findsNothing);
    });

    testWidgets('Close with a typed question asks; Keep editing keeps it', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      await openDialog(tester, provider);
      await tester.enterText(find.byType(TextField), 'Is it formal?');
      await tester.pump();

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Discard your question?'), findsOneWidget);
      expect(
        find.text('The question you typed hasn\'t been sent.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();

      expect(find.byType(AiDiscussionDialog), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Is it formal?'), findsOneWidget);
    });

    testWidgets('a tap outside with a typed question asks, not closes', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      await openDialog(tester, provider);
      await tester.enterText(find.byType(TextField), 'Is it formal?');
      await tester.pump();

      // Above the chat, which sits at the bottom of the screen.
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      expect(find.byType(AiDiscussionDialog), findsOneWidget);
      expect(find.text('Discard your question?'), findsOneWidget);
    });

    testWidgets('Discard closes the chat', (tester) async {
      final provider = await loadedProvider(tester);
      await openDialog(tester, provider);
      await tester.enterText(find.byType(TextField), 'Is it formal?');
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();

      expect(find.byType(AiDiscussionDialog), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });
  });
}

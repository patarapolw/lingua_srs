import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/ai_discussion_message.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/suggested_question_tap.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/ai/ai_question_suggestions.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/services/audio/tts_voice.dart';
import 'package:lingua_srs/services/ai/new_word_suggestions.dart';
import 'package:lingua_srs/views/ai/ai_discussion_dialog.dart';
import 'package:lingua_srs/views/vocab/vocab_edit_dialog.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(setUpSecretStorage);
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
  Future<AppProvider> loadedProvider(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'lingua_srs_windows_legacy_migration_complete': true,
      'lingua_srs_lessons': '[]',
      'lingua_srs_sentences': '[]',
    });
    final provider = AppProvider();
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
  }) async {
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
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => AiDiscussionDialog(
                    discussionId: 'v-apple:new',
                    targetWord: '사과',
                    translation: 'apple',
                    targetLanguage: 'ko',
                    nativeLanguage: 'en',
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
    expect(provider.typedQuestions, isEmpty);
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
}

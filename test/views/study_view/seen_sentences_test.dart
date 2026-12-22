import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/services/audio/tts_voice.dart';
import 'package:lingua_srs/views/study_view.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/library_files.dart';
import '../../support/secret_storage_mock.dart';

/// Touches no audio plugin.
class _SilentAudioService extends ChangeNotifier implements AudioService {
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
      'lingua_srs_seen_sentences_test_',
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

  /// A study session of a Chinese lesson with one word that has two example
  /// sentences: a review, or with [preview], a preview.
  Future<AppProvider> openSession(
    WidgetTester tester, {
    bool preview = false,
  }) async {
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
    final lesson = (await tester.runAsync(
      () => provider.importYaml(
        '---\ntarget: zh-CN\nmeaning: en\nvocabulary:\n  nouns:\n'
        '    - target: 小狗\n      pinyin: xiǎogǒu\n      en: puppy\n'
        '      examples:\n'
        '        - zh: "我有**小狗**。"\n          en: "I have a puppy."\n'
        '        - zh: "**小狗**很安静。"\n          en: "The puppy is quiet."\n'
        '---\n# Lesson\n',
      ),
    ))!;
    final word = lesson.vocabularies.single;
    expect(word.sentenceIds, hasLength(2));
    for (final card in word.cards) {
      card.isEnabled = identical(card, word.cardTargetToNative);
    }

    tester.view.physicalSize = const Size(800, 1280);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppProvider>.value(value: provider),
          ChangeNotifierProvider<AudioService>(
            create: (_) => _SilentAudioService(),
          ),
        ],
        child: MaterialApp(
          home: StudyView(
            lessonId: lesson.id,
            previewCards: preview
                ? provider.getStudyQueue(lessonId: lesson.id, dueOnly: false)
                : null,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return provider;
  }

  Finder changeButton() => find.byWidgetPredicate(
    (widget) =>
        widget is IconButton &&
        (widget.tooltip?.startsWith('Change sentence') ?? false),
  );

  Future<void> showAnswer(WidgetTester tester) async {
    await tester.tap(find.textContaining('Show Answer'));
    await tester.pumpAndSettle();
  }

  /// How often each sentence was seen, most first.
  List<int> counts(AppProvider provider) => [
    for (final seen
        in provider.seenSentencesOf(provider.lessons.single.languageKey).values)
      seen.count,
  ]..sort((a, b) => b.compareTo(a));

  testWidgets('a card records its sentence once the answer is shown', (
    tester,
  ) async {
    final provider = await openSession(tester);

    // Only looked at from the front, a sentence isn't recorded.
    await tester.tap(changeButton());
    await tester.pumpAndSettle();
    expect(counts(provider), isEmpty);

    await showAnswer(tester);
    expect(counts(provider), [1]);
    final seen = provider.seenSentencesOf(provider.lessons.single.languageKey);
    final sentence = provider.getSentenceById(seen.keys.single)!;
    expect(
      find.textContaining(sentence.targetText, findRichText: true),
      findsOneWidget,
    );

    // The next one is recorded too; stepping back to the first doesn't
    // count it twice on the same card.
    await tester.tap(changeButton());
    await tester.pumpAndSettle();
    expect(counts(provider), [1, 1]);
    await tester.tap(changeButton());
    await tester.pumpAndSettle();
    expect(counts(provider), [1, 1]);
  });

  testWidgets('going back to a card does not count its sentence again', (
    tester,
  ) async {
    final provider = await openSession(tester);
    await showAnswer(tester);
    await tester.tap(find.textContaining('Good'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Undo Last Card'));
    await tester.pumpAndSettle();

    expect(changeButton(), findsOneWidget);
    expect(counts(provider), [1]);
  });

  testWidgets('a preview records nothing', (tester) async {
    final provider = await openSession(tester, preview: true);
    await showAnswer(tester);

    expect(changeButton(), findsOneWidget);
    expect(counts(provider), isEmpty);
  });
}

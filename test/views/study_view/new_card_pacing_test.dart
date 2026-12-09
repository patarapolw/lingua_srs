import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/services/audio/tts_voice.dart';
import 'package:lingua_srs/views/study_view.dart';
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

VocabItem newVocab(String name) =>
    VocabItem(targetWord: name, translation: name, pos: 'nouns');

/// Seen, and due since yesterday.
VocabItem dueVocab(String name) => VocabItem(
  targetWord: name,
  translation: name,
  pos: 'nouns',
  cardTargetToNative: SrsCard(
    direction: CardDirection.targetToNative,
    status: SrsStatus.review,
    interval: 6,
    repetitions: 2,
    dueDate: DateTime.now().subtract(const Duration(days: 1)),
    introducedAt: DateTime.now().subtract(const Duration(days: 10)),
  ),
);

Lesson lessonWith(String title, List<VocabItem> vocab) =>
    Lesson(targetLanguage: 'ko', title: title)..vocabularies.addAll(vocab);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(setUpSecretStorage);
  keepLibraryInPreferences();

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory storageDirectory;
  setUp(() {
    storageDirectory = Directory.systemTemp.createTempSync(
      'lingua_srs_new_card_pacing_test_',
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
    expect(provider.isLoading, isFalse, reason: 'provider never loaded');
    provider.lessons.clear();
    return provider;
  }

  /// Uses up the day's lead-in: ten reviews of seen cards of another lesson
  /// in the same language, done before the review is opened.
  Future<void> reviewTenToday(WidgetTester tester, AppProvider provider) async {
    final earlier = lessonWith('Earlier', [
      for (var i = 0; i < 10; i++) dueVocab('앞$i'),
    ]);
    provider.lessons.add(earlier);
    await tester.runAsync(() async {
      for (final vocab in earlier.vocabularies) {
        await provider.recordCardReview(
          vocab.cardTargetToNative,
          SrsRating.good,
          language: earlier.languageKey,
        );
      }
    });
    expect(provider.newCardLeadInFor(lessonId: earlier.id), 0);
  }

  Future<void> openReview(
    WidgetTester tester,
    AppProvider provider,
    Lesson lesson,
  ) async {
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
  }

  Future<void> answer(WidgetTester tester, String rating) async {
    await tester.tap(find.textContaining('Show Answer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(rating));
    await tester.pumpAndSettle();
  }

  bool onNewCard() => find.text('NEW').evaluate().isNotEmpty;

  // 8 due and 2 new cards, with the day's lead-in already used up. At even
  // spacing the first new card is the 4th and the second the 8th.
  Lesson eightDueTwoNew() => lessonWith('Pacing', [
    for (var i = 0; i < 8; i++) dueVocab('복습$i'),
    for (var i = 0; i < 2; i++) newVocab('새$i'),
  ]);

  testWidgets('a later review of the day opens on a seen card', (tester) async {
    final provider = await loadedProvider(tester);
    await reviewTenToday(tester, provider);
    final lesson = lessonWith('Later', [
      dueVocab('복습'),
      for (var i = 0; i < 5; i++) newVocab('새$i'),
    ]);
    provider.lessons.add(lesson);

    await openReview(tester, provider, lesson);

    expect(find.textContaining('Show Answer'), findsOneWidget);
    expect(onNewCard(), isFalse, reason: 'a seen card first');
    await answer(tester, 'Good');
    expect(onNewCard(), isTrue);
  });

  testWidgets('right answers bring new cards sooner', (tester) async {
    final provider = await loadedProvider(tester);
    await reviewTenToday(tester, provider);
    final lesson = eightDueTwoNew();
    provider.lessons.add(lesson);

    await openReview(tester, provider, lesson);
    final newAt = <int>[];
    for (var i = 0; i < 6; i++) {
      if (onNewCard()) newAt.add(i);
      await answer(tester, 'Good');
    }

    expect(newAt, [3, 5], reason: 'the second one 2 cards early');
  });

  testWidgets('wrong answers push new cards back', (tester) async {
    final provider = await loadedProvider(tester);
    await reviewTenToday(tester, provider);
    final lesson = eightDueTwoNew();
    provider.lessons.add(lesson);

    await openReview(tester, provider, lesson);
    for (var i = 0; i < 3; i++) {
      expect(onNewCard(), isFalse);
      await answer(tester, 'Again');
    }

    expect(onNewCard(), isFalse, reason: 'the 4th card at even spacing');
  });

  testWidgets(
    'new cards started in a lesson\'s review make the review of every lesson '
    'start there (#225)',
    (tester) async {
      final provider = await loadedProvider(tester);
      final top = lessonWith('Top', [newVocab('위')]);
      final second = lessonWith('Second', [newVocab('둘'), newVocab('셋')]);
      provider.lessons.addAll([top, second]);
      String firstNewLesson() => provider
          .getStudyQueue()
          .firstWhere((item) => item.card.isNewCard)
          .lesson
          .title;
      expect(firstNewLesson(), 'Top');

      await openReview(tester, provider, second);
      expect(onNewCard(), isTrue);
      await answer(tester, 'Good');
      // Lets the rating's saves end.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));

      expect(firstNewLesson(), 'Second');
    },
  );
}

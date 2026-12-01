import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/audio_service.dart';
import 'package:lingua_srs/services/tts_voice.dart';
import 'package:lingua_srs/views/lesson_list_view.dart';
import 'package:lingua_srs/views/study_view.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'secret_storage_mock.dart';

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

/// A review left at [leftAt] holding [cards].
class _FakeLeftReview implements LeftReview {
  _FakeLeftReview(this.leftAt, this.cards);
  @override
  final DateTime leftAt;
  @override
  final List<SrsCard> cards;
  @override
  String get kind => 'review';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(setUpSecretStorage);
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory storageDirectory;

  setUp(() {
    storageDirectory = Directory.systemTemp.createTempSync(
      'lingua_srs_lesson_list_undo_test_',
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

  Future<AppProvider> loadedProvider(
    WidgetTester tester, {
    bool restart = false,
  }) async {
    // A restart keeps what the previous provider saved.
    if (!restart) {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
      });
    }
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

  /// Imports a lesson of [words] new nouns, studied one way only.
  Future<Lesson> seedLesson(
    WidgetTester tester,
    AppProvider provider,
    int words,
  ) async {
    final entries = [
      for (var i = 0; i < words; i++) '    - ko: 단어$i\n      en: word $i',
    ].join('\n');
    final yaml = '---\nvocabulary:\n  nouns:\n$entries\n---\n# Lesson\n';
    final lesson = (await tester.runAsync(() => provider.importYaml(yaml)))!;
    for (final vocab in lesson.vocabularies) {
      vocab.cardNativeToTarget.isEnabled = false;
    }
    return lesson;
  }

  Future<void> pumpLessonList(WidgetTester tester, AppProvider provider) async {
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
        child: const MaterialApp(home: LessonListView()),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> startStudy(WidgetTester tester) async {
    await tester.tap(
      find.ancestor(
        of: find.byIcon(Icons.bolt_rounded),
        matching: find.byWidgetPredicate((widget) => widget is FilledButton),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(StudyView), findsOneWidget);
  }

  Future<void> rateGood(WidgetTester tester) async {
    await tester.tap(find.textContaining('Show Answer'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Good'));
    await tester.pumpAndSettle();
  }

  Future<void> openMoreOptions(WidgetTester tester) async {
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
  }

  Future<void> pressCtrlZ(WidgetTester tester) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
  }

  testWidgets('Undo is offered, disabled, when there is nothing to undo', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    await pumpLessonList(tester, provider);
    await openMoreOptions(tester);

    final item = tester.widget<PopupMenuItem<String>>(
      find.widgetWithText(PopupMenuItem<String>, 'Undo'),
    );
    expect(item.enabled, isFalse);
    expect(find.textContaining('Merge history'), findsNothing);
  });

  testWidgets(
    'a finished review is reopened from the ⋮ menu, its card undone',
    (tester) async {
      final provider = await loadedProvider(tester);
      final lesson = await seedLesson(tester, provider, 1);
      final card = lesson.vocabularies.single.cardTargetToNative;
      await pumpLessonList(tester, provider);
      await startStudy(tester);
      await rateGood(tester);
      expect(find.text('Session Complete!'), findsOneWidget);
      expect(card.isNewCard, isFalse);

      await tester.tap(find.text('Back to Lessons'));
      await tester.pumpAndSettle();
      expect(find.byType(StudyView), findsNothing);

      await openMoreOptions(tester);
      await tester.tap(find.text('Undo: back to review'));
      await tester.pumpAndSettle();

      // Back where it was left, with its undo history.
      expect(find.byType(StudyView), findsOneWidget);
      expect(find.text('Session Complete!'), findsOneWidget);
      await tester.tap(find.textContaining('Undo Last Card'));
      await tester.pumpAndSettle();
      expect(card.isNewCard, isTrue);
      expect(find.textContaining('Good'), findsWidgets);
    },
  );

  testWidgets('a review left midway is reopened where it was with Ctrl+Z', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final lesson = await seedLesson(tester, provider, 2);
    final cards = [
      for (final vocab in lesson.vocabularies) vocab.cardTargetToNative,
    ];
    await pumpLessonList(tester, provider);
    await startStudy(tester);
    await rateGood(tester);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(find.byType(StudyView), findsNothing);
    expect(cards.where((card) => card.isNewCard), hasLength(1));

    await pressCtrlZ(tester);

    // On the second card, not yet answered, with the first still undoable.
    expect(find.byType(StudyView), findsOneWidget);
    expect(find.textContaining('Show Answer'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.undo))
          .onPressed,
      isNotNull,
    );
    expect(provider.leftReview, isNull, reason: 'taken by the open review');
  });

  testWidgets('leaving a review with nothing done keeps nothing to undo', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    await seedLesson(tester, provider, 2);
    await pumpLessonList(tester, provider);
    await startStudy(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.byType(StudyView), findsNothing);
    expect(provider.leftReview, isNull);
    expect(lessonListUndo(provider), isNull);
  });

  testWidgets('a left Recent Mistakes session is named as such', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final lesson = await seedLesson(tester, provider, 1);
    final card = lesson.vocabularies.single.cardTargetToNative;
    card
      ..status = SrsStatus.review
      ..lastMistakeDate = DateTime.now().subtract(const Duration(hours: 1))
      ..lastRating = SrsRating.again;
    expect(card.hasRecentMistake, isTrue);
    await pumpLessonList(tester, provider);

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => const StudyView(recentMistakesOnly: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await rateGood(tester);
    navigator.pop();
    await tester.pumpAndSettle();

    expect(provider.leftReview?.kind, 'Recent Mistakes');
    await openMoreOptions(tester);
    expect(find.text('Undo: back to Recent Mistakes'), findsOneWidget);
  });

  test('leftReviewKind names each kind of session', () {
    String kind({
      bool mistakes = false,
      bool preview = false,
      CramMode? cram,
    }) => leftReviewKind(
      recentMistakesOnly: mistakes,
      preview: preview,
      cramMode: cram,
    );
    expect(kind(), 'review');
    expect(kind(mistakes: true), 'Recent Mistakes');
    expect(kind(preview: true), 'preview');
    expect(kind(cram: CramMode.practice), 'cram');
    expect(kind(cram: CramMode.reschedule), 'cram');
    expect(kind(cram: CramMode.learnNew), 'Learn New Words');
  });

  testWidgets(
    'after a restart, a merge before the left review is not offered',
    (tester) async {
      final provider = await loadedProvider(tester);
      final lesson = await seedLesson(tester, provider, 2);
      final [survivor, absorbed] = lesson.vocabularies;
      final merge = (await tester.runAsync(
        () => provider.mergeVocab(
          survivorId: survivor.id,
          absorbedIds: [absorbed.id],
        ),
      ))!;
      provider.leftReview = _FakeLeftReview(
        merge.createdAt.add(const Duration(seconds: 1)),
        [survivor.cardTargetToNative],
      );
      // Let the save finish.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );

      final restarted = await loadedProvider(tester, restart: true);
      expect(restarted.mergeHistory.single.id, merge.id);
      expect(restarted.leftReview, isNull);
      expect(restarted.lastReviewLeftAt, isNotNull);
      expect(lessonListUndo(restarted), isNull);

      await pumpLessonList(tester, restarted);
      await openMoreOptions(tester);
      expect(find.textContaining('Undo merge'), findsNothing);
      final item = tester.widget<PopupMenuItem<String>>(
        find.widgetWithText(PopupMenuItem<String>, 'Undo'),
      );
      expect(item.enabled, isFalse);
    },
  );

  testWidgets(
    'a merge after the left review is still offered after a restart',
    (tester) async {
      final provider = await loadedProvider(tester);
      final lesson = await seedLesson(tester, provider, 2);
      final [survivor, absorbed] = lesson.vocabularies;
      provider.leftReview = _FakeLeftReview(
        DateTime.now().subtract(const Duration(minutes: 1)),
        [survivor.cardTargetToNative],
      );
      final merge = (await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        return provider.mergeVocab(
          survivorId: survivor.id,
          absorbedIds: [absorbed.id],
        );
      }))!;

      final restarted = await loadedProvider(tester, restart: true);
      expect(lessonListUndo(restarted)?.merge?.id, merge.id);
    },
  );

  testWidgets('a reopened review left with everything undone gives Undo back '
      'to the merge', (tester) async {
    final provider = await loadedProvider(tester);
    final lesson = await seedLesson(tester, provider, 4);
    final merge = (await tester.runAsync(
      () => provider.mergeVocab(
        survivorId: lesson.vocabularies[2].id,
        absorbedIds: [lesson.vocabularies[3].id],
      ),
    ))!;
    await pumpLessonList(tester, provider);
    await startStudy(tester);
    await rateGood(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(lessonListUndo(provider)?.label, 'Undo: back to review');

    await pressCtrlZ(tester);
    expect(find.byType(StudyView), findsOneWidget);
    await tester.tap(find.widgetWithIcon(IconButton, Icons.undo));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    if (find.text('Leave').evaluate().isNotEmpty) {
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
    }
    expect(find.byType(StudyView), findsNothing);

    expect(provider.leftReview, isNull);
    expect(provider.lastReviewLeftAt, isNull);
    expect(lessonListUndo(provider)?.merge?.id, merge.id);
  });

  group('lessonListUndo', () {
    testWidgets('takes the newer of the left review and the newest merge', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final lesson = await seedLesson(tester, provider, 2);
      final [survivor, absorbed] = lesson.vocabularies;
      final card = survivor.cardTargetToNative;
      final merge = (await tester.runAsync(
        () => provider.mergeVocab(
          survivorId: survivor.id,
          absorbedIds: [absorbed.id],
        ),
      ))!;

      provider.leftReview = _FakeLeftReview(
        merge.createdAt.add(const Duration(seconds: 1)),
        [card],
      );
      expect(lessonListUndo(provider)?.review, isNotNull);
      expect(lessonListUndo(provider)?.label, 'Undo: back to review');

      provider.leftReview = _FakeLeftReview(
        merge.createdAt.subtract(const Duration(seconds: 1)),
        [card],
      );
      expect(lessonListUndo(provider)?.merge?.id, merge.id);
      expect(lessonListUndo(provider)?.label, 'Undo merge: ${merge.label}');
    });

    testWidgets('drops a left review whose cards are no longer the app\'s', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final lesson = await seedLesson(tester, provider, 1);
      final card = lesson.vocabularies.single.cardTargetToNative;

      provider.leftReview = _FakeLeftReview(DateTime.now(), [card]);
      expect(provider.leftReview, isNotNull);

      // A copy, as a reload or sync would make, is not the same card.
      final copy = SrsCard.fromJson(card.toJson());
      provider.leftReview = _FakeLeftReview(DateTime.now(), [card, copy]);
      expect(provider.leftReview, isNull);
      expect(lessonListUndo(provider), isNull);
    });
  });
}

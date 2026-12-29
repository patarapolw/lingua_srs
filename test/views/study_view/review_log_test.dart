import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/review_log_entry.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/services/audio/tts_voice.dart';
import 'package:lingua_srs/services/study/review_log.dart';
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
  setUp(() => ReviewLog.enabled = true);

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory storageDirectory;

  setUp(() {
    storageDirectory = Directory.systemTemp.createTempSync(
      'lingua_srs_review_log_view_test_',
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

  /// A study session over two new Korean words, one direction each: a
  /// review, or with [cramMode], [recentMistakes] or [preview], practice.
  Future<AppProvider> openSession(
    WidgetTester tester, {
    CramMode? cramMode,
    bool recentMistakes = false,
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
        '---\nvocabulary:\n  nouns:\n    - ko: 단어\n      en: word\n'
        '    - ko: 문장\n      en: sentence\n---\n# Lesson\n',
      ),
    ))!;
    for (final vocab in lesson.vocabularies) {
      vocab.cardNativeToTarget.isEnabled = false;
      if (recentMistakes) {
        vocab.cardTargetToNative
          ..lastMistakeDate = DateTime.now()
          ..lastRating = SrsRating.again;
      }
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
            cramMode: cramMode,
            recentMistakesOnly: recentMistakes,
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

  testWidgets('a rating is logged with its word, session and answer times', (
    tester,
  ) async {
    final provider = await openSession(tester);
    for (final word in provider.lessons.single.vocabularies) {
      word.cardTargetToNative.backNotes = 'a note';
    }

    await tester.tap(find.textContaining('Show Answer'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Good'));
    await tester.pumpAndSettle();

    final entry = provider.reviewLog.single;
    final words = provider.lessons.single.vocabularies;
    expect(
      words.map((word) => word.cardTargetToNative.id),
      contains(entry.cardId),
    );
    expect(
      entry.wordId,
      words.firstWhere((w) => w.cardTargetToNative.id == entry.cardId).id,
    );
    expect(entry.session, ReviewSessionKind.review);
    expect(entry.rating, SrsRating.good);
    expect(entry.before!.status, SrsStatus.isNew);
    expect(entry.after.interval, 1);
    expect(entry.thinkMs, isNotNull);
    expect(entry.answerMs, isNotNull);
    expect(entry.help!.toJson(), {'hint': 0, 'notes': 6, 'examples': 0});
  });

  testWidgets('re-rating an answered card changes its entry', (tester) async {
    final provider = await openSession(tester);

    await tester.tap(find.textContaining('Show Answer'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Good'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Again'));
    await tester.pumpAndSettle();

    final entry = provider.reviewLog.single;
    expect(entry.rating, SrsRating.again);
    expect(entry.after.lapses, 0); // the card was new: no lapse (#424)
    expect(entry.after.interval, 0);
  });

  testWidgets('undo removes the entry, and rating again logs it once', (
    tester,
  ) async {
    final provider = await openSession(tester);

    await tester.tap(find.textContaining('Show Answer'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Good'));
    await tester.pumpAndSettle();
    expect(provider.reviewLog, hasLength(1));

    await tester.tap(
      find.byWidgetPredicate(
        (widget) =>
            widget is IconButton && (widget.tooltip ?? '').startsWith('Undo'),
      ),
    );
    await tester.pumpAndSettle();
    expect(provider.reviewLog, isEmpty);

    await tester.tap(find.textContaining('Again'));
    await tester.pumpAndSettle();
    final entry = provider.reviewLog.single;
    expect(entry.rating, SrsRating.again);
    // Undo showed the answer at once, so there is nothing to time.
    expect(entry.thinkMs, isNull);
  });

  Future<void> showAndRate(WidgetTester tester, String rating) async {
    await tester.tap(find.textContaining('Show Answer'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(rating));
    await tester.pumpAndSettle();
  }

  Future<void> tapUndo(WidgetTester tester) async {
    await tester.tap(
      find.byWidgetPredicate(
        (widget) =>
            widget is IconButton && (widget.tooltip ?? '').startsWith('Undo'),
      ),
    );
    await tester.pumpAndSettle();
    // Lets the snack bar saying what was undone, over the rating buttons, go.
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  }

  /// Rates the first card Again, the second [secondRating], and the first
  /// again, when it comes back, Good.
  Future<void> rateWithRepeat(
    WidgetTester tester, {
    String secondRating = 'Good',
  }) async {
    await showAndRate(tester, 'Again');
    await showAndRate(tester, secondRating);
    await showAndRate(tester, 'Good');
  }

  group('a repeat after Again (#339)', () {
    testWidgets('adds one entry marked as not scheduled', (tester) async {
      final provider = await openSession(tester);

      await showAndRate(tester, 'Again');
      final failed = provider.reviewLog.single;
      final cardAfterAgain = provider.lessons.single.vocabularies
          .firstWhere((w) => w.cardTargetToNative.id == failed.cardId)
          .cardTargetToNative
          .toJson();
      await showAndRate(tester, 'Good');
      await showAndRate(tester, 'Good');

      expect(provider.reviewLog, hasLength(3));
      expect(provider.reviewLog.take(2).map((e) => e.scheduled), [true, true]);
      final repeat = provider.reviewLog.last;
      expect(repeat.scheduled, isFalse);
      expect(repeat.toJson()['scheduled'], false);
      expect(repeat.cardId, failed.cardId);
      expect(repeat.wordId, failed.wordId);
      expect(repeat.rating, SrsRating.good);
      expect(repeat.session, ReviewSessionKind.review);
      expect(repeat.lastReviewed, failed.at);
      expect(repeat.before!.toJson(), failed.after.toJson());
      expect(repeat.after.toJson(), failed.after.toJson());
      expect(repeat.thinkMs, isNotNull);
      expect(repeat.answerMs, isNotNull);
      // The repeat leaves the card and the counts alone.
      final card = provider.lessons.single.vocabularies
          .firstWhere((w) => w.cardTargetToNative.id == failed.cardId)
          .cardTargetToNative;
      expect(card.toJson(), cardAfterAgain);
      expect(provider.dailyReviewCounts.values.single, 2);
    });

    testWidgets('undo removes its entry, and rating it again logs it once', (
      tester,
    ) async {
      final provider = await openSession(tester);
      // Both cards come back, so the session goes on after the first repeat.
      await rateWithRepeat(tester, secondRating: 'Again');
      expect(provider.reviewLog, hasLength(3));

      await tapUndo(tester);
      expect(provider.reviewLog, hasLength(2));
      expect(provider.reviewLog.every((e) => e.scheduled), isTrue);
      expect(provider.dailyReviewCounts.values.single, 2);

      await tester.tap(find.textContaining('Again'));
      await tester.pumpAndSettle();
      expect(provider.reviewLog, hasLength(3));
      expect(provider.reviewLog.last.scheduled, isFalse);
      expect(provider.reviewLog.last.rating, SrsRating.again);
    });

    testWidgets('re-rating replaces its entry', (tester) async {
      final provider = await openSession(tester);
      await rateWithRepeat(tester, secondRating: 'Again');
      final repeatAt = provider.reviewLog.last.at;

      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Again'));
      await tester.pumpAndSettle();

      expect(provider.reviewLog, hasLength(3));
      final repeat = provider.reviewLog.last;
      expect(repeat.at, repeatAt);
      expect(repeat.rating, SrsRating.again);
      expect(repeat.scheduled, isFalse);
      expect(provider.dailyReviewCounts.values.single, 2);
    });

    testWidgets('is not logged when the log is off', (tester) async {
      ReviewLog.enabled = false;
      addTearDown(() => ReviewLog.enabled = true);
      final provider = await openSession(tester);
      await rateWithRepeat(tester);
      expect(provider.reviewLog, isEmpty);
    });
  });

  group('practice logs nothing, repeats included', () {
    testWidgets('Cram (Practice Only)', (tester) async {
      final provider = await openSession(tester, cramMode: CramMode.practice);
      await rateWithRepeat(tester);
      expect(provider.reviewLog, isEmpty);
    });

    testWidgets('Recent Mistakes', (tester) async {
      final provider = await openSession(tester, recentMistakes: true);
      await rateWithRepeat(tester);
      expect(provider.reviewLog, isEmpty);
    });

    testWidgets('a preview', (tester) async {
      final provider = await openSession(tester, preview: true);
      await rateWithRepeat(tester);
      expect(provider.reviewLog, isEmpty);
    });
  });

  testWidgets('nothing is logged when the log is off', (tester) async {
    ReviewLog.enabled = false;
    addTearDown(() => ReviewLog.enabled = true);
    final provider = await openSession(tester);

    await tester.tap(find.textContaining('Show Answer'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Good'));
    await tester.pumpAndSettle();

    expect(provider.reviewLog, isEmpty);
    expect(provider.dailyReviewCounts.values.single, 1);
  });
}

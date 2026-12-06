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
import 'package:lingua_srs/services/study/srs_service.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(setUpSecretStorage);
  keepLibraryInPreferences();

  group('resetProgress on one card', () {
    test('leaves the other direction of the same vocab untouched', () {
      final vocab = VocabItem(
        targetWord: '배',
        translation: 'pear',
        pos: 'nouns',
      );
      SrsService.processReview(vocab.cardTargetToNative, SrsRating.good);
      SrsService.processReview(vocab.cardNativeToTarget, SrsRating.good);
      final otherInterval = vocab.cardNativeToTarget.interval;
      final otherRepetitions = vocab.cardNativeToTarget.repetitions;

      vocab.cardTargetToNative.resetProgress();

      expect(vocab.cardTargetToNative.status, SrsStatus.isNew);
      expect(vocab.cardTargetToNative.repetitions, 0);
      expect(vocab.cardTargetToNative.lastReviewed, isNull);
      expect(vocab.cardTargetToNative.introducedAt, isNull);
      expect(vocab.cardNativeToTarget.status, isNot(SrsStatus.isNew));
      expect(vocab.cardNativeToTarget.interval, otherInterval);
      expect(vocab.cardNativeToTarget.repetitions, otherRepetitions);
    });
  });

  group('Reset card during review', () {
    const pathProviderChannel = MethodChannel(
      'plugins.flutter.io/path_provider',
    );
    late Directory storageDirectory;

    setUp(() {
      storageDirectory = Directory.systemTemp.createTempSync(
        'lingua_srs_card_reset_test_',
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
      return provider;
    }

    /// One lesson with one noun. Only KO ➔ EN is studied; it is either due
    /// (learned a while ago) or still new.
    Future<({Lesson lesson, VocabItem vocab})> seed(
      WidgetTester tester,
      AppProvider provider, {
      required bool due,
    }) async {
      const yaml =
          '---\nvocabulary:\n  nouns:\n    - ko: 단어\n      en: word\n---\n'
          '# Lesson\n';
      final lesson = (await tester.runAsync(() => provider.importYaml(yaml)))!;
      final vocab = lesson.vocabularies.single;
      vocab.cardNativeToTarget.isEnabled = false;
      if (due) {
        final card = vocab.cardTargetToNative;
        SrsService.processReview(card, SrsRating.good);
        SrsService.processReview(card, SrsRating.good);
        card.dueDate = DateTime.now().subtract(const Duration(days: 1));
      }
      return (lesson: lesson, vocab: vocab);
    }

    Future<void> openStudy(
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

    Future<void> reveal(WidgetTester tester) async {
      await tester.tap(find.textContaining('Show Answer'));
      await tester.pumpAndSettle();
    }

    Future<void> openMenu(WidgetTester tester) async {
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
    }

    Finder resetMenuItem() =>
        find.widgetWithText(PopupMenuItem<String>, 'Reset to New');

    bool resetEnabled(WidgetTester tester) =>
        tester.widget<PopupMenuItem<String>>(resetMenuItem()).enabled;

    testWidgets('provider.resetCardSrs resets only that card and notifies', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final seeded = await seed(tester, provider, due: true);
      final other = seeded.vocab.cardNativeToTarget;
      SrsService.processReview(other, SrsRating.good);
      final otherRepetitions = other.repetitions;
      var notified = 0;
      provider.addListener(() => notified++);

      await tester.runAsync(
        () => provider.resetCardSrs(seeded.vocab.cardTargetToNative),
      );

      expect(seeded.vocab.cardTargetToNative.status, SrsStatus.isNew);
      expect(seeded.vocab.cardTargetToNative.repetitions, 0);
      expect(other.repetitions, otherRepetitions);
      expect(notified, greaterThan(0));
    });

    testWidgets('the menu item is disabled until the answer is shown', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final seeded = await seed(tester, provider, due: true);
      await openStudy(tester, provider, seeded.lesson);

      await openMenu(tester);
      expect(resetEnabled(tester), isFalse);
    });

    testWidgets('the menu item is disabled for a card that is still New', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final seeded = await seed(tester, provider, due: false);
      await openStudy(tester, provider, seeded.lesson);
      await reveal(tester);

      await openMenu(tester);
      expect(resetEnabled(tester), isFalse);
    });

    /// One lesson with two due nouns, studied KO ➔ EN only.
    Future<({Lesson lesson, List<VocabItem> vocabs})> seedTwoDue(
      WidgetTester tester,
      AppProvider provider,
    ) async {
      const yaml =
          '---\nvocabulary:\n  nouns:\n    - ko: 하나\n      en: one\n'
          '    - ko: 둘\n      en: two\n---\n# Lesson\n';
      final lesson = (await tester.runAsync(() => provider.importYaml(yaml)))!;
      for (final vocab in lesson.vocabularies) {
        vocab.cardNativeToTarget.isEnabled = false;
        final card = vocab.cardTargetToNative;
        SrsService.processReview(card, SrsRating.good);
        SrsService.processReview(card, SrsRating.good);
        card.dueDate = DateTime.now().subtract(const Duration(days: 1));
      }
      return (lesson: lesson, vocabs: lesson.vocabularies);
    }

    testWidgets('reset resets the card and moves to the next, like suspend', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final seeded = await seedTwoDue(tester, provider);
      await openStudy(tester, provider, seeded.lesson);
      final shown = seeded.vocabs.firstWhere(
        (v) => find.text(v.targetWord).evaluate().isNotEmpty,
      );
      final other = seeded.vocabs.firstWhere((v) => v != shown);
      await reveal(tester);

      await openMenu(tester);
      await tester.tap(resetMenuItem());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset to New'));
      await tester.pumpAndSettle();

      final card = shown.cardTargetToNative;
      expect(card.status, SrsStatus.isNew);
      expect(card.repetitions, 0);
      // The next card is up, unrevealed.
      expect(find.text(other.targetWord), findsWidgets);
      expect(find.text(shown.targetWord), findsNothing);
      expect(find.textContaining('Show Answer'), findsOneWidget);
      expect(find.text('NEW'), findsNothing);
      // Like a suspend: the card is left behind in place, unrated, out of
      // the count, and does not come back as a new card this session.
      expect(find.textContaining('(1/1)'), findsOneWidget);
      expect(find.text('✓ 0'), findsOneWidget);
      expect(find.text('✗ 0'), findsOneWidget);

      // Going back shows it, with nothing to rate.
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      expect(find.text(shown.targetWord), findsWidgets);
      expect(find.text('Reset to New'), findsOneWidget);
      expect(find.textContaining('Good'), findsNothing);
      expect(card.status, SrsStatus.isNew);
    });

    testWidgets('undo after reset restores the card and its place', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final seeded = await seedTwoDue(tester, provider);
      await openStudy(tester, provider, seeded.lesson);
      final shown = seeded.vocabs.firstWhere(
        (v) => find.text(v.targetWord).evaluate().isNotEmpty,
      );
      final card = shown.cardTargetToNative;
      final repetitions = card.repetitions;
      final interval = card.interval;
      final status = card.status;
      await reveal(tester);

      await openMenu(tester);
      await tester.tap(resetMenuItem());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset to New'));
      await tester.pumpAndSettle();
      expect(card.status, SrsStatus.isNew);

      await tester.tap(find.byIcon(Icons.undo));
      await tester.pumpAndSettle();

      expect(card.repetitions, repetitions);
      expect(card.interval, interval);
      expect(card.status, status);
      expect(find.text(shown.targetWord), findsWidgets);
    });

    testWidgets('cancelling leaves the card unchanged', (tester) async {
      final provider = await loadedProvider(tester);
      final seeded = await seed(tester, provider, due: true);
      final card = seeded.vocab.cardTargetToNative;
      final repetitions = card.repetitions;
      await openStudy(tester, provider, seeded.lesson);
      await reveal(tester);

      await openMenu(tester);
      await tester.tap(resetMenuItem());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(card.status, isNot(SrsStatus.isNew));
      expect(card.repetitions, repetitions);
      expect(find.text('NEW'), findsNothing);
    });
  });
}

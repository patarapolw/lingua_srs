import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/ai_discussion_message.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/ai/ai_discussion_search.dart';
import 'package:lingua_srs/services/ai/lesson_ai_prompt.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/views/ai/ai_discussion_dialog.dart';
import 'package:lingua_srs/views/ai/recent_ai_discussions_view.dart';
import 'package:lingua_srs/views/lesson/lesson_detail_view.dart';
import 'package:lingua_srs/views/vocab/vocab_edit_dialog.dart';
import 'package:provider/provider.dart';

import '../../support/app_harness.dart';

/// Opening a chat's word or lesson from the chat (#528).
void main() {
  setUpAppHarness();

  /// A provider with a Japanese lesson of one word, 寿司 (すし, sushi), a
  /// saved chat about the word and one about the lesson.
  Future<(AppProvider, Lesson)> withChats(WidgetTester tester) async {
    final provider = await loadedProvider(tester);
    final lesson = await seed(
      tester,
      provider,
      'Food',
      'nouns',
      '寿司',
      'sushi',
      reading: 'すし',
    );
    final message = AiDiscussionMessage(
      role: 'assistant',
      content: 'An answer.',
      createdAt: DateTime(2026, 12, 1, 12),
    );
    await tester.runAsync(() async {
      await provider.addAiDiscussionMessage(
        AiDiscussionIds.forVocab(only(lesson).id),
        message,
      );
      await provider.addAiDiscussionMessage(
        LessonAiPrompt.discussionId(lesson.id),
        message,
      );
    });
    return (provider, lesson);
  }

  /// Mounts [home] in a window of [size] at text scale [textScale].
  Future<void> pumpAt(
    WidgetTester tester,
    AppProvider provider,
    Widget home, {
    Size size = const Size(1200, 2400),
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppProvider>.value(value: provider),
          ChangeNotifierProvider<AudioService>(
            create: (_) => FakeAudioService(),
          ),
        ],
        child: MaterialApp(home: home),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Opens the chat of Recent Discussions titled [title].
  Future<void> openFromRecent(WidgetTester tester, String title) async {
    await tester.tap(
      find.descendant(of: find.byType(Card), matching: find.text(title)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AiDiscussionDialog), findsOneWidget);
  }

  Finder inChat(Finder finder) =>
      find.descendant(of: find.byType(AiDiscussionDialog), matching: finder);

  /// Opens the chat's More menu.
  Future<void> openMore(WidgetTester tester) async {
    await tester.tap(inChat(find.byTooltip('More')));
    await tester.pumpAndSettle();
    expect(find.text('AI settings'), findsOneWidget);
  }

  /// Closes the open More menu without picking an item.
  Future<void> closeMore(WidgetTester tester) async {
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();
  }

  /// Whether the chat's More menu offers to open its word and its lesson.
  Future<(bool, bool)> offers(WidgetTester tester) async {
    await openMore(tester);
    final offered = (
      find.text('Edit vocab').evaluate().isNotEmpty,
      find.text('Edit lesson').evaluate().isNotEmpty,
    );
    await closeMore(tester);
    return offered;
  }

  testWidgets('a word chat from Recent Discussions opens its word in the '
      'editor, and closing the editor returns to the chat', (tester) async {
    final (provider, lesson) = await withChats(tester);
    await pumpAt(tester, provider, const RecentAiDiscussionsView());
    await openFromRecent(tester, '寿司');

    await openMore(tester);
    expect(find.text('Edit lesson'), findsNothing);
    // It comes first in the menu.
    expect(
      tester.getTopLeft(find.text('Edit vocab')).dy,
      lessThan(tester.getTopLeft(find.text('AI settings')).dy),
    );
    await tester.tap(find.text('Edit vocab'));
    await tester.pumpAndSettle();

    final editor = tester.widget<VocabEditDialog>(find.byType(VocabEditDialog));
    expect(editor.vocab.id, only(lesson).id);
    expect(editor.vocab.reading, 'すし');
    expect(editor.lessonId, lesson.id);
    // It opens on top of the chat, which stays open under it.
    expect(find.byType(AiDiscussionDialog), findsOneWidget);

    // Android's system Back closes the editor.
    await tester.runAsync(() => tester.binding.handlePopRoute());
    await tester.pumpAndSettle();
    expect(find.byType(VocabEditDialog), findsNothing);
    expect(find.byType(AiDiscussionDialog), findsOneWidget);
  });

  testWidgets('a lesson chat from Recent Discussions opens its lesson, and '
      'Back returns to the chat', (tester) async {
    final (provider, lesson) = await withChats(tester);
    await pumpAt(tester, provider, const RecentAiDiscussionsView());
    await openFromRecent(tester, lesson.displayTitle);

    await openMore(tester);
    expect(find.text('Edit vocab'), findsNothing);
    await tester.tap(find.text('Edit lesson'));
    await tester.pumpAndSettle();

    final detail = tester.widget<LessonDetailView>(
      find.byType(LessonDetailView),
    );
    expect(detail.lessonId, lesson.id);
    expect(find.text('寿司'), findsWidgets);

    // Android's system Back leaves the lesson.
    await tester.runAsync(() => tester.binding.handlePopRoute());
    await tester.pumpAndSettle();
    expect(find.byType(LessonDetailView), findsNothing);
    expect(find.byType(AiDiscussionDialog), findsOneWidget);
  });

  testWidgets('a related discussion offers to open its word', (tester) async {
    final (provider, lesson) = await withChats(tester);
    final summary = provider.aiDiscussionSummaries.firstWhere(
      (s) => !s.isLesson,
    );
    await pumpAt(
      tester,
      provider,
      opener((context) => showAiDiscussion(context, summary)),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(await offers(tester), (true, false));
  });

  testWidgets('a chat opened from its word, lesson or a study session '
      'offers neither', (tester) async {
    final (provider, lesson) = await withChats(tester);
    final word = only(lesson);
    await pumpAt(
      tester,
      provider,
      opener(
        (context) => showDialog<void>(
          context: context,
          // As the word editor, the lesson reader and a study session open
          // it: without canOpenSource.
          builder: (_) => AiDiscussionDialog(
            discussionId: AiDiscussionIds.forVocab(word.id),
            targetWord: word.targetWord,
            translation: word.translation,
            targetLanguage: 'ja',
            meaningLanguage: 'en',
            vocab: word,
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byType(AiDiscussionDialog), findsOneWidget);
    expect(await offers(tester), (false, false));
  });

  testWidgets('a chat whose word or lesson is gone has nothing to open', (
    tester,
  ) async {
    final (provider, lesson) = await withChats(tester);
    await tester.runAsync(
      () => provider.deleteLesson(lesson.id, removeChats: false),
    );
    final summaries = provider.aiDiscussionSummaries;
    expect(summaries, hasLength(2));
    expect(summaries.every((s) => s.isOrphaned), isTrue);

    for (final summary in summaries) {
      await pumpAt(
        tester,
        provider,
        opener((context) => showAiDiscussion(context, summary)),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.byType(AiDiscussionDialog), findsOneWidget);
      expect(await offers(tester), (false, false));

      Navigator.of(tester.element(find.byType(AiDiscussionDialog))).pop();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('the menu item goes once the word is deleted with the chat '
      'open', (tester) async {
    final (provider, lesson) = await withChats(tester);
    await pumpAt(tester, provider, const RecentAiDiscussionsView());
    await openFromRecent(tester, '寿司');
    expect(await offers(tester), (true, false));

    await tester.runAsync(() => provider.deleteVocab(lesson.id, only(lesson)));
    await tester.pumpAndSettle();

    expect(find.byType(AiDiscussionDialog), findsOneWidget);
    expect(await offers(tester), (false, false));
  });

  for (final (name, size) in [
    ('a phone', const Size(360, 640)),
    ('the foldable unfolded', const Size(750, 832)),
    ('the foldable on its side', const Size(832, 750)),
    ('a desktop window', const Size(1440, 900)),
  ]) {
    testWidgets('the menu item is on screen on $name at large text', (
      tester,
    ) async {
      final (provider, lesson) = await withChats(tester);
      await pumpAt(
        tester,
        provider,
        const RecentAiDiscussionsView(),
        size: size,
        textScale: 1.3,
      );

      for (final (title, item) in [
        ('寿司', 'Edit vocab'),
        (lesson.displayTitle, 'Edit lesson'),
      ]) {
        await openFromRecent(tester, title);
        await openMore(tester);
        expect(tester.takeException(), isNull);
        final rect = tester.getRect(find.text(item));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(size.width));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.bottom, lessThanOrEqualTo(size.height));
        await closeMore(tester);

        Navigator.of(tester.element(find.byType(AiDiscussionDialog))).pop();
        await tester.pumpAndSettle();
      }
    });
  }
}

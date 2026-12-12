import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/ai_discussion_message.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/ai/ai_discussion_search.dart';
import 'package:lingua_srs/views/ai/ai_discussion_dialog.dart';
import 'package:lingua_srs/views/vocab/vocab_edit_dialog.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';

/// *Ask AI* in the word editor's ⋮ menu opens the word's chat, and what
/// the chat saves to the word stays when the editor saves.
void main() {
  setUpAppHarness();

  /// A saved Japanese word in kanji, in a lesson.
  ({Lesson lesson, VocabItem vocab}) addSushi(AppProvider provider) {
    final vocab = VocabItem(
      targetWord: '寿司',
      reading: 'すし',
      translation: 'sushi',
      pos: 'nouns',
    );
    final lesson = Lesson(
      title: 'Japanese',
      targetLanguage: 'ja',
      vocabularies: [vocab],
    );
    provider.lessons.add(lesson);
    return (lesson: lesson, vocab: vocab);
  }

  /// Saves a chat about [vocab] whose answer suggests one example.
  Future<void> saveChat(
    WidgetTester tester,
    AppProvider provider,
    VocabItem vocab,
  ) async {
    final id = AiDiscussionIds.forVocab(vocab.id);
    await tester.runAsync(() async {
      await provider.addAiDiscussionMessage(
        id,
        const AiDiscussionMessage(role: 'user', content: 'An example?'),
      );
      await provider.addAiDiscussionMessage(
        id,
        const AiDiscussionMessage(
          role: 'assistant',
          content:
              'Here is one.\n\n'
              '```yaml\n'
              'examples:\n'
              '  - ja: "**寿司**を食べました。"\n'
              '    en: "I ate **sushi**."\n'
              '```\n',
        ),
      );
    });
  }

  Future<void> openEditor(
    WidgetTester tester,
    VocabItem vocab,
    String lessonId,
  ) async {
    unawaited(
      VocabEditDialog.show(
        tester.element(find.byType(Scaffold).first),
        vocab,
        lessonId: lessonId,
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Opens the chat from the ⋮ menu, adds its example, and closes it.
  Future<void> addExampleInChat(WidgetTester tester) async {
    await tester.tap(find.byTooltip('More word actions'));
    await tester.pumpAndSettle();
    expect(find.text('Continue the saved chat'), findsOneWidget);
    await tester.tap(find.text('Ask AI'));
    await tester.pumpAndSettle();
    expect(find.byType(AiDiscussionDialog), findsOneWidget);

    final add = find.text('Add example to "寿司"');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add 1 sentence'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(AiDiscussionDialog),
        matching: find.byTooltip('Close'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AiDiscussionDialog), findsNothing);
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('an example added in the chat shows in the editor and stays '
      'on Save', (tester) async {
    final provider = await pumpApp(tester);
    final (:lesson, :vocab) = addSushi(provider);
    await saveChat(tester, provider, vocab);
    await openEditor(tester, vocab, lesson.id);
    expect(find.text('Examples (0)', skipOffstage: false), findsOneWidget);

    await addExampleInChat(tester);

    expect(vocab.sentenceIds, hasLength(1));
    expect(find.text('Examples (1)', skipOffstage: false), findsOneWidget);
    // Taken in as saved: closing asks nothing.
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(VocabEditDialog), findsNothing);
    expect(vocab.sentenceIds, hasLength(1));
  });

  testWidgets('unsaved edits stay, and Save keeps the chat\'s example too', (
    tester,
  ) async {
    final provider = await pumpApp(tester);
    final (:lesson, :vocab) = addSushi(provider);
    await saveChat(tester, provider, vocab);
    await openEditor(tester, vocab, lesson.id);
    await tester.enterText(
      find.widgetWithText(TextField, 'English *'),
      'sushi (food)',
    );

    await addExampleInChat(tester);

    expect(find.widgetWithText(TextField, 'sushi (food)'), findsOneWidget);
    expect(find.text('Examples (1)', skipOffstage: false), findsOneWidget);
    await save(tester);
    expect(find.byType(VocabEditDialog), findsNothing);
    expect(vocab.translation, 'sushi (food)');
    expect(vocab.sentenceIds, hasLength(1));
    final sentence = provider.getSentenceById(vocab.sentenceIds.single)!;
    expect(sentence.targetText, '寿司を食べました。');
  });

  testWidgets('a word without a chat gets Ask AI without "Continue"', (
    tester,
  ) async {
    final provider = await pumpApp(tester);
    final (:lesson, :vocab) = addSushi(provider);
    await openEditor(tester, vocab, lesson.id);

    await tester.tap(find.byTooltip('More word actions'));
    await tester.pumpAndSettle();
    expect(find.text('Ask AI'), findsOneWidget);
    expect(find.text('Continue the saved chat'), findsNothing);
    await tester.tap(find.text('Ask AI'));
    await tester.pumpAndSettle();
    final chat = tester.widget<AiDiscussionDialog>(
      find.byType(AiDiscussionDialog),
    );
    expect(chat.vocab, same(vocab));
    expect(chat.targetLanguage, 'ja');
    expect(chat.discussionId, AiDiscussionIds.forVocab(vocab.id));
  });

  testWidgets('no Ask AI with AI features off', (tester) async {
    final provider = await pumpApp(tester);
    await tester.runAsync(() => provider.setShowAi(false));
    final (:lesson, :vocab) = addSushi(provider);
    await openEditor(tester, vocab, lesson.id);

    await tester.tap(find.byTooltip('More word actions'));
    await tester.pumpAndSettle();
    expect(find.text('Copy as new word'), findsOneWidget);
    expect(find.text('Ask AI'), findsNothing);
  });
}

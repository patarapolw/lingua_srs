import 'dart:async';
import 'dart:convert';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingua_srs/models/ai_discussion_message.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/ai/ai_discussion_search.dart';
import 'package:lingua_srs/services/ai/deepseek_service.dart';
import 'package:lingua_srs/services/ai/entry_change_suggestions.dart';
import 'package:lingua_srs/views/ai/ai_discussion_dialog.dart';
import 'package:lingua_srs/views/study_view.dart';
import 'package:lingua_srs/views/vocab/vocab_edit_dialog.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';

/// Changes to a word's entry suggested in its AI chat, opened in the word
/// editor from the button under the answer.
void main() {
  setUpAppHarness();

  /// A word in a lesson of [language], with a chat whose answer suggests
  /// [changes].
  Future<VocabItem> addWord(
    WidgetTester tester,
    AppProvider provider,
    VocabItem vocab, {
    required Map<String, String> changes,
    String language = 'ja',
  }) async {
    provider.lessons.add(
      Lesson(title: 'L', targetLanguage: language, vocabularies: [vocab]),
    );
    final id = AiDiscussionIds.forVocab(vocab.id);
    await tester.runAsync(() async {
      for (final (role, content) in [
        ('user', 'What is it?'),
        (
          'assistant',
          'The entry needs a change.\n\n'
              '${EntryChangeSuggestions.summaryTag}\n\n'
              '```yaml\nentry_changes:\n'
              '${[for (final MapEntry(:key, :value) in changes.entries) '  $key: "$value"\n'].join()}'
              '```\n\n</details>\n',
        ),
      ]) {
        await provider.addAiDiscussionMessage(
          id,
          AiDiscussionMessage(role: role, content: content),
        );
      }
    });
    return vocab;
  }

  /// 橋 with the meaning of another はし, and no reading.
  VocabItem bridge() =>
      VocabItem(targetWord: '橋', translation: 'chopsticks', pos: 'nouns');
  const bridgeChanges = {'meaning': 'bridge', 'reading': 'はし'};

  AiDiscussionDialog chatOf(VocabItem vocab, String language) =>
      AiDiscussionDialog(
        discussionId: AiDiscussionIds.forVocab(vocab.id),
        targetWord: vocab.targetWord,
        translation: vocab.translation,
        targetLanguage: language,
        meaningLanguage: 'en',
        vocab: vocab,
      );

  Future<void> openChat(
    WidgetTester tester,
    AppProvider provider,
    VocabItem vocab, {
    String language = 'ja',
    Size? size,
  }) async {
    await pumpWith(
      tester,
      provider,
      opener(
        (context) => showDialog<void>(
          context: context,
          builder: (_) => chatOf(vocab, language),
        ),
      ),
    );
    if (size != null) tester.view.physicalSize = size;
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder button(String word) => find.text('Edit "$word" with suggestions');

  Finder inEditor(Finder finder) =>
      find.descendant(of: find.byType(VocabEditDialog).last, matching: finder);

  Future<void> openSuggestions(WidgetTester tester, String word) async {
    await tester.ensureVisible(button(word));
    await tester.pumpAndSettle();
    await tester.tap(button(word));
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(inEditor(find.widgetWithText(FilledButton, 'Save')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the editor opens with the changes, and Save keeps them', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final vocab = await addWord(
      tester,
      provider,
      bridge()..notes = 'mine',
      changes: bridgeChanges,
    );
    await openChat(tester, provider, vocab);
    await openSuggestions(tester, '橋');

    expect(inEditor(find.widgetWithText(TextField, 'bridge')), findsOneWidget);
    expect(inEditor(find.widgetWithText(TextField, 'はし')), findsOneWidget);
    // What a change replaced, as after a split; the reading had nothing.
    final was = inEditor(find.textContaining('Was: '));
    final note = find.textContaining('Filled in by the AI');
    expect(tester.widget<Text>(was).data, 'Was: chopsticks');
    expect(note, findsOneWidget);
    // Putting it back takes the line away.
    final meaning = inEditor(find.widgetWithText(TextField, 'English *'));
    await tester.enterText(meaning, 'chopsticks');
    await tester.pump();
    expect(was, findsNothing);
    await tester.enterText(meaning, 'bridge');
    await tester.pump();
    expect(was, findsOneWidget);
    // It is on top of the word's own chat.
    expect(inEditor(find.byTooltip('More word actions')), findsNothing);
    expect(find.byKey(const ValueKey('word-lessons')), findsNothing);
    // Nothing is changed yet.
    expect(vocab.translation, 'chopsticks');

    await save(tester);
    expect(find.byType(VocabEditDialog), findsNothing);
    expect(vocab.translation, 'bridge');
    expect(vocab.reading, 'はし');
    expect(vocab.notes, 'mine');
    expect(find.text('Updated "橋".'), findsOneWidget);
    expect(button('橋'), findsNothing);
    // The word can be changed again from the same answer.
    await tester.tap(find.text('Edit "橋"'));
    await tester.pumpAndSettle();
    expect(was, findsNothing);
    expect(note, findsNothing);
    await tester.enterText(
      inEditor(find.widgetWithText(TextField, 'bridge')),
      'a bridge',
    );
    await save(tester);
    expect(vocab.translation, 'a bridge');
    expect(button('橋'), findsOneWidget);
    // The chat's title has the meaning as saved now.
    expect(find.textContaining('橋 — a bridge'), findsOneWidget);
  });

  testWidgets('Cancel changes nothing, and the button stays', (tester) async {
    final provider = await loadedProvider(tester);
    final vocab = await addWord(
      tester,
      provider,
      bridge(),
      changes: bridgeChanges,
    );
    await openChat(tester, provider, vocab);
    await openSuggestions(tester, '橋');
    await tester.tap(inEditor(find.text('Cancel')));
    await tester.pumpAndSettle();

    expect(find.byType(VocabEditDialog), findsNothing);
    expect(vocab.translation, 'chopsticks');
    expect(vocab.reading, isEmpty);
    expect(button('橋'), findsOneWidget);
  });

  testWidgets('a word that has the changes already can still be edited', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final vocab = await addWord(
      tester,
      provider,
      bridge()
        ..translation = 'bridge'
        ..reading = 'はし',
      changes: bridgeChanges,
    );
    await openChat(tester, provider, vocab);
    expect(button('橋'), findsNothing);
    expect(find.text('Edit "橋"'), findsOneWidget);
  });

  for (final (size, name) in [
    (const Size(360, 640), 'a phone'),
    (const Size(750, 832), 'an unfolded phone'),
    (const Size(832, 750), 'an unfolded phone on its side'),
    (const Size(1440, 900), 'a desktop window'),
  ]) {
    testWidgets('the Hanja filled in shows without opening Other forms, on '
        '$name', (tester) async {
      final provider = await loadedProvider(tester);
      final vocab = await addWord(
        tester,
        provider,
        VocabItem(
          targetWord: '공부하다',
          translation: 'to learn, of a school subject',
          pos: 'verbs',
        ),
        changes: const {'meaning': 'to study', 'hanja': '工夫하다'},
        language: 'ko',
      );
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openChat(tester, provider, vocab, language: 'ko', size: size);
      await tester.ensureVisible(button('공부하다'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final label = tester.renderObject<RenderParagraph>(button('공부하다'));
      expect(label.didExceedMaxLines, isFalse);
      final rect = tester.getRect(button('공부하다'));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(size.width));

      await openSuggestions(tester, '공부하다');
      expect(tester.takeException(), isNull);
      final old = find.text('Was: to learn, of a school subject');
      expect(old.hitTestable(), findsOneWidget);
      expect(
        tester.renderObject<RenderParagraph>(old).didExceedMaxLines,
        isFalse,
      );
      final field = inEditor(find.byKey(const ValueKey('vocab-hanja-field')));
      await tester.ensureVisible(field);
      await tester.pumpAndSettle();
      expect(field.hitTestable(), findsOneWidget);
      expect(
        find.ancestor(
          of: field,
          matching: find.byKey(const ValueKey('vocab-other-forms')),
        ),
        findsNothing,
      );
      expect(tester.getRect(field).right, lessThanOrEqualTo(size.width));
      await save(tester);
      expect(vocab.hanja, '工夫하다');
    });
  }

  testWidgets('a question sends the entry as saved now, and what is empty', (
    tester,
  ) async {
    final sent = <List<Map>>[];
    final original = DeepSeekService.newClient;
    DeepSeekService.newClient = () => MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      sent.add((body['messages'] as List).cast<Map>());
      return http.Response('{}', 500);
    });
    addTearDown(() => DeepSeekService.newClient = original);

    final provider = await loadedProvider(tester);
    await tester.runAsync(() => provider.setDeepSeekApiKey('k'));
    final vocab = await addWord(
      tester,
      provider,
      bridge(),
      changes: const {'meaning': 'bridge'},
    );
    await openChat(tester, provider, vocab);
    await openSuggestions(tester, '橋');
    await save(tester);

    await tester.enterText(find.byType(TextField), 'And now?');
    await tester.pump();
    await tester.tap(find.byTooltip('Send question'));
    for (var i = 0; i < 100 && sent.isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();

    final system = sent.first.first['content'] as String;
    expect(system, contains('is saved with the meaning "bridge"'));
    expect(system, contains('"meaning":"bridge","reading":""'));
    final question = sent.first.last['content'] as String;
    expect(question, startsWith('[Entry check:'));
    expect(question, contains('`reading`'));
    expect(question, endsWith('And now?'));
    // The question is saved as it was typed.
    final saved = provider.getAiDiscussion(AiDiscussionIds.forVocab(vocab.id));
    expect(saved.last.content, 'And now?');
  });

  group('in a chat opened from the word editor', () {
    Future<VocabItem> editThenChat(WidgetTester tester, {String? typed}) async {
      final provider = await pumpApp(tester);
      final vocab = await addWord(
        tester,
        provider,
        bridge(),
        changes: bridgeChanges,
      );
      unawaited(
        VocabEditDialog.show(
          tester.element(find.byType(Scaffold).first),
          vocab,
          lessonId: provider.lessons.last.id,
        ),
      );
      await tester.pumpAndSettle();
      if (typed != null) {
        await tester.enterText(
          find.widgetWithText(TextField, 'English *'),
          typed,
        );
      }
      await tester.tap(find.byTooltip('More word actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ask AI'));
      await tester.pumpAndSettle();
      await openSuggestions(tester, '橋');
      await save(tester);
      expect(vocab.translation, 'bridge');
      await tester.tap(
        find.descendant(
          of: find.byType(AiDiscussionDialog),
          matching: find.byTooltip('Close'),
        ),
      );
      await tester.pumpAndSettle();
      return vocab;
    }

    testWidgets('the editor below takes the changes in', (tester) async {
      await editThenChat(tester);
      expect(inEditor(find.widgetWithText(TextField, 'bridge')), findsOne);
      expect(inEditor(find.widgetWithText(TextField, 'はし')), findsOne);
      // As saved: closing asks nothing.
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(VocabEditDialog), findsNothing);
    });

    testWidgets('its own edits stay, and Save keeps the other changes', (
      tester,
    ) async {
      final vocab = await editThenChat(tester, typed: 'a bridge (river)');
      expect(
        inEditor(find.widgetWithText(TextField, 'a bridge (river)')),
        findsOne,
      );
      await save(tester);
      expect(vocab.translation, 'a bridge (river)');
      expect(vocab.reading, 'はし');
    });
  });

  testWidgets('in a review, the card shows the corrected meaning', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    await tester.runAsync(() => provider.setShowAi(true));
    final vocab = await addWord(
      tester,
      provider,
      bridge(),
      changes: bridgeChanges,
    );
    await pumpWith(
      tester,
      provider,
      StudyView(lessonId: provider.lessons.last.id),
    );
    await tester.tap(find.textContaining('Show Answer'));
    await tester.pumpAndSettle();
    expect(find.text('chopsticks'), findsWidgets);
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ask AI'));
    await tester.pumpAndSettle();
    await openSuggestions(tester, '橋');
    await save(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(AiDiscussionDialog),
        matching: find.byTooltip('Close'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));

    expect(vocab.translation, 'bridge');
    expect(find.text('chopsticks'), findsNothing);
    expect(find.text('bridge'), findsWidgets);
  });
}

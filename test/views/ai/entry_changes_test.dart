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
import 'package:lingua_srs/views/vocab/split_update_dialog.dart';
import 'package:lingua_srs/views/vocab/vocab_edit_dialog.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';

/// Changes to a word's entry suggested in its AI chat, opened in
/// [SplitUpdateDialog] from the button under the answer.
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

  Finder button(String word) =>
      find.widgetWithText(OutlinedButton, 'Update "$word"');

  Finder inDialog(Finder finder) =>
      find.descendant(of: find.byType(SplitUpdateDialog), matching: finder);

  Finder inEditor(Finder finder) =>
      find.descendant(of: find.byType(VocabEditDialog), matching: finder);

  Finder field(String name) => find.byKey(ValueKey('split-update-$name'));

  String textOf(WidgetTester tester, String name) =>
      tester.widget<TextField>(field(name)).controller!.text;

  String? noteUnder(WidgetTester tester, String name) =>
      tester.widget<TextField>(field(name)).decoration!.helperText;

  Future<void> openSuggestions(WidgetTester tester, String word) async {
    await tester.ensureVisible(button(word));
    await tester.pumpAndSettle();
    await tester.tap(button(word));
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester, {bool editor = false}) async {
    final button = find.widgetWithText(FilledButton, 'Save');
    await tester.tap(editor ? inEditor(button) : inDialog(button));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the dialog opens with the changes, and Save keeps them', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final vocab = await addWord(
      tester,
      provider,
      bridge()
        ..notes = 'mine'
        ..disambiguation = 'a structure'
        ..ttsText = 'はし',
      changes: bridgeChanges,
    );
    await openChat(tester, provider, vocab);
    await openSuggestions(tester, '橋');

    expect(inDialog(find.text('Update "橋"')), findsOneWidget);
    expect(textOf(tester, 'meaning'), 'bridge');
    expect(textOf(tester, 'reading'), 'はし');
    // Only what is suggested, and nothing of a split.
    for (final name in ['kanji', 'pos', 'hint', 'tts']) {
      expect(field(name), findsNothing, reason: name);
    }
    expect(inDialog(find.textContaining('new word')), findsNothing);
    expect(inDialog(find.text('Suggest changes')), findsNothing);
    // What a change replaced, as after a split, and that the reading had
    // nothing.
    expect(noteUnder(tester, 'reading'), 'Was empty');
    final was = inDialog(find.textContaining('Was: '));
    final note = inDialog(find.textContaining('Filled in by the AI'));
    expect(tester.widget<Text>(was).data, 'Was: chopsticks');
    expect(note, findsOneWidget);
    // Putting it back makes it the same again.
    await tester.enterText(field('meaning'), 'chopsticks');
    await tester.pump();
    expect(was, findsNothing);
    await tester.enterText(field('meaning'), 'a bridge');
    await tester.pump();
    expect(was, findsOneWidget);
    // Nothing is changed yet.
    expect(vocab.translation, 'chopsticks');

    await save(tester);
    expect(find.byType(SplitUpdateDialog), findsNothing);
    expect(vocab.translation, 'a bridge');
    expect(vocab.reading, 'はし');
    expect(vocab.notes, 'mine');
    expect(vocab.disambiguation, 'a structure');
    expect(vocab.ttsText, 'はし');
    expect(vocab.pos, 'nouns');
    expect(find.text('Updated "橋".'), findsOneWidget);
    // The chat's title has the meaning as saved now.
    expect(find.textContaining('橋 — a bridge'), findsOneWidget);

    // The word can be updated again, from what the learner saved.
    await openSuggestions(tester, '橋');
    expect(textOf(tester, 'meaning'), 'a bridge');
    expect(noteUnder(tester, 'meaning'), 'Same as before');
    expect(noteUnder(tester, 'reading'), 'Same as before');
    expect(note, findsNothing);
    await tester.enterText(field('meaning'), 'bridge (over a river)');
    await save(tester);
    expect(vocab.translation, 'bridge (over a river)');
  });

  testWidgets('Cancel changes nothing, and neither does an empty meaning', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final vocab = await addWord(
      tester,
      provider,
      bridge(),
      changes: bridgeChanges,
    );
    await openChat(tester, provider, vocab);
    await openSuggestions(tester, '橋');
    await tester.enterText(field('meaning'), ' ');
    await save(tester);
    expect(find.text('Required'), findsOneWidget);
    await tester.tap(inDialog(find.text('Cancel')));
    await tester.pumpAndSettle();

    expect(find.byType(SplitUpdateDialog), findsNothing);
    expect(vocab.translation, 'chopsticks');
    expect(vocab.reading, isEmpty);
    expect(button('橋'), findsOneWidget);
  });

  testWidgets('a wrong Hanja is replaced, and says what it was', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final vocab = await addWord(
      tester,
      provider,
      VocabItem(
        targetWord: '의사',
        translation: 'doctor',
        hanja: '意思',
        pos: 'nouns',
      ),
      changes: const {'meaning': 'doctor', 'hanja': '醫師'},
      language: 'ko',
    );
    await openChat(tester, provider, vocab, language: 'ko');
    await openSuggestions(tester, '의사');
    expect(textOf(tester, 'hanja'), '醫師');
    expect(noteUnder(tester, 'hanja'), 'Was: 意思');
    // Suggested, but as it was.
    expect(noteUnder(tester, 'meaning'), 'Same as before');
    await save(tester);
    expect(vocab.hanja, '醫師');
  });

  testWidgets('only the Hanja shows when only it is suggested, also when '
      'opened again', (tester) async {
    final provider = await loadedProvider(tester);
    final vocab = await addWord(
      tester,
      provider,
      VocabItem(
        targetWord: '학생',
        translation: 'student',
        reading: '학쌩',
        variants: '학싱',
        pos: 'nouns',
      ),
      changes: const {'hanja': '學生'},
      language: 'ko',
    );
    await openChat(tester, provider, vocab, language: 'ko');
    for (final note in ['Was empty', 'Same as before']) {
      await openSuggestions(tester, '학생');
      expect(inDialog(find.byType(TextField)), findsOneWidget);
      expect(textOf(tester, 'hanja'), '學生');
      expect(noteUnder(tester, 'hanja'), note);
      await save(tester);
    }
    // What isn't shown stays.
    expect(vocab.hanja, '學生');
    expect(vocab.translation, 'student');
    expect(vocab.reading, '학쌩');
    expect(vocab.variants, '학싱');
    expect(vocab.pos, 'nouns');
  });

  testWidgets('the word in another lesson changes where it was the same', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final vocab = await addWord(
      tester,
      provider,
      bridge(),
      changes: bridgeChanges,
    );
    VocabItem entry({String id = '', String reading = ''}) => VocabItem(
      id: id.isEmpty ? vocab.id : id,
      targetWord: '橋',
      translation: 'chopsticks',
      reading: reading,
      pos: 'nouns',
    );
    final same = entry();
    final edited = entry(reading: 'ばし');
    final other = entry(id: 'another-word');
    for (final word in [same, edited, other]) {
      provider.lessons.add(
        Lesson(title: 'More', targetLanguage: 'ja', vocabularies: [word]),
      );
    }
    await openChat(tester, provider, vocab);
    await openSuggestions(tester, '橋');
    await save(tester);

    expect((same.translation, same.reading), ('bridge', 'はし'));
    expect((edited.translation, edited.reading), ('bridge', 'ばし'));
    expect((other.translation, other.reading), ('chopsticks', ''));
  });

  testWidgets('a word that has the changes already can still be updated', (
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
    await openSuggestions(tester, '橋');
    expect(inDialog(find.textContaining('Filled in by the AI')), findsNothing);
  });

  for (final (size, name) in [
    (const Size(360, 640), 'a phone'),
    (const Size(750, 832), 'an unfolded phone'),
    (const Size(832, 750), 'an unfolded phone on its side'),
    (const Size(1440, 900), 'a desktop window'),
  ]) {
    testWidgets('the Hanja filled in and the old meaning fit on $name', (
      tester,
    ) async {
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
      final label = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: button('공부하다'),
          matching: find.text('Update "공부하다"'),
        ),
      );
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
      final hanja = field('hanja');
      await tester.ensureVisible(hanja);
      await tester.pumpAndSettle();
      expect(hanja.hitTestable(), findsOneWidget);
      expect(tester.getRect(hanja).left, greaterThanOrEqualTo(0));
      expect(tester.getRect(hanja).right, lessThanOrEqualTo(size.width));
      expect(
        inDialog(find.widgetWithText(FilledButton, 'Save')).hitTestable(),
        findsOneWidget,
      );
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
      await save(tester, editor: true);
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

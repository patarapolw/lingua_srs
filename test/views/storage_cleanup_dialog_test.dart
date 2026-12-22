import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/ai_discussion_message.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/ai/ai_discussion_search.dart';
import 'package:lingua_srs/views/storage_cleanup_dialog.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';

const _lesson = '''
---
vocabulary:
  nouns:
    - ko: 학생
      en: student
      examples:
        - ko: 저는 **학생**이에요.
          en: I am a **student**.
---
# Leftovers
''';

void main() {
  setUpAppHarness();

  Future<void> leaveBehind(WidgetTester tester, AppProvider provider) async {
    await tester.runAsync(() async {
      final lesson = await provider.importYaml(_lesson);
      await provider.addAiDiscussionMessage(
        AiDiscussionIds.forVocab(lesson.vocabularies.single.id),
        const AiDiscussionMessage(role: 'user', content: 'Why?'),
      );
      await provider.deleteLesson(lesson.id);
    });
  }

  Future<void> open(
    WidgetTester tester,
    AppProvider provider,
    void Function(String?) onResult,
  ) async {
    await pumpWith(
      tester,
      provider,
      opener(
        (context) async => onResult(await showStorageCleanupDialog(context)),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('says when there is nothing to clean up', (tester) async {
    final provider = await loadedProvider(tester);
    await open(tester, provider, (_) {});

    expect(find.textContaining('Nothing to clean up'), findsOneWidget);
    expect(find.text('Remove selected'), findsNothing);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
  });

  testWidgets('removes what is ticked', (tester) async {
    final provider = await loadedProvider(tester);
    await leaveBehind(tester, provider);
    String? result;
    await open(tester, provider, (text) => result = text);

    expect(find.text('1 sentence of deleted lessons'), findsOneWidget);
    expect(
      find.text('1 AI chat about deleted words or lessons'),
      findsOneWidget,
    );

    await tester.tap(find.text('1 AI chat about deleted words or lessons'));
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.text('Remove selected'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    expect(result, 'Removed 1 sentence.');
    expect(provider.sentences, isEmpty);
    expect(provider.aiDiscussions, hasLength(1));
  });

  testWidgets('Remove is off with nothing ticked', (tester) async {
    final provider = await loadedProvider(tester);
    await leaveBehind(tester, provider);
    await open(tester, provider, (_) {});

    await tester.tap(find.text('1 sentence of deleted lessons'));
    await tester.tap(find.text('1 AI chat about deleted words or lessons'));
    await tester.pump();

    final remove = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Remove selected'),
    );
    expect(remove.onPressed, isNull);
  });

  testWidgets('what a deleted word left is offered, its chat ticked and its '
      'sentence, whose lesson stays, unticked', (tester) async {
    final provider = await loadedProvider(tester);
    await tester.runAsync(() async {
      final lesson = await provider.importYaml(_lesson);
      final word = lesson.vocabularies.single;
      await provider.addAiDiscussionMessage(
        AiDiscussionIds.forVocab(word.id),
        const AiDiscussionMessage(role: 'user', content: 'Why?'),
      );
      await provider.deleteVocab(lesson.id, word);
    });
    await open(tester, provider, (_) {});

    bool? ticked(String title) => tester
        .widget<CheckboxListTile>(find.widgetWithText(CheckboxListTile, title))
        .value;
    expect(ticked('1 unlinked sentence of current lessons'), isFalse);
    expect(ticked('1 AI chat about deleted words or lessons'), isTrue);

    await tester.runAsync(() async {
      await tester.tap(find.text('Remove selected'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(provider.sentences, hasLength(1));
    expect(provider.aiDiscussions, isEmpty);
  });

  testWidgets('offers unlinked sentences unticked, and removes them when '
      'ticked', (tester) async {
    final provider = await loadedProvider(tester);
    await tester.runAsync(() async {
      final lesson = await provider.importYaml(_lesson);
      final word = lesson.vocabularies.single;
      await provider.unlinkSentenceFromVocab(word, word.sentenceIds.single);
      await provider.addSentenceToPool(
        Sentence(targetText: '안녕하세요.', translationText: 'Hello.'),
      );
    });
    String? result;
    await open(tester, provider, (text) => result = text);

    const ofLessons = '1 unlinked sentence of current lessons';
    const byHand = '1 unlinked sentence added by hand';
    expect(find.text(ofLessons), findsOneWidget);
    expect(find.text(byHand), findsOneWidget);
    expect(find.textContaining('of deleted lessons'), findsNothing);
    for (final title in [ofLessons, byHand]) {
      final row = tester.widget<CheckboxListTile>(
        find.widgetWithText(CheckboxListTile, title),
      );
      expect(row.value, isFalse);
    }
    final remove = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Remove selected'),
    );
    expect(remove.onPressed, isNull);

    await tester.tap(find.text(byHand));
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.text('Remove selected'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    expect(result, 'Removed 1 sentence.');
    expect(provider.sentences.map((s) => s.targetText), ['저는 학생이에요.']);
  });
}

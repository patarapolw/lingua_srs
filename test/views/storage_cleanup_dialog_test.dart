import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/ai_discussion_message.dart';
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
}

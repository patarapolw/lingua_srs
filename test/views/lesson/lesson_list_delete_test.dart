import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/ai_discussion_message.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/ai/ai_discussion_search.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';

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
# Doomed
''';

void main() {
  setUpAppHarness();

  Future<AppProvider> seeded(WidgetTester tester) async {
    final provider = await pumpApp(tester);
    await tester.runAsync(() async {
      final lesson = await provider.importYaml(_lesson);
      await provider.addAiDiscussionMessage(
        AiDiscussionIds.forVocab(lesson.vocabularies.single.id),
        const AiDiscussionMessage(role: 'user', content: 'Why?'),
      );
    });
    await tester.pumpAndSettle();
    return provider;
  }

  Future<void> chooseDelete(WidgetTester tester) async {
    final card = find.ancestor(
      of: find.text('Doomed'),
      matching: find.byType(Card),
    );
    await tester.tap(
      find.descendant(of: card, matching: find.byType(PopupMenuButton<String>)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete Lesson'));
    await tester.pumpAndSettle();
  }

  testWidgets('Delete Lesson asks first, and Cancel keeps the lesson', (
    tester,
  ) async {
    final provider = await seeded(tester);
    await chooseDelete(tester);

    expect(find.text('Delete "Doomed"?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(provider.lessons, hasLength(1));
  });

  testWidgets('Delete Lesson removes its sentences and keeps its chats by '
      'default', (tester) async {
    final provider = await seeded(tester);
    await chooseDelete(tester);

    await tester.runAsync(() async {
      await tester.tap(find.text('Delete lesson'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    expect(provider.lessons, isEmpty);
    expect(provider.sentences, isEmpty);
    expect(provider.aiDiscussions, hasLength(1));
  });

  testWidgets('Delete Lesson keeps sentences unticked and removes chats '
      'ticked', (tester) async {
    final provider = await seeded(tester);
    await chooseDelete(tester);

    await tester.tap(find.text('1 sentence used only by this lesson'));
    await tester.tap(find.text('1 AI chat on words in no other lesson'));
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.text('Delete lesson'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    expect(provider.lessons, isEmpty);
    expect(provider.sentences, hasLength(1));
    expect(provider.sentences.single.language, 'ko');
    expect(provider.aiDiscussions, isEmpty);
  });
}

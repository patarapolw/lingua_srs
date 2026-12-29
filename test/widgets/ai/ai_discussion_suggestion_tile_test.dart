import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/ai_discussion_message.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/services/ai/ai_discussion_search.dart';
import 'package:lingua_srs/widgets/ai/ai_discussion_suggestion_tile.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> pumpTile(
    WidgetTester tester, {
    required bool sameWord,
    DateTime? time,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: AiDiscussionSuggestionTile(
          suggestion: AiDiscussionSuggestion(
            AiDiscussionSummary(
              id: 'v-sushi:old',
              messages: [
                AiDiscussionMessage(
                  role: 'user',
                  content: 'Why kana?',
                  createdAt: time,
                ),
              ],
              vocab: VocabItem(
                id: 'v-sushi',
                targetWord: 'すし',
                translation: 'sushi',
                pos: 'nouns',
              ),
            ),
            sameWord: sameWord,
          ),
          onTap: () {},
        ),
      ),
    ),
  );

  testWidgets('says why the chat is listed and its day', (tester) async {
    await pumpTile(tester, sameWord: true, time: DateTime(2025, 10, 12));
    expect(find.text('Same word · 12 Oct 2025'), findsOneWidget);

    await pumpTile(tester, sameWord: true, time: DateTime.now());
    expect(find.text('Same word · Today'), findsOneWidget);
  });

  testWidgets('leaves out the one it does not have', (tester) async {
    await pumpTile(tester, sameWord: false, time: DateTime(2025, 10, 12));
    expect(find.text('12 Oct 2025'), findsOneWidget);

    await pumpTile(tester, sameWord: true);
    expect(find.text('Same word'), findsOneWidget);

    await pumpTile(tester, sameWord: false);
    expect(find.textContaining('·'), findsNothing);
    expect(find.text('Why kana?'), findsOneWidget);
  });
}

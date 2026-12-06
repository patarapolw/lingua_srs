import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/ai_discussion_message.dart';
import 'package:lingua_srs/services/ai/ai_question_suggestions.dart';
import 'package:lingua_srs/services/ai/ai_replay_client.dart';
import 'package:lingua_srs/services/ai/deepseek_service.dart';

void main() {
  AiDiscussionMessage message(String role, String content) =>
      AiDiscussionMessage(role: role, content: content);

  const question = [AiDiscussionMessage(role: 'user', content: 'Why?')];

  group('AiReplayClient.pickAnswer', () {
    test('takes the longest answer with example sentences', () {
      const withExamples =
          'Short.\n\n```yaml\nexamples:\n  - ko: "가"\n    en: "a"\n```';
      final chats = {
        'a': [
          message('user', 'x' * 5000),
          message('assistant', 'A long answer. ' * 100),
        ],
        'b': [message('assistant', withExamples)],
      };
      expect(AiReplayClient.pickAnswer(chats), withExamples);
    });

    test('else the longest answer, and null for none', () {
      final long = 'A long answer. ' * 100;
      expect(
        AiReplayClient.pickAnswer({
          'a': [message('assistant', 'short'), message('assistant', long)],
        }),
        long,
      );
      expect(
        AiReplayClient.pickAnswer({
          'a': [message('user', 'only a question')],
        }),
        isNull,
      );
      expect(AiReplayClient.pickAnswer({}), isNull);
    });
  });

  test('a chat reply streams the answer back whole, in pieces', () async {
    const answer = '**사과**는 apple이에요. 🍎\n\n```yaml\nexamples:\n```';
    final client = AiReplayClient(
      () => answer,
      pieceChars: 3,
      pieceDelay: Duration.zero,
    );

    final pieces = await DeepSeekService.replyStream(
      apiKey: 'key',
      messages: question,
      client: client,
    ).toList();

    expect(pieces.join(), answer);
    expect(pieces.length, greaterThan(1));
    expect(client.requests, 1);
  });

  test('other calls get the questions, as JSON', () async {
    final client = AiReplayClient(() => 'unused', jsonDelay: Duration.zero);

    final reply = await DeepSeekService.completeJson(
      apiKey: 'key',
      messages: question,
      client: client,
    );

    expect(
      AiQuestionSuggestions.parseAiQuestions(reply),
      AiReplayClient.replayQuestions,
    );
  });

  test('install answers the calls made without a client', () async {
    final before = DeepSeekService.newClient;
    addTearDown(() => DeepSeekService.newClient = before);
    final chats = {
      'a': [message('assistant', 'A saved answer.')],
    };

    AiReplayClient.install(() => chats);
    final client = DeepSeekService.newClient();
    expect(client, isA<AiReplayClient>());
    expect(DeepSeekService.newClient(), same(client));
    final replay = client as AiReplayClient;
    expect(replay.answer(), 'A saved answer.');

    // Read at each reply, so a chat saved since is replayed.
    chats['a'] = [message('assistant', 'A longer saved answer.')];
    expect(replay.answer(), 'A longer saved answer.');
    chats.clear();
    expect(replay.answer(), AiReplayClient.sampleAnswer);
  });
}

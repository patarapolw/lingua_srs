/// A stand-in for DeepSeek that replays a saved answer, for timing checks.
library;

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../models/ai_discussion_message.dart';
import 'deepseek_service.dart';

/// Answers the app's DeepSeek calls without going online (#411). A chat
/// reply is an answer saved in the learner's own chats ([pickAnswer]),
/// streamed in pieces of [pieceChars] characters, [pieceDelay] apart, as
/// DeepSeek streams one; any other call, such as the suggested questions
/// after a reply, gets three fixed questions as JSON after [jsonDelay].
/// Other AI features cannot read that, and show their error.
///
/// Frames can then be timed on a phone the same way every time, with no
/// API call and no wait for the AI: build with
/// `--dart-define=AI_REPLAY=true` ([enabled]), with `PERF_LOG` (docs/
/// features.md). The device check `tool/device_checks/ai_reply_frames.dart`
/// uses it too. Never in a build for daily use.
class AiReplayClient extends http.BaseClient {
  AiReplayClient(
    this.answer, {
    this.pieceChars = 4,
    this.pieceDelay = const Duration(milliseconds: 25),
    this.jsonDelay = const Duration(milliseconds: 800),
  });

  /// Whether the app was built with `--dart-define=AI_REPLAY=true`.
  static const enabled = bool.fromEnvironment('AI_REPLAY');

  /// Makes every DeepSeek call the app makes go to a replay of an answer
  /// from [chats] ([pickAnswer]), or [sampleAnswer] when there is none.
  static void install(Map<String, List<AiDiscussionMessage>> Function() chats) {
    final client = AiReplayClient(() => pickAnswer(chats()) ?? sampleAnswer);
    DeepSeekService.newClient = () => client;
  }

  /// The answer a chat reply replays, read at each reply.
  final String Function() answer;
  final int pieceChars;
  final Duration pieceDelay;
  final Duration jsonDelay;

  /// How many calls this client answered.
  int requests = 0;

  /// The answer to replay from [chats]: the longest with example sentences
  /// in YAML, as a word chat offers to add, else the longest; null when
  /// there is no answer. The same chats give the same answer, so runs can
  /// be compared.
  static String? pickAnswer(Map<String, List<AiDiscussionMessage>> chats) {
    String? longest;
    String? longestWithExamples;
    for (final messages in chats.values) {
      for (final message in messages) {
        if (message.role != 'assistant') continue;
        final content = message.content;
        if (content.length > (longest?.length ?? -1)) longest = content;
        if (content.contains('examples:') &&
            content.contains('```') &&
            content.length > (longestWithExamples?.length ?? -1)) {
          longestWithExamples = content;
        }
      }
    }
    return longestWithExamples ?? longest;
  }

  /// An answer like a real one, for a library with no saved answer.
  static final String sampleAnswer = [
    for (var i = 1; i <= 12; i++) ...[
      '### Point $i\n',
      'This word is used in **everyday speech**, and here is a longer '
          'explanation of how it differs from similar words, with *emphasis* '
          'and a list:\n',
      '- first use, in a sentence about daily life;\n',
      '- second use, more formal, found in writing;\n',
      '- third use, in set phrases.\n\n',
    ],
    'Example sentences:\n\n',
    '```yaml\nexamples:\n',
    for (var i = 1; i <= 5; i++)
      '  - target: "Example sentence number $i for the check."\n'
          '    translation: "Translation of example $i."\n',
    '```\n',
  ].join();

  /// The questions every call but a chat reply gets.
  static const replayQuestions = [
    'How formal is it?',
    'Is it used in writing?',
    'What is a similar word?',
  ];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests++;
    final body = request is http.Request ? request.body : '';
    final json = body.isEmpty ? null : jsonDecode(body);
    if (json is Map && json['stream'] == true) {
      return http.StreamedResponse(_events(answer()), 200, request: request);
    }
    await Future<void>.delayed(jsonDelay);
    final content = jsonEncode({'questions': replayQuestions});
    return http.StreamedResponse(
      Stream.value(
        utf8.encode(
          jsonEncode({
            'choices': [
              {
                'message': {'content': content},
              },
            ],
          }),
        ),
      ),
      200,
      request: request,
    );
  }

  /// [text] as DeepSeek's server-sent events, a piece at a time.
  Stream<List<int>> _events(String text) async* {
    final runes = text.runes.toList();
    for (var start = 0; start < runes.length; start += pieceChars) {
      await Future<void>.delayed(pieceDelay);
      final end = (start + pieceChars).clamp(0, runes.length);
      final event = {
        'choices': [
          {
            'delta': {'content': String.fromCharCodes(runes, start, end)},
          },
        ],
      };
      yield utf8.encode('data: ${jsonEncode(event)}\n\n');
    }
    yield utf8.encode('data: [DONE]\n\n');
  }
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingua_srs/models/ai_discussion_message.dart';
import 'package:lingua_srs/services/ai/deepseek_service.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/unit_test_storage.dart';

void main() {
  setUpUnitTestStorage();

  group('DeepSeek discussions', () {
    test('asks for JSON from the same model, without thinking', () async {
      late Map<String, dynamic> body;
      final reply = await DeepSeekService.completeJson(
        apiKey: 'test-key',
        messages: const [AiDiscussionMessage(role: 'user', content: 'Hint?')],
        client: MockClient((request) async {
          body = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': '{"hint": "food"}'},
                },
              ],
            }),
            200,
          );
        }),
      );
      expect(reply, '{"hint": "food"}');
      expect(body['model'], 'deepseek-flash');
      expect(body['thinking'], {'type': 'disabled'});
      expect(body['temperature'], 0);
      expect(body['response_format'], {'type': 'json_object'});
    });

    test('streams saved conversation context from DeepSeek', () async {
      final client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url, Uri.https('api.deepseek.com', '/chat/completions'));
        expect(request.headers['Authorization'], 'Bearer test-key');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['model'], 'deepseek-flash');
        expect(body['thinking'], {'type': 'disabled'});
        expect(body['stream'], isTrue);
        expect(body['messages'], [
          {'role': 'system', 'content': 'You are a tutor.'},
          {'role': 'user', 'content': 'What does this word mean?'},
        ]);
        return http.Response(
          [
            'data: ${jsonEncode({
              'choices': [
                {
                  'delta': {'content': 'It means '},
                },
              ],
            })}',
            'data: ${jsonEncode({
              'choices': [
                {
                  'delta': {'content': '**a helpful thing.**'},
                },
              ],
            })}',
            'data: [DONE]',
            '',
          ].join('\n\n'),
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      });

      final chunks = await DeepSeekService.replyStream(
        apiKey: ' test-key ',
        messages: const [
          AiDiscussionMessage(role: 'system', content: 'You are a tutor.'),
          AiDiscussionMessage(
            role: 'user',
            content: 'What does this word mean?',
          ),
        ],
        client: client,
      ).toList();

      expect(chunks, ['It means ', '**a helpful thing.**']);
      client.close();
    });

    test('reports unsuccessful API responses', () async {
      final client = MockClient(
        (_) async => http.Response('invalid API key', 401),
      );

      await expectLater(
        DeepSeekService.replyStream(
          apiKey: 'test-key',
          messages: const [
            AiDiscussionMessage(role: 'user', content: 'Question'),
          ],
          client: client,
        ).toList(),
        throwsA(isA<DeepSeekException>()),
      );
      client.close();
    });

    /// The pieces of an answer streamed as [events], and how it ended.
    Future<({List<String> chunks, Object? error})> reply(
      List<String> events,
    ) async {
      final client = MockClient(
        (_) async =>
            http.Response([for (final e in events) 'data: $e\n\n'].join(), 200),
      );
      addTearDown(client.close);
      final chunks = <String>[];
      try {
        await DeepSeekService.replyStream(
          apiKey: 'test-key',
          messages: const [
            AiDiscussionMessage(role: 'user', content: 'Question'),
          ],
          client: client,
        ).forEach(chunks.add);
      } catch (error) {
        return (chunks: chunks, error: error);
      }
      return (chunks: chunks, error: null);
    }

    String event(String content, [String? finishReason]) => jsonEncode({
      'choices': [
        {
          'delta': {'content': content},
          'finish_reason': finishReason,
        },
      ],
    });

    test('an answer the connection cut short is an error', () async {
      final result = await reply([event('It means ')]);
      expect(result.chunks, ['It means ']);
      expect(result.error, isA<DeepSeekException>());
      expect(result.error, isNot(isA<DeepSeekTruncatedException>()));
      expect('${result.error}', contains('connection closed'));
    });

    test('an answer with a finish reason is whole without [DONE]', () async {
      final result = await reply([event('It means '), event('it.', 'stop')]);
      expect(result.chunks, ['It means ', 'it.']);
      expect(result.error, isNull);
    });

    test('an answer at the token limit is reported as truncated', () async {
      final result = await reply([event('It means ', 'length'), '[DONE]']);
      expect(result.chunks, ['It means ']);
      expect(result.error, isA<DeepSeekTruncatedException>());
    });

    test('an answer DeepSeek had no room for is an error', () async {
      final result = await reply([
        event('It ', 'insufficient_system_resource'),
        '[DONE]',
      ]);
      expect(result.error, isA<DeepSeekException>());
      expect('${result.error}', contains('too busy'));
    });

    test('persists API key and saved conversation threads', () async {
      SharedPreferences.setMockInitialValues({});

      await StorageService.saveDeepSeekApiKey(' test-key ');
      expect(await StorageService.loadDeepSeekApiKey(), 'test-key');

      final updatedAt = DateTime.utc(2026, 10, 17, 12);
      final messages = [
        AiDiscussionMessage(role: 'user', content: 'Question'),
        AiDiscussionMessage(
          role: 'assistant',
          content: 'Answer',
          createdAt: updatedAt,
        ),
      ];
      await StorageService.saveAiDiscussions({'vocab:sentence': messages});
      final restored = await StorageService.loadAiDiscussions();
      expect(restored['vocab:sentence']?.map((message) => message.content), [
        'Question',
        'Answer',
      ]);
      // Saved in UTC and read back as local time: the same instant.
      final restoredAt = restored['vocab:sentence']?.last.createdAt;
      expect(restoredAt?.isAtSameMomentAs(updatedAt), isTrue);
      expect(restoredAt?.isUtc, isFalse);

      expect(
        AiDiscussionMessage.fromJson({'role': 'user', 'content': 'Legacy'})
            .createdAt,
        isNull,
      );

      await StorageService.saveAiDiscussions({});
      expect(await StorageService.loadAiDiscussions(), isEmpty);
      await StorageService.saveDeepSeekApiKey('');
      expect(await StorageService.loadDeepSeekApiKey(), isEmpty);
    });

    test('completeJson requests JSON mode and returns the content', () async {
      final client = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['stream'], isFalse);
        expect(body['response_format'], {'type': 'json_object'});
        expect(request.headers['Authorization'], 'Bearer test-key');
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': '{"hint":"fruit"}'},
              },
            ],
          }),
          200,
        );
      });
      final text = await DeepSeekService.completeJson(
        apiKey: ' test-key ',
        messages: const [AiDiscussionMessage(role: 'user', content: 'json')],
        client: client,
      );
      expect(text, '{"hint":"fruit"}');
    });

    test('completeJson reports 401 as an auth error', () async {
      final client = MockClient((_) async => http.Response('bad key', 401));
      await expectLater(
        DeepSeekService.completeJson(
          apiKey: 'k',
          messages: const [AiDiscussionMessage(role: 'user', content: 'json')],
          client: client,
        ),
        throwsA(
          isA<DeepSeekException>().having(
            (e) => e.isAuthError,
            'isAuthError',
            isTrue,
          ),
        ),
      );
    });

    test('completeJson asks for a generous max_tokens', () async {
      final client = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['max_tokens'], 4096);
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': '{}'},
                'finish_reason': 'stop',
              },
            ],
          }),
          200,
        );
      });
      expect(
        await DeepSeekService.completeJson(
          apiKey: 'k',
          messages: const [AiDiscussionMessage(role: 'user', content: 'json')],
          client: client,
        ),
        '{}',
      );
    });

    test('completeJson reports an answer cut off by the token limit', () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content': '{"merges":[{"keep":1,"merge":[2],"reason',
                },
                'finish_reason': 'length',
              },
            ],
          }),
          200,
        ),
      );
      await expectLater(
        DeepSeekService.completeJson(
          apiKey: 'k',
          messages: const [AiDiscussionMessage(role: 'user', content: 'json')],
          client: client,
        ),
        throwsA(isA<DeepSeekTruncatedException>()),
      );
    });
  });
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/ai_discussion_message.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/unit_test_storage.dart';

void main() {
  // The chats are saved to the library's database (#477).
  setUpUnitTestStorage();

  group('StorageService.encodeAiDiscussions', () {
    String plain(Map<String, List<AiDiscussionMessage>> discussions) =>
        jsonEncode({
          for (final MapEntry(:key, value: messages) in discussions.entries)
            key: [for (final message in messages) message.toJson()],
        });

    AiDiscussionMessage message(String role, String content) =>
        AiDiscussionMessage(
          role: role,
          content: content,
          createdAt: DateTime.utc(2026, 12, 6, 14, 42),
        );

    test('gives what jsonEncode gives', () {
      expect(StorageService.encodeAiDiscussions({}), '{}');
      final discussions = {
        'vocab:1': [
          message('user', 'What does "먹다" mean?'),
          message('assistant', 'It means **to eat**.\n\n```yaml\na: b\n```'),
        ],
        'lesson:"2"': <AiDiscussionMessage>[],
        'vocab:3': [const AiDiscussionMessage(role: 'user', content: '\\')],
      };
      expect(
        StorageService.encodeAiDiscussions(discussions),
        plain(discussions),
      );
    });

    test('keeps up as chats change', () {
      final first = [message('user', 'one')];
      final second = [message('user', 'two')];
      final discussions = {'a': first, 'b': second};
      expect(
        StorageService.encodeAiDiscussions(discussions),
        plain(discussions),
      );

      // A message added as a new list, as the app does.
      discussions['a'] = [...first, message('assistant', 'reply')];
      expect(
        StorageService.encodeAiDiscussions(discussions),
        plain(discussions),
      );

      // A list changed in place is encoded again too.
      second.add(message('assistant', 'in place'));
      expect(
        StorageService.encodeAiDiscussions(discussions),
        plain(discussions),
      );

      discussions.remove('a');
      expect(
        StorageService.encodeAiDiscussions(discussions),
        plain(discussions),
      );
    });

    test('chats load oldest first, by their first message (#477)', () async {
      SharedPreferences.setMockInitialValues({});
      AiDiscussionMessage at(String content, int day) => AiDiscussionMessage(
        role: 'user',
        content: content,
        createdAt: DateTime.utc(2026, 11, day),
      );
      await StorageService.saveAiDiscussions({
        // Saved in the order of their ids, as the database loads them.
        'a:newest': [at('a', 9)],
        'b:oldest': [at('b2', 5), at('b1', 1)],
        'c:undated': [AiDiscussionMessage(role: 'user', content: 'c')],
        'd:middle': [at('d', 3), at('d2', 20)],
        'e:also-middle': [at('e', 3)],
      });

      final loaded = await StorageService.loadAiDiscussions();
      expect(loaded.keys, [
        'c:undated',
        'b:oldest',
        'd:middle',
        'e:also-middle',
        'a:newest',
      ]);
    });

    test('saves chats that load back the same', () async {
      SharedPreferences.setMockInitialValues({});
      final discussions = {
        'vocab:1': [message('user', 'q'), message('assistant', 'a')],
      };
      await StorageService.saveAiDiscussions(discussions);
      discussions['vocab:1'] = [
        ...discussions['vocab:1']!,
        message('user', 'next'),
      ];
      await StorageService.saveAiDiscussions(discussions);

      final loaded = await StorageService.loadAiDiscussions();
      expect(loaded.keys, ['vocab:1']);
      expect(
        [for (final m in loaded['vocab:1']!) m.content],
        ['q', 'a', 'next'],
      );
    });
  });
}

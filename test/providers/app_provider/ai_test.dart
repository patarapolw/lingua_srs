import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/ai/lesson_ai_prompt.dart';
import 'package:lingua_srs/services/ai/deepseek_service.dart';
import 'package:lingua_srs/services/ai/vocab_ai_service.dart';

import '../../support/unit_test_storage.dart';
import '../../support/shared_vocab_fixtures.dart';

void main() {
  setUpUnitTestStorage();

  group('Shared vocabulary details across lessons', () {
    group('AI assistance', () {
      http.Response ok(Object content) => http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {'content': jsonEncode(content)},
            },
          ],
        }),
        200,
      );

      http.Response cutOff() => http.Response(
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
      );

      String lessonOf(String title, String prefix, int count) =>
          '''
---
vocabulary:
  adjectives:
${[for (var i = 0; i < count; i++) '    - ko: 단어$i\n      en: $prefix$i'].join('\n')}
---
# $title
''';

      /// An answer that merges the first two words of the request.
      const mergeFirstTwo = {
        'merges': [
          {
            'keep': 1,
            'merge': [2],
            'reason': 'same',
          },
        ],
      };

      /// What a search that checked everything suggests.
      List<VocabMergeSuggestion> suggestionsOf(VocabMergeSearch search) {
        expect(search.unchecked, isEmpty);
        expect(search.error, isNull);
        return search.suggestions;
      }

      test('canUseAi follows the key and a rejected key', () async {
        final provider = await newProvider();
        expect(provider.canUseAi, isFalse);
        await provider.setDeepSeekApiKey('k');
        expect(provider.canUseAi, isTrue);

        final client = MockClient((_) async => http.Response('bad', 401));
        await expectLater(
          provider.suggestVocabMerges(client: client).then(suggestionsOf),
          completion(isEmpty),
        );
        // no candidate groups yet, so no request was made and the key stays valid
        expect(provider.canUseAi, isTrue);

        await provider.importYaml(
          adjYaml('L1', '美しい', 'beautiful', reading: 'うつくしい'),
        );
        await provider.importYaml(
          adjYaml('L2', '美しい', 'to be beautiful', reading: 'うつくしい'),
        );
        await expectLater(
          provider.suggestVocabMerges(client: client),
          throwsA(isA<DeepSeekException>()),
        );
        expect(provider.canUseAi, isFalse);
        expect(provider.rejectedDeepSeekApiKey, 'k');
        // Retry says that the key was rejected, not that there is none.
        await expectLater(
          provider.suggestVocabMerges(client: client),
          throwsA(
            isA<DeepSeekException>().having(
              (error) => '$error',
              'message',
              contains('rejected your API key'),
            ),
          ),
        );

        await provider.setDeepSeekApiKey('new-key');
        expect(provider.canUseAi, isTrue);
        expect(provider.rejectedDeepSeekApiKey, isNull);
        provider.dispose();
      });

      test(
        'suggestVocabMerges sends only same-target groups and prefers progress',
        () async {
          final provider = await newProvider();
          await provider.setDeepSeekApiKey('k');
          final a = await provider.importYaml(
            adjYaml('L1', '美しい', 'beautiful', reading: 'うつくしい'),
          );
          final b = await provider.importYaml(
            adjYaml('L2', '美しい', 'to be beautiful', reading: 'うつくしい'),
          );
          await provider.importYaml(
            vocabYamlFor('L3', '梨', 'pear', reading: 'なし'),
          );
          only(b).cardTargetToNative.repetitions = 5;

          final client = MockClient((request) async {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            final user = (body['messages'] as List)[1]['content'] as String;
            expect(user, contains('美しい'));
            expect(user, isNot(contains('pear')));
            expect(user, isNot(contains('auto-')));
            return ok({
              'merges': [
                {
                  'keep': 1,
                  'merge': [2],
                  'reason': 'same',
                },
              ],
            });
          });

          final suggestions = suggestionsOf(
            await provider.suggestVocabMerges(client: client),
          );
          expect(suggestions.single.keepId, only(b).id);
          expect(suggestions.single.mergeIds, [only(a).id]);
          provider.dispose();
        },
      );

      test('merge suggestions leave out words split apart (#478)', () async {
        final provider = await newProvider();
        await provider.setDeepSeekApiKey('k');
        final a = await provider.importYaml(
          adjYaml('L1', '美しい', 'beautiful', reading: 'うつくしい'),
        );
        final b = await provider.importYaml(
          adjYaml('L2', '美しい', 'to be beautiful', reading: 'うつくしい'),
        );
        await provider.recordSplit(
          original: only(a),
          word: only(b),
          lessonId: b.id,
        );
        final client = MockClient(
          (_) async => ok({
            'merges': [
              {
                'keep': 1,
                'merge': [2],
                'reason': 'same',
              },
            ],
          }),
        );

        expect(
          suggestionsOf(await provider.suggestVocabMerges(client: client)),
          isEmpty,
        );
        expect(
          await provider.suggestMergesForVocab(only(a), client: client),
          isEmpty,
        );
        provider.dispose();
      });

      test(
        'suggestEnKoHint feeds all same-POS vocab and maps numbers back',
        () async {
          final provider = await newProvider();
          await provider.setDeepSeekApiKey('k');
          final big = await provider.importYaml(
            adjYaml('L1', '大きい', 'big', reading: 'おおきい'),
          );
          final wide = await provider.importYaml(
            adjYaml('L2', '広い', 'wide', reading: 'ひろい'),
          );
          await provider.importYaml(
            adjYaml('L3', '小さい', 'small', reading: 'ちいさい'),
          );
          await provider.importYaml(
            adjYaml('L4', '大きい', 'to be big', reading: 'おおきい'),
          ); // same form
          await provider.importYaml(
            vocabYamlFor('L5', '梨', 'pear', reading: 'なし'),
          );

          final client = MockClient((request) async {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            final user = jsonDecode(
              (body['messages'] as List)[1]['content'] as String,
            ) as Map<String, dynamic>;
            final pool = user['pool'] as String;
            expect(pool, contains('1|広い|wide'));
            expect(pool, contains('2|小さい|small'));
            expect(pool, isNot(contains('pear')));
            expect(pool, isNot(contains('to be big')));
            expect(pool, isNot(contains('auto-')));
            return ok({
              'hint': 'general size',
              'similar': [
                {'n': 1, 'hint': 'area or width'},
              ],
            });
          });

          final result = await provider.suggestEnKoHint(
            only(big),
            client: client,
          );
          expect(result.hint, 'general size');
          expect(result.similar.single.id, only(wide).id);
          provider.dispose();
        },
      );

      test('suggestEnKoHint sends same-front cards of the word\'s language '
          'only (#466)', () async {
        final provider = await newProvider();
        await provider.setDeepSeekApiKey('k');
        final big = await provider.importYaml(
          adjYaml('L1', '크다', 'big', language: 'ko'),
        );
        final large = await provider.importYaml(
          adjYaml('L2', '거대하다', 'big', language: 'ko'),
        );
        final japanese = await provider.importYaml('''
---
target: ja
meaning: en
vocabulary:
  adjectives:
    - target: 大きい
      meaning: big
---
# L3
''');
        for (final lesson in [big, large, japanese]) {
          only(lesson).cardNativeToTarget.isEnabled = true;
        }

        final client = MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final user = jsonDecode(
            (body['messages'] as List)[1]['content'] as String,
          ) as Map<String, dynamic>;
          final sameFront = [
            for (final entry in user['sameFront'] as List) entry['word'],
          ];
          expect(sameFront, ['거대하다']);
          return ok({'hint': 'size', 'similar': []});
        });

        await provider.suggestEnKoHint(only(big), client: client);
        provider.dispose();
      });

      test('hints compare a word with words of its own language, whichever '
          'language is shown (#466)', () async {
        final provider = await newProvider();
        await provider.setDeepSeekApiKey('k');
        await provider.importYaml(adjYaml('L1', '작다', 'small', language: 'ko'));
        final japanese = await provider.importYaml('''
---
target: ja
meaning: en
vocabulary:
  adjectives:
    - target: 大きい
      meaning: big
    - target: 小さい
      meaning: small
  nouns:
    - target: 学生
      meaning: student
---
# L2
''');
        await provider.importYaml('''
---
target: zh-CN
meaning: en
vocabulary:
  nouns:
    - target: 学生
      meaning: student
---
# L3
''');
        await provider.setActiveLanguage('zh-cn');
        final big = japanese.vocabularies.first;
        final student = japanese.vocabularies.last;

        // EN ➔ JA: the pool is Japanese, not the Korean or Mandarin shown.
        final client = MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final user = jsonDecode(
            (body['messages'] as List)[1]['content'] as String,
          ) as Map<String, dynamic>;
          expect(user['pool'], '1|小さい|small');
          return ok({'hint': '', 'similar': []});
        });
        await provider.suggestEnKoHint(big, client: client);

        // JA ➔ EN: Mandarin 学生 is spelled the same but is another
        // language's word, so nothing is asked.
        final noRequest = MockClient((_) async {
          fail('No request expected');
        });
        final result = await provider.suggestKoEnHint(
          student,
          client: noRequest,
        );
        expect(result.similar, isEmpty);
        provider.dispose();
      });

      test('suggestKoEnHint sends only same-spelling entries', () async {
        final provider = await newProvider();
        await provider.setDeepSeekApiKey('k');
        // Korean, where 배 is both a pear and a stomach.
        final pear = await provider.importYaml(
          vocabYamlFor('L1', '배', 'pear', language: 'ko'),
        );
        await provider.importYaml(
          vocabYamlFor('L2', '배', 'stomach', language: 'ko'),
        );
        await provider.importYaml(adjYaml('L3', '크다', 'big', language: 'ko'));

        final client = MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final user = jsonDecode(
            (body['messages'] as List)[1]['content'] as String,
          ) as Map<String, dynamic>;
          expect(user['others'], '1|nouns|stomach');
          expect(request.body, isNot(contains('크다')));
          return ok({
            'hint': 'fruit',
            'similar': [
              {'n': 1, 'hint': 'body part'},
            ],
          });
        });

        final result = await provider.suggestKoEnHint(
          only(pear),
          client: client,
        );
        expect(result.hint, 'fruit');
        expect(result.similar.single.hint, 'body part');
        provider.dispose();
      });

      test(
        'suggestKoEnHint makes no request when nothing shares the spelling',
        () async {
          final provider = await newProvider();
          await provider.setDeepSeekApiKey('k');
          final big = await provider.importYaml(
            adjYaml('L1', '크다', 'big', language: 'ko'),
          );
          final client = MockClient((_) async {
            fail('no request expected');
          });
          final result = await provider.suggestKoEnHint(
            only(big),
            client: client,
          );
          expect(result.hint, '');
          expect(result.similar, isEmpty);
          provider.dispose();
        },
      );

      test('both hint suggestions report an auth failure', () async {
        final provider = await newProvider();
        await provider.setDeepSeekApiKey('k');
        final big = await provider.importYaml(
          adjYaml('L1', '大きい', 'big', reading: 'おおきい'),
        );
        await provider.importYaml(adjYaml('L2', '広い', 'wide', reading: 'ひろい'));
        final client = MockClient((_) async => http.Response('bad', 401));
        await expectLater(
          provider.suggestEnKoHint(only(big), client: client),
          throwsA(isA<DeepSeekException>()),
        );
        expect(provider.canUseAi, isFalse);
        provider.dispose();
      });

      test(
        'applyFrontHints is per direction, fills only blanks, and persists',
        () async {
          final provider = await newProvider();
          final a = await provider.importYaml(
            adjYaml('L1', '大きい', 'big', reading: 'おおきい'),
          );
          final b = await provider.importYaml(
            adjYaml('L2', '広い', 'wide', reading: 'ひろい'),
          );
          final aAgain = await provider.importYaml(
            adjYaml('L3', '大きい', 'big', reading: 'おおきい'),
          );
          only(b).cardNativeToTarget.frontHint = 'existing';

          final changed = await provider.applyFrontHints({
            only(a).id: 'general size',
            only(b).id: 'ignored',
          }, CardDirection.nativeToTarget);

          expect(changed, 1);
          expect(only(a).cardNativeToTarget.frontHint, 'general size');
          expect(
            only(aAgain).cardNativeToTarget.frontHint,
            'general size',
          ); // same id
          expect(only(a).cardTargetToNative.frontHint, ''); // other direction
          expect(only(b).cardNativeToTarget.frontHint, 'existing');

          final reloaded = await reload();
          expect(
            only(reloaded.lessons[0]).cardNativeToTarget.frontHint,
            'general size',
          );
          provider.dispose();
          reloaded.dispose();
        },
      );

      test('AI calls are refused without a key', () async {
        final provider = await newProvider();
        await expectLater(provider.suggestVocabMerges(), throwsStateError);
        provider.dispose();
      });

      test(
        'suggestVocabMerges packs requests by entry count (150 per request)',
        () async {
          final provider = await newProvider();
          await provider.setDeepSeekApiKey('k');
          await provider.importYaml(lessonOf('A', 'word ', 80));
          await provider.importYaml(
            lessonOf('B', 'to be word ', 80),
          ); // 80 groups, 160 entries
          var requests = 0;
          final client = MockClient((_) async {
            requests++;
            return ok({'merges': []});
          });
          expect(
            suggestionsOf(await provider.suggestVocabMerges(client: client)),
            isEmpty,
          );
          expect(requests, 2); // 75 groups (150 entries) + 5 groups
          provider.dispose();
        },
      );

      test(
        'a cut-off answer is retried in halves and nothing is lost',
        () async {
          final provider = await newProvider();
          await provider.setDeepSeekApiKey('k');
          await provider.importYaml(lessonOf('A', 'word ', 4));
          await provider.importYaml(lessonOf('B', 'to be word ', 4));
          var requests = 0;
          final client = MockClient((_) async {
            requests++;
            if (requests == 1) return cutOff(); // the whole batch of 4 groups
            return ok({
              'merges': [
                {
                  'keep': 1,
                  'merge': [2],
                  'reason': 'same',
                },
              ],
            });
          });
          final suggestions = suggestionsOf(
            await provider.suggestVocabMerges(client: client),
          );
          expect(requests, 3); // 1 failed + 2 halves
          expect(suggestions, hasLength(2));
          provider.dispose();
        },
      );

      test('unreadable JSON is retried the same way', () async {
        final provider = await newProvider();
        await provider.setDeepSeekApiKey('k');
        await provider.importYaml(lessonOf('A', 'word ', 2));
        await provider.importYaml(lessonOf('B', 'to be word ', 2));
        var requests = 0;
        final client = MockClient((_) async {
          requests++;
          if (requests == 1) {
            return http.Response(
              jsonEncode({
                'choices': [
                  {
                    'message': {'content': 'not json'},
                  },
                ],
              }),
              200,
            );
          }
          return ok({'merges': []});
        });
        expect(
          suggestionsOf(await provider.suggestVocabMerges(client: client)),
          isEmpty,
        );
        expect(requests, 3);
        provider.dispose();
      });

      test('a single group that keeps failing is left unchecked, and the '
          'others are not lost', () async {
        final provider = await newProvider();
        await provider.setDeepSeekApiKey('k');
        await provider.importYaml(lessonOf('A', 'word ', 2));
        await provider.importYaml(lessonOf('B', 'to be word ', 2));
        var requests = 0;
        final client = MockClient(
          // Both groups, then the first: cut off. The second is answered.
          (_) async => ++requests < 3 ? cutOff() : ok(mergeFirstTwo),
        );
        final search = await provider.suggestVocabMerges(client: client);
        expect(requests, 3);
        expect(search.suggestions, hasLength(1));
        expect(search.unchecked, hasLength(1));
        expect(search.uncheckedWords, 2);
        expect(search.error, isA<DeepSeekTruncatedException>());
        provider.dispose();
      });

      for (final (name, status) in [('busy', 503), ('a rejected key', 401)]) {
        test('a request that fails ($name) keeps what was found, and the rest '
            'can be asked for alone (#659)', () async {
          final provider = await newProvider();
          await provider.setDeepSeekApiKey('k');
          await provider.importYaml(lessonOf('A', 'word ', 160));
          await provider.importYaml(lessonOf('B', 'to be word ', 160));
          // 160 groups of 2: requests of 75, 75 and 10 groups.
          final asked = <String>[];
          var fail = true;
          final client = MockClient((request) async {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            asked.add((body['messages'] as List)[1]['content'] as String);
            if (fail && asked.length == 2) return http.Response('no', status);
            return ok(mergeFirstTwo);
          });
          final first = await provider.suggestVocabMerges(client: client);
          expect(asked, hasLength(2), reason: 'it stops at the failure');
          expect(first.suggestions, hasLength(1));
          expect(first.uncheckedWords, 170);
          expect(first.error, isA<DeepSeekException>());
          expect(provider.canUseAi, status != 401);

          if (status == 401) await provider.setDeepSeekApiKey('new');
          fail = false;
          final rest = await provider.suggestVocabMerges(
            only: first.unchecked,
            client: client,
          );
          expect(asked, hasLength(4));
          expect(asked[2], asked[1], reason: 'it starts with what failed');
          expect(rest.suggestions, hasLength(2));
          expect(rest.unchecked, isEmpty);
          expect(rest.error, isNull);
          provider.dispose();
        });
      }

      test('one word with an unreadable answer is an error, not a word with '
          'no duplicates', () async {
        final provider = await newProvider();
        await provider.setDeepSeekApiKey('k');
        final a = await provider.importYaml(lessonOf('A', 'word ', 1));
        await provider.importYaml(lessonOf('B', 'to be word ', 1));
        await expectLater(
          provider.suggestMergesForVocab(
            only(a),
            client: MockClient((_) async => cutOff()),
          ),
          throwsA(isA<DeepSeekTruncatedException>()),
        );
        provider.dispose();
      });

      test(
        'suggestMergesForVocab sends only the same-spelling group',
        () async {
          final provider = await newProvider();
          await provider.setDeepSeekApiKey('k');
          final l1 = await provider.importYaml(
            adjYaml('L1', '美しい', 'beautiful', reading: 'うつくしい'),
          );
          final l2 = await provider.importYaml(
            adjYaml('L2', '美しい', 'to be beautiful', reading: 'うつくしい'),
          );
          // Another word spelled the same twice: はし, a bridge and
          // chopsticks, not this word's group.
          await provider.importYaml(vocabYamlFor('L3', 'はし', 'bridge'));
          await provider.importYaml(vocabYamlFor('L4', 'はし', 'chopsticks'));

          var requests = 0;
          final client = MockClient((request) async {
            requests++;
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            final user = (body['messages'] as List)[1]['content'] as String;
            expect(user, contains('美しい'));
            expect(user, isNot(contains('bridge')));
            expect(user, isNot(contains('auto-')));
            return ok({
              'merges': [
                {
                  'keep': 1,
                  'merge': [2],
                  'reason': 'same',
                },
              ],
            });
          });

          final suggestions = await provider.suggestMergesForVocab(
            only(l1),
            client: client,
          );
          expect(requests, 1);
          expect(suggestions.single.keepId, only(l1).id);
          expect(suggestions.single.mergeIds, [only(l2).id]);
          provider.dispose();
        },
      );

      test(
        'suggestMergesForVocab drops suggestions that do not involve the vocab',
        () async {
          final provider = await newProvider();
          await provider.setDeepSeekApiKey('k');
          final l1 = await provider.importYaml(
            adjYaml('L1', '美しい', 'beautiful', reading: 'うつくしい'),
          );
          await provider.importYaml(
            adjYaml('L2', '美しい', 'to be beautiful', reading: 'うつくしい'),
          );
          await provider.importYaml(
            adjYaml('L3', '美しい', 'lovely', reading: 'うつくしい'),
          );
          // entries: 1 = this vocab, 2 and 3 = the others; the AI merges 2 and 3 only
          final client = MockClient(
            (_) async => ok({
              'merges': [
                {
                  'keep': 2,
                  'merge': [3],
                  'reason': 'same',
                },
              ],
            }),
          );
          expect(
            await provider.suggestMergesForVocab(only(l1), client: client),
            isEmpty,
          );
          provider.dispose();
        },
      );

      test(
        'suggestMergesForVocab makes no request when nothing is spelled alike',
        () async {
          final provider = await newProvider();
          await provider.setDeepSeekApiKey('k');
          final l1 = await provider.importYaml(
            adjYaml('L1', '美しい', 'beautiful', reading: 'うつくしい'),
          );
          final client = MockClient((_) async {
            fail('no request expected');
          });
          expect(
            await provider.suggestMergesForVocab(only(l1), client: client),
            isEmpty,
          );
          provider.dispose();
        },
      );

      test('suggestMergesForVocab reports an auth failure', () async {
        final provider = await newProvider();
        await provider.setDeepSeekApiKey('k');
        final l1 = await provider.importYaml(
          adjYaml('L1', '美しい', 'beautiful', reading: 'うつくしい'),
        );
        await provider.importYaml(
          adjYaml('L2', '美しい', 'to be beautiful', reading: 'うつくしい'),
        );
        final client = MockClient((_) async => http.Response('bad', 401));
        await expectLater(
          provider.suggestMergesForVocab(only(l1), client: client),
          throwsA(isA<DeepSeekException>()),
        );
        expect(provider.canUseAi, isFalse);
        provider.dispose();
      });
    });
  });

  group('AI instructions by language', () {
    test('each language has its own, and Mandarin regions share one', () async {
      final provider = await newProvider();
      await provider.setLanguageAiInstructions(
        'ko-KR',
        ' Give Hanja readings ',
      );
      await provider.setLanguageAiInstructions(
        'zh-tw',
        'Explain each character',
      );

      expect(provider.languageAiInstructions('ko'), 'Give Hanja readings');
      expect(
        provider.languageAiInstructions('zh-TW'),
        'Explain each character',
      );
      expect(
        provider.languageAiInstructions('zh-CN'),
        'Explain each character',
      );
      expect(provider.languageAiInstructions('zh'), 'Explain each character');
      expect(provider.languageAiInstructions('zh-HK'), isEmpty);
      expect(provider.languageAiInstructions('ja'), isEmpty);

      await provider.setLanguageAiInstructions('zh-cn', '  ');
      expect(provider.languageAiInstructions('zh-TW'), isEmpty);
      expect(provider.languageAiInstructions('ko'), 'Give Hanja readings');
    });

    test('a Chinese chat gets the general and Chinese instructions, not the '
        'Korean ones', () async {
      final provider = await newProvider();
      await provider.setAiInstructions('I am an ESL learner.');
      await provider.setLanguageAiInstructions('ko', 'Give Hanja readings.');
      await provider.setLanguageAiInstructions('zh-TW', 'Explain tones.');

      final prompt = LessonAiPrompt.withInstructions(
        'base',
        provider.aiInstructions,
        languageInstructions: provider.languageAiInstructions('zh-CN'),
        languageName: 'Mandarin Chinese',
      );

      expect(prompt, contains('I am an ESL learner.'));
      expect(prompt, contains('Explain tones.'));
      expect(prompt, isNot(contains('Hanja')));
    });

    test('survive a restart', () async {
      final provider = await newProvider();
      await provider.setLanguageAiInstructions('ko', 'Give Hanja readings.');
      await provider.setLanguageAiInstructions('zh-TW', 'Explain tones.');

      final restarted = AppProvider();
      while (restarted.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }

      expect(restarted.languageAiInstructions('ko'), 'Give Hanja readings.');
      expect(restarted.languageAiInstructions('zh-CN'), 'Explain tones.');
    });
  });
}

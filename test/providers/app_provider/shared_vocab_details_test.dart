import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/shared_vocab.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/unit_test_storage.dart';
import '../../support/shared_vocab_fixtures.dart';

void main() {
  setUpUnitTestStorage();

  group('Shared vocabulary details across lessons', () {
    test('Duplicates share one SharedVocab, also after reload', () async {
      final provider = await newProvider();
      final first = await provider.importYaml(lessonYaml('Lesson 1'));
      final second = await provider.importYaml(lessonYaml('Lesson 2'));
      expect(identical(pear(first).shared, pear(second).shared), isTrue);

      final reloaded = await reload();
      expect(
        identical(
          pear(reloaded.lessons[0]).shared,
          pear(reloaded.lessons[1]).shared,
        ),
        isTrue,
      );
      provider.dispose();
      reloaded.dispose();
    });

    test('Owning lesson can still update its audio after reload', () async {
      final provider = await newProvider();
      await provider.importYaml(
        lessonYaml('Lesson 1', audio: 'https://a/1.mp3'),
      );
      final reloaded = await reload();
      final again = await reloaded.importYaml(
        lessonYaml('Lesson 1', audio: 'https://a/1b.mp3'),
      );
      expect(pear(again).audioUrl, 'https://a/1b.mp3');
      provider.dispose();
      reloaded.dispose();
    });

    test('Manual edit beats later imports', () async {
      final provider = await newProvider();
      final first = await provider.importYaml(
        lessonYaml('Lesson 1', audio: 'https://a/1.mp3'),
      );
      pear(first).audioUrl = 'https://a/manual.mp3';
      await provider.updateVocab(pear(first));
      final again = await provider.importYaml(
        lessonYaml('Lesson 1', audio: 'https://a/1b.mp3'),
      );
      expect(pear(again).audioUrl, 'https://a/manual.mp3');
      expect(
        pear(again).shared.alternates['audioUrl'],
        contains('https://a/1b.mp3'),
      );
      provider.dispose();
    });

    test('Manually cleared audio is not refilled by import', () async {
      final provider = await newProvider();
      final first = await provider.importYaml(
        lessonYaml('Lesson 1', audio: 'https://a/1.mp3'),
      );
      pear(first).audioUrl = null;
      await provider.updateVocab(pear(first));
      final second = await provider.importYaml(
        lessonYaml('Lesson 2', audio: 'https://a/2.mp3'),
      );
      expect(pear(second).audioUrl, isNull);
      provider.dispose();
    });

    test('Folder import fills old lessons that were not imported', () async {
      final provider = await newProvider();
      final old = await provider.importYaml(lessonYaml('Old lesson'));
      await provider.importParsedLessons([
        YamlParserService.parseLessonYaml(
          lessonYaml('New 1', audio: 'https://a/new.mp3'),
        ),
        YamlParserService.parseLessonYaml(lessonYaml('New 2')),
      ]);
      expect(pear(old).audioUrl, 'https://a/new.mp3');

      final reloaded = await reload();
      expect(pear(reloaded.lessons.first).audioUrl, 'https://a/new.mp3');
      provider.dispose();
      reloaded.dispose();
    });

    test(
      'Folder import never overwrites non-empty audio in old lessons',
      () async {
        final provider = await newProvider();
        final old = await provider.importYaml(
          lessonYaml('Old lesson', audio: 'https://a/old.mp3'),
        );
        await provider.importParsedLessons([
          YamlParserService.parseLessonYaml(
            lessonYaml('New 1', audio: 'https://a/new.mp3'),
          ),
        ]);
        expect(pear(old).audioUrl, 'https://a/old.mp3');
        provider.dispose();
      },
    );

    test('Legacy data migrates by recency, not list order', () async {
      final a = Lesson(
        targetLanguage: 'ko',
        id: 'a',
        title: 'Lesson A',
        vocabularies: [
          VocabItem(
            id: 'v1',
            targetWord: '배',
            translation: 'pear',
            pos: 'nouns',
          ),
        ],
      );
      final b = Lesson(
        targetLanguage: 'ko',
        id: 'b',
        title: 'Lesson B',
        vocabularies: [
          VocabItem(
            id: 'v1',
            targetWord: '배',
            translation: 'pear',
            pos: 'nouns',
            audioUrl: 'https://a/b.mp3',
          ),
        ],
      );
      b.vocabularies.single.cardTargetToNative
        ..repetitions = 3
        ..status = SrsStatus.review
        ..lastReviewed = DateTime(2026, 10, 1);
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_lessons': jsonEncode([a.toJson(), b.toJson()]),
        'lingua_srs_sentences': '[]',
      });
      final provider = await reload();
      final la = provider.lessons[0].vocabularies.single;
      final lb = provider.lessons[1].vocabularies.single;
      expect(identical(la.shared, lb.shared), isTrue);
      expect(la.audioUrl, 'https://a/b.mp3');
      expect(la.cardTargetToNative.repetitions, 3);
      provider.dispose();
    });

    test(
      'Changing a vocab id splits it off without touching siblings',
      () async {
        final provider = await newProvider();
        final first = await provider.importYaml(
          lessonYaml('Lesson 1', audio: 'https://a/1.mp3'),
        );
        final second = await provider.importYaml(lessonYaml('Lesson 2'));
        final original = pear(first);
        final previousId = original.id;
        original
          ..id = 'custom-pear'
          ..idIsExplicit = true;
        provider.rebindVocabId(original, previousId);
        original.audioUrl = 'https://a/split.mp3';
        await provider.updateVocab(original, previousId: previousId);

        expect(pear(second).audioUrl, 'https://a/1.mp3');
        expect(
          identical(
            pear(first).cardTargetToNative,
            pear(second).cardTargetToNative,
          ),
          isFalse,
        );
        provider.dispose();
      },
    );

    test(
      'Conflicting audio: first lesson wins, the other is kept as an alternate',
      () async {
        final provider = await newProvider();
        await provider.importYaml(
          lessonYaml('Lesson 1', audio: 'https://a/1.mp3'),
        );
        await provider.importYaml(
          lessonYaml('Lesson 2', audio: 'https://a/2.mp3'),
        );
        final [first, second] = provider.lessons;
        expect(pear(first).audioUrl, 'https://a/1.mp3');
        expect(pear(second).audioUrl, 'https://a/1.mp3');
        expect(pear(second).shared.alternates['audioUrl'], ['https://a/2.mp3']);
        provider.dispose();
      },
    );

    test('Only the owning lesson replaces shared audio on re-import', () async {
      final provider = await newProvider();
      await provider.importYaml(
        lessonYaml('Lesson 1', audio: 'https://a/1.mp3'),
      );
      await provider.importYaml(
        lessonYaml('Lesson 2', audio: 'https://a/2.mp3'),
      );

      await provider.importYaml(
        lessonYaml('Lesson 2', audio: 'https://a/2b.mp3'),
      ); // non-owner
      expect(pear(provider.lessons[0]).audioUrl, 'https://a/1.mp3');

      await provider.importYaml(
        lessonYaml('Lesson 1', audio: 'https://a/1b.mp3'),
      ); // owner
      expect(pear(provider.lessons[0]).audioUrl, 'https://a/1b.mp3');
      expect(pear(provider.lessons[1]).audioUrl, 'https://a/1b.mp3');
      provider.dispose();
    });

    test('Notes and disambiguation fill only when empty', () async {
      final provider = await newProvider();
      await provider.importYaml(
        lessonYaml('Lesson 1', notes: 'first note', disambiguation: 'fruit'),
      );
      await provider.importYaml(lessonYaml('Lesson 2', notes: 'second note'));
      final [first, second] = provider.lessons;
      expect(pear(second).notes, 'first note');
      expect(pear(second).shared.alternates['notes'], ['second note']);
      expect(pear(second).disambiguation, 'fruit');
      expect(pear(first).notes, 'first note');
      provider.dispose();
    });

    test(
      'A stored SharedVocab record wins over diverging legacy copies',
      () async {
        Lesson lesson(String id, String? audio) => Lesson(
          targetLanguage: 'ko',
          id: id,
          title: 'Lesson $id',
          vocabularies: [
            VocabItem(
              id: 'v1',
              targetWord: '배',
              translation: 'pear',
              pos: 'nouns',
              audioUrl: audio,
            ),
          ],
        );
        final stored = SharedVocab(
          audioUrl: 'https://a/stored.mp3',
          cardTargetToNative: SrsCard(direction: CardDirection.targetToNative)
            ..repetitions = 7,
          cardNativeToTarget: SrsCard(direction: CardDirection.nativeToTarget),
        );
        SharedPreferences.setMockInitialValues({
          'lingua_srs_windows_legacy_migration_complete': true,
          'lingua_srs_lessons': jsonEncode([
            lesson('a', 'https://a/x.mp3').toJson(),
            lesson('b', null).toJson(),
          ]),
          'lingua_srs_shared_vocab': jsonEncode({'v1': stored.toJson()}),
          'lingua_srs_sentences': '[]',
        });
        final provider = await reload();
        final [a, b] = provider.lessons
            .map((l) => l.vocabularies.single)
            .toList();
        expect(identical(a.shared, b.shared), isTrue);
        expect(a.audioUrl, 'https://a/stored.mp3');
        expect(a.cardTargetToNative.repetitions, 7);
        provider.dispose();
      },
    );

    test('A corrupt shared record falls back to the legacy copies', () async {
      Lesson lesson(String id, String? audio) => Lesson(
        targetLanguage: 'ko',
        id: id,
        title: 'Lesson $id',
        vocabularies: [
          VocabItem(
            id: 'v1',
            targetWord: '배',
            translation: 'pear',
            pos: 'nouns',
            audioUrl: audio,
          ),
        ],
      );
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_lessons': jsonEncode([
          lesson('a', null).toJson(),
          lesson('b', 'https://a/b.mp3').toJson(),
        ]),
        'lingua_srs_shared_vocab': '{"v1": {"cardTargetToNative": 5}}',
        'lingua_srs_sentences': '[]',
      });
      final provider = await reload();
      final [a, b] = provider.lessons
          .map((l) => l.vocabularies.single)
          .toList();
      expect(identical(a.shared, b.shared), isTrue);
      expect(a.audioUrl, 'https://a/b.mp3');
      provider.dispose();
    });

    test('Later duplicate inherits audio from the earlier lesson', () async {
      final provider = await newProvider();
      await provider.importYaml(
        lessonYaml('Lesson 1', audio: 'https://a/1.mp3'),
      );
      final second = await provider.importYaml(lessonYaml('Lesson 2'));

      expect(pear(second).audioUrl, 'https://a/1.mp3');
      provider.dispose();
    });

    test(
      'Earlier duplicate receives audio supplied by a later lesson',
      () async {
        final provider = await newProvider();
        final first = await provider.importYaml(lessonYaml('Lesson 1'));
        await provider.importYaml(
          lessonYaml('Lesson 2', audio: 'https://a/2.mp3'),
        );

        expect(pear(first).audioUrl, 'https://a/2.mp3');
        provider.dispose();
      },
    );

    test('Filled details survive a reload', () async {
      final provider = await newProvider();
      await provider.importYaml(
        lessonYaml('Lesson 1', audio: 'https://a/1.mp3'),
      );
      await provider.importYaml(lessonYaml('Lesson 2'));

      final reloaded = AppProvider();
      while (reloaded.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(
        reloaded.lessons.map((l) => pear(l).audioUrl),
        everyElement('https://a/1.mp3'),
      );
      provider.dispose();
      reloaded.dispose();
    });

    test('Re-import without audio does not erase existing audio', () async {
      final provider = await newProvider();
      await provider.importYaml(
        lessonYaml('Lesson 1', audio: 'https://a/1.mp3'),
      );
      final again = await provider.importYaml(lessonYaml('Lesson 1'));

      expect(pear(again).audioUrl, 'https://a/1.mp3');
      provider.dispose();
    });

    test('Importing under an existing lesson name adds vocabulary and keeps the rest', () async {
      final provider = await newProvider();
      final first = await provider.importYaml(lessonYaml('Lesson 1'));
      pear(first).cardTargetToNative.repetitions = 3;

      final again = await provider.importYaml('''
---
vocabulary:
  nouns:
    - ko: 사과
      en: apple
---
# Lesson 1
''');

      expect(
        provider.lessons.where((lesson) => lesson.title == 'Lesson 1'),
        hasLength(1),
      );
      expect(again.vocabularies.map((v) => v.translation).toSet(), {
        'pear',
        'apple',
      });
      expect(pear(again).cardTargetToNative.repetitions, 3);
      provider.dispose();
    });

    test('Re-import keeps ko_text when the new YAML omits it', () async {
      final provider = await newProvider();
      await provider.importYaml('''
---
vocabulary:
  nouns:
    - ko: 3개
      ko_text: 세 개
      en: three items
---
# Lesson 1
''');
      final again = await provider.importYaml('''
---
vocabulary:
  nouns:
    - ko: 3개
      en: three items
---
# Lesson 1
''');

      expect(again.vocabularies.single.ttsText, '세 개');
      provider.dispose();
    });

    test('Progress stays shared while details sync', () async {
      final provider = await newProvider();
      final first = await provider.importYaml(lessonYaml('Lesson 1'));
      final second = await provider.importYaml(
        lessonYaml('Lesson 2', audio: 'https://a/2.mp3'),
      );

      expect(
        identical(
          pear(first).cardTargetToNative,
          pear(second).cardTargetToNative,
        ),
        isTrue,
      );
      provider.dispose();
    });

    test('addVocabToLesson fills details from an existing duplicate', () async {
      final provider = await newProvider();
      await provider.importYaml(
        lessonYaml('Lesson 1', audio: 'https://a/1.mp3'),
      );
      final other = await provider.importYaml(
        vocabYamlFor('Lesson 2', 'りんご', 'apple'),
      );
      final added = VocabItem(
        targetWord: '梨',
        reading: 'なし',
        translation: 'pear',
        pos: 'nouns',
      );
      await provider.addVocabToLesson(other.id, added);

      expect(added.audioUrl, 'https://a/1.mp3');
      provider.dispose();
    });

    test('Batch import fills details through importParsedLessons', () async {
      final provider = await newProvider();
      final results = await provider.importParsedLessons([
        YamlParserService.parseLessonYaml(
          lessonYaml('Lesson 1', audio: 'https://a/1.mp3'),
        ),
        YamlParserService.parseLessonYaml(lessonYaml('Lesson 2')),
      ]);

      expect(pear(results[1]).audioUrl, 'https://a/1.mp3');
      provider.dispose();
    });
  });
}

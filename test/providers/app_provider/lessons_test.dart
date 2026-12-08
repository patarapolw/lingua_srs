import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/unit_test_storage.dart';

void main() {
  setUpUnitTestStorage();

  group('Lessons: import, edits and hierarchy', () {
    test('a saved lesson order reaches the screens before it is written '
        '(#406)', () async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
      });
      final provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
      var notifications = 0;
      provider.addListener(() => notifications++);

      final saved = provider.saveLessonHierarchyOrder(['lesson:b', 'lesson:a']);
      // Still inside the call: the write hasn't finished.
      expect(notifications, 1);
      expect(provider.lessonHierarchyOrder, {'lesson:b': 0, 'lesson:a': 1});

      await saved;
      final reloadedProvider = AppProvider();
      while (reloadedProvider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(reloadedProvider.lessonHierarchyOrder, {
        'lesson:b': 0,
        'lesson:a': 1,
      });
      provider.dispose();
      reloadedProvider.dispose();
    });

    test(
      'Detects duplicate card prompts independently of context sentences',
      () async {
        SharedPreferences.setMockInitialValues({
          'lingua_srs_windows_legacy_migration_complete': true,
          'lingua_srs_lessons': '[]',
          'lingua_srs_sentences': '[]',
        });
        final provider = AppProvider();
        while (provider.isLoading) {
          await Future<void>.delayed(Duration.zero);
        }

        final lesson = await provider.importYaml('''
---
vocabulary:
  nouns:
    - ko: 배
      en: pear
      examples:
        - ko: 저는 **배**를 먹었어요
          en: I ate a **pear**
    - ko: 배
      en: boat
      examples:
        - ko: 저는 **배**를 탔어요
          en: I took a **boat**
    - ko: 사과
      en: fruit
    - ko: 과일
      en: fruit
---
# Lesson 1: Duplicate prompts
''');
        final pear = lesson.vocabularies.firstWhere(
          (vocab) => vocab.translation == 'pear',
        );
        final boat = lesson.vocabularies.firstWhere(
          (vocab) => vocab.translation == 'boat',
        );
        final apple = lesson.vocabularies.firstWhere(
          (vocab) => vocab.targetWord == '사과',
        );
        final fruit = lesson.vocabularies.firstWhere(
          (vocab) => vocab.targetWord == '과일',
        );
        apple.cardNativeToTarget.isEnabled = true;
        fruit.cardNativeToTarget.isEnabled = true;

        expect(
          provider.getDuplicateFrontVocabularies(
            pear,
            CardDirection.targetToNative,
          ),
          [boat],
        );
        expect(
          provider.getDuplicateFrontVocabularies(
            apple,
            CardDirection.nativeToTarget,
          ),
          [fruit],
        );
        expect(
          provider.getDuplicateFrontVocabularies(
            pear,
            CardDirection.nativeToTarget,
          ),
          isEmpty,
        );
        provider.dispose();
      },
    );

    test('Same-front cards count only in lessons of the same language '
        '(#466)', () async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_lessons': '[]',
        'lingua_srs_sentences': '[]',
      });
      final provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }

      Future<List<VocabItem>> import(String language, String words) async {
        final lesson = await provider.importYaml('''
---
target: $language
meaning: en
vocabulary:
  verbs:
$words
---
# Lesson $language
''');
        for (final vocab in lesson.vocabularies) {
          vocab.cardNativeToTarget.isEnabled = true;
        }
        return lesson.vocabularies;
      }

      final japanese = await import('ja', '''
    - target: 食べる
      meaning: to eat
    - target: 食う
      meaning: to eat''');
      final mainland = await import('zh-CN', '''
    - target: 吃
      meaning: to eat''');
      final taiwan = await import('zh-TW', '''
    - target: 喫
      meaning: to eat''');

      // Only the other Japanese card, not Mandarin's 吃 or 喫.
      expect(
        provider.getDuplicateFrontVocabularies(
          japanese.first,
          CardDirection.nativeToTarget,
        ),
        [japanese.last],
      );
      // Regions the language switch keeps apart don't warn either.
      expect(
        provider.getDuplicateFrontVocabularies(
          mainland.single,
          CardDirection.nativeToTarget,
        ),
        isEmpty,
      );
      // A word not yet in a lesson, as the edit dialog's draft, is checked
      // against the language it is given.
      final draft = VocabItem(
        targetWord: '喰らう',
        translation: 'to eat',
        pos: 'verbs',
      );
      expect(
        provider.getDuplicateFrontVocabularies(
          draft,
          CardDirection.nativeToTarget,
          language: 'zh-TW',
        ),
        [taiwan.single],
      );
      expect(
        provider.getDuplicateFrontVocabularies(
          draft,
          CardDirection.nativeToTarget,
          language: 'ja',
        ),
        unorderedEquals(japanese),
      );
      provider.dispose();
    });

    test(
      'Startup merges duplicate sentences in one pass and keeps audio',
      () async {
        final lesson = Lesson(
          targetLanguage: 'ko',
          id: 'lesson-with-duplicates',
          title: 'Duplicate sentences',
          vocabularies: [
            VocabItem(
              targetWord: '배',
              translation: 'pear',
              pos: 'nouns',
              sentenceIds: ['sentence-without-audio'],
            ),
            VocabItem(
              targetWord: '배',
              translation: 'boat',
              pos: 'nouns',
              sentenceIds: ['sentence-with-audio', 'sentence-without-audio'],
            ),
          ],
        );
        SharedPreferences.setMockInitialValues({
          'lingua_srs_windows_legacy_migration_complete': true,
          'lingua_srs_lessons': jsonEncode([lesson.toJson()]),
          'lingua_srs_sentences': jsonEncode([
            Sentence(
              id: 'sentence-without-audio',
              targetText: '저는 배를 탔어요',
              translationText: 'I took the boat.',
              lessonId: lesson.id,
            ).toJson(),
            Sentence(
              id: 'sentence-with-audio',
              targetText: '저는 **배**를 탔어요',
              translationText: 'I took the **boat**.',
              audioUrl: 'https://example.com/sentence.mp3',
              lessonId: lesson.id,
            ).toJson(),
          ]),
        });

        final provider = AppProvider();
        while (provider.isLoading) {
          await Future<void>.delayed(Duration.zero);
        }

        expect(provider.sentences, hasLength(1));
        expect(provider.sentences.single.id, 'sentence-with-audio');
        expect(
          provider.sentences.single.audioUrl,
          'https://example.com/sentence.mp3',
        );
        expect(provider.lessons.single.vocabularies[0].sentenceIds, [
          'sentence-with-audio',
        ]);
        expect(provider.lessons.single.vocabularies[1].sentenceIds, [
          'sentence-with-audio',
        ]);

        provider.dispose();
      },
    );

    test(
      'Reimport updates matching vocabulary and preserves SRS progress',
      () async {
        SharedPreferences.setMockInitialValues({
          'lingua_srs_windows_legacy_migration_complete': true,
          'lingua_srs_lessons': jsonEncode([
            Lesson(
              targetLanguage: 'ko',
              id: 'existing-lesson',
              title: 'Unit 2::Lesson 1',
              vocabularies: [
                VocabItem(
                  targetWord: '목적지',
                  translation: 'destination',
                  pos: 'nouns',
                  sentenceIds: ['old-sentence'],
                  cardTargetToNative: SrsCard(
                    id: 'reviewed-card',
                    direction: CardDirection.targetToNative,
                    repetitions: 3,
                    interval: 6,
                    status: SrsStatus.review,
                  ),
                ),
                VocabItem(
                  targetWord: '사용자 단어',
                  translation: 'custom word',
                  pos: 'nouns',
                  cardTargetToNative: SrsCard(
                    id: 'custom-card',
                    direction: CardDirection.targetToNative,
                    repetitions: 2,
                    interval: 4,
                    status: SrsStatus.review,
                  ),
                ),
              ],
            ).toJson(),
          ]),
          'lingua_srs_sentences': jsonEncode([
            Sentence(
              id: 'old-sentence',
              targetText: 'old example',
              translationText: 'old translation',
              lessonId: 'existing-lesson',
            ).toJson(),
          ]),
        });

        final provider = AppProvider();
        while (provider.isLoading) {
          await Future<void>.delayed(Duration.zero);
        }

        const frontmatter = r'''
---
vocabulary:
  nouns:
    - ko: 목적지
      audio: https://example.com/Lesson1v6.mp3
      en: destination
      examples:
        - ko: 우리가 **목적지**에 거의 도착했어요
          en: We have almost arrived at our **destination**
---
# Lesson 1: Describing Nouns with Verbs
''';
        final imported = await provider.importYaml(
          frontmatter,
          defaultUnitTitle: 'Unit 2',
        );

        expect(provider.lessons, hasLength(1));
        expect(imported.id, 'existing-lesson');
        expect(imported.unitTitle, 'Unit 2');
        expect(imported.displayTitle, 'Lesson 1: Describing Nouns with Verbs');
        expect(imported.vocabularies, hasLength(2));
        final refreshedVocab = imported.vocabularies.firstWhere(
          (vocab) => vocab.targetWord == '목적지',
        );
        final customVocab = imported.vocabularies.firstWhere(
          (vocab) => vocab.targetWord == '사용자 단어',
        );
        expect(refreshedVocab.audioUrl, 'https://example.com/Lesson1v6.mp3');
        expect(refreshedVocab.cardTargetToNative.id, 'reviewed-card');
        expect(refreshedVocab.cardTargetToNative.repetitions, 3);
        expect(refreshedVocab.cardTargetToNative.status, SrsStatus.review);
        expect(refreshedVocab.cardTargetToNative.isEnabled, isTrue);
        expect(customVocab.cardTargetToNative.repetitions, 2);
        expect(customVocab.cardTargetToNative.id, 'custom-card');
        expect(provider.sentences, hasLength(2));
        expect(
          provider.sentences.any((sentence) => sentence.id == 'old-sentence'),
          isTrue,
        );
        // The word was saved before the file's examples were kept, so the
        // import cannot tell which of its examples the file has dropped: it
        // keeps them and adds the file's.
        expect(provider.getSentencesForVocab(refreshedVocab), hasLength(2));

        final refreshedAgain = await provider.importYaml(
          frontmatter,
          defaultUnitTitle: 'Unit 2',
        );
        expect(provider.lessons, hasLength(1));
        expect(refreshedAgain.vocabularies, hasLength(2));
        expect(provider.sentences, hasLength(2));
        expect(refreshedVocab.cardTargetToNative.repetitions, 3);

        provider.dispose();
      },
    );

    test('Shared vocabulary IDs reuse SRS cards across lessons', () async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_lessons': '[]',
        'lingua_srs_sentences': '[]',
      });
      final provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }

      const first = '''
---
vocabulary:
  nouns:
    - ko: 배
      en: pear
---
# Lesson 1: Local
''';
      const second = '''
---
vocabulary:
  fruit:
    - ko: 배
      en: pear
  transport:
    - ko: 배
      en: boat
---
# Lesson 2: Shared Word
''';
      final firstLesson = await provider.importYaml(first);
      final firstVocab = firstLesson.vocabularies.single;
      firstVocab.cardTargetToNative.repetitions = 5;
      firstVocab.cardTargetToNative.status = SrsStatus.review;
      final secondLesson = await provider.importYaml(second);

      final shared = secondLesson.vocabularies
          .where((vocab) => vocab.translation == 'pear')
          .toList();
      final distinctMeaning = secondLesson.vocabularies.singleWhere(
        (vocab) => vocab.translation == 'boat',
      );
      expect(shared, hasLength(1));
      expect(
        identical(
          firstVocab.cardTargetToNative,
          shared.single.cardTargetToNative,
        ),
        isTrue,
      );
      expect(shared.single.cardTargetToNative.repetitions, 5);
      expect(distinctMeaning.id, isNot(shared.single.id));
      expect(provider.getStudyQueue(dueOnly: false), hasLength(2));
      provider.dispose();
    });

    test(
      'Batch import persists lessons and preserves shared SRS progress',
      () async {
        SharedPreferences.setMockInitialValues({
          'lingua_srs_windows_legacy_migration_complete': true,
          'lingua_srs_lessons': '[]',
          'lingua_srs_sentences': '[]',
        });
        final provider = AppProvider();
        while (provider.isLoading) {
          await Future<void>.delayed(Duration.zero);
        }
        var notificationCount = 0;
        provider.addListener(() => notificationCount++);

        final first = YamlParserService.parseLessonYaml('''
---
vocabulary:
  fruit:
    - ko: 배
      en: pear
---
# Lesson 1: Fruit
''');
        first.lesson.vocabularies.single.cardTargetToNative
          ..repetitions = 4
          ..status = SrsStatus.review;
        final second = YamlParserService.parseLessonYaml('''
---
vocabulary:
  food:
    - ko: 배
      en: pear
---
# Lesson 2: Food
''');

        final imported = await provider.importParsedLessons([first, second]);

        expect(imported, hasLength(2));
        expect(provider.lessons, hasLength(2));
        expect(
          identical(
            imported.first.vocabularies.single.cardTargetToNative,
            imported.last.vocabularies.single.cardTargetToNative,
          ),
          isTrue,
        );
        expect(
          imported.last.vocabularies.single.cardTargetToNative.repetitions,
          4,
        );
        expect(notificationCount, 1);
        provider.dispose();
      },
    );

    test(
      'App Markdown edits do not change imported source fingerprints',
      () async {
        SharedPreferences.setMockInitialValues({
          'lingua_srs_windows_legacy_migration_complete': true,
          'lingua_srs_lessons': '[]',
          'lingua_srs_sentences': '[]',
        });
        final provider = AppProvider();
        while (provider.isLoading) {
          await Future<void>.delayed(Duration.zero);
        }
        final importedSource = YamlParserService.parseLessonYaml('''
---
vocabulary:
  fruit:
    - ko: 배
      en: pear
---
# Lesson 1: Fruit
''');
        final lesson = (await provider.importParsedLessons([importedSource]))
            .single;
        await StorageService.saveImportedMarkdownSources({
          r'c:\lessons\fruit.md': 'source-fingerprint',
        });

        await provider.updateLessonMarkdown(lesson.id, '# Edited in the app');

        expect(await StorageService.loadImportedMarkdownSources(), {
          r'c:\lessons\fruit.md': 'source-fingerprint',
        });
        expect(provider.lessons.single.markdownContent, '# Edited in the app');
        provider.dispose();
      },
    );

    test('Deleting a section removes descendants and keeps the progress of a '
        'word that stays', () async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_lessons': '[]',
        'lingua_srs_sentences': '[]',
      });
      final provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }

      const frontmatter = '''
---
vocabulary:
  fruit:
    Local:
      Berries:
        Fresh:
          - ko: 배
            en: pear
          - ko: 딸기
            en: strawberry
  examples:
    - ko: 배
      en: pear
---
# Lesson 3: Deletion
''';
      final lesson = await provider.importYaml(frontmatter);
      final sharedVocab = lesson.vocabularies;
      expect(sharedVocab, hasLength(3));
      final sibling = sharedVocab.last;
      sibling.cardTargetToNative.repetitions = 4;
      sibling.cardTargetToNative.status = SrsStatus.review;

      await provider.deleteSection(lesson.id, ['FRUIT']);
      expect(lesson.vocabularies, hasLength(1));
      expect(lesson.vocabularies.single, same(sibling));
      expect(sibling.cardTargetToNative.repetitions, 4);
      expect(sibling.cardTargetToNative.status, SrsStatus.review);
      provider.dispose();
    });

    test('Deleting one copy of a word saved twice keeps the other\'s '
        'progress', () async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_lessons': '[]',
        'lingua_srs_sentences': '[]',
      });
      final provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
      final lesson = await provider.importYaml('''
---
vocabulary:
  nouns:
    - ko: 가게
      en: store
---
# Shopping
''');
      final kept = lesson.vocabularies.single;
      kept.cardTargetToNative
        ..repetitions = 4
        ..status = SrsStatus.review;
      // As an earlier re-import could leave it: the same word twice.
      final copy = VocabItem.fromJson(kept.toJson());
      lesson.vocabularies = [...lesson.vocabularies, copy];

      await provider.deleteVocab(lesson.id, copy);

      expect(lesson.vocabularies.single, same(kept));
      expect(kept.cardTargetToNative.repetitions, 4);
      expect(kept.cardTargetToNative.status, SrsStatus.review);
      provider.dispose();
    });

    test('Deleting a lesson group removes all lessons in that group', () async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_lessons': '[]',
        'lingua_srs_sentences': '[]',
      });
      final provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
      final first = await provider.importYaml(
        'Lesson: Lesson 1\nnouns:\n  - ko: 하나\n    en: one',
        defaultUnitTitle: 'Unit 1',
      );
      await provider.importYaml(
        'Lesson: Lesson 2\nnouns:\n  - ko: 둘\n    en: two',
        defaultUnitTitle: 'UNIT 1',
      );
      final remaining = await provider.importYaml(
        'Lesson: Theme 1\nnouns:\n  - ko: 셋\n    en: three',
        defaultUnitTitle: 'Theme',
      );
      expect(provider.lessons, hasLength(3));

      await provider.deleteLessonGroup(['unit 1']);

      expect(provider.lessons, hasLength(1));
      expect(provider.lessons.single, same(remaining));
      expect(provider.lessons.any((lesson) => lesson.id == first.id), isFalse);
      provider.dispose();
    });

    test('Resetting a lesson group resets nested lessons only', () async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_lessons': '[]',
        'lingua_srs_sentences': '[]',
      });
      final provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
      final directLesson = await provider.importYaml(
        'Lesson: Direct\nnouns:\n  - ko: 하나\n    en: one',
        defaultUnitTitle: 'Unit 1',
      );
      final nestedLesson = await provider.importYaml(
        'Lesson: Nested\nnouns:\n  - ko: 둘\n    en: two',
        defaultUnitTitle: 'Unit 1::Nested',
      );
      final otherLesson = await provider.importYaml(
        'Lesson: Other\nnouns:\n  - ko: 셋\n    en: three',
        defaultUnitTitle: 'Unit 10',
      );

      for (final lesson in provider.lessons) {
        for (final vocab in lesson.vocabularies) {
          for (final card in [
            vocab.cardTargetToNative,
            vocab.cardNativeToTarget,
          ]) {
            card
              ..repetitions = 4
              ..interval = 6
              ..status = SrsStatus.review;
          }
        }
      }

      await provider.resetLessonGroupSrs(['unit 1']);

      for (final lesson in [directLesson, nestedLesson]) {
        final cards = [
          lesson.vocabularies.single.cardTargetToNative,
          lesson.vocabularies.single.cardNativeToTarget,
        ];
        for (final card in cards) {
          expect(card.repetitions, 0);
          expect(card.interval, 0);
          expect(card.status, SrsStatus.isNew);
        }
      }
      expect(otherLesson.vocabularies.single.cardTargetToNative.repetitions, 4);
      expect(otherLesson.vocabularies.single.cardNativeToTarget.repetitions, 4);

      final reloadedProvider = AppProvider();
      while (reloadedProvider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
      final reloadedNested = reloadedProvider.lessons.singleWhere(
        (lesson) => lesson.id == nestedLesson.id,
      );
      expect(
        reloadedNested.vocabularies.single.cardTargetToNative.status,
        SrsStatus.isNew,
      );
      provider.dispose();
      reloadedProvider.dispose();
    });

    test(
      'Moving lessons and nested folders preserves their hierarchy',
      () async {
        SharedPreferences.setMockInitialValues({
          'lingua_srs_windows_legacy_migration_complete': true,
          'lingua_srs_lessons': '[]',
          'lingua_srs_sentences': '[]',
        });
        final provider = AppProvider();
        while (provider.isLoading) {
          await Future<void>.delayed(Duration.zero);
        }

        final movedLesson = await provider.importYaml(
          'Lesson: Lesson A\ntarget: ko\nnouns: []',
          defaultUnitTitle: 'Topic::Subtopic',
        );
        final nestedLesson = await provider.importYaml(
          'Lesson: Lesson B\ntarget: ko\nnouns: []',
          defaultUnitTitle: 'Topic::Subtopic::Inner',
        );
        await provider.setLessonFolderExpanded('folder:topic::subtopic', false);
        await provider.setLessonFolderExpanded(
          'folder:topic::subtopic::inner',
          true,
        );

        await provider.moveLessonToFolder(movedLesson.id, ['Other']);
        expect(movedLesson.folderPath, ['Other']);

        await provider.moveLessonGroup(['Topic', 'Subtopic'], ['Destination']);

        expect(movedLesson.folderPath, ['Other']);
        expect(nestedLesson.folderPath, ['Destination', 'Subtopic', 'Inner']);
        expect(
          provider.lessonFolderExpansion['folder:destination::subtopic'],
          isFalse,
        );
        expect(
          provider.lessonFolderExpansion['folder:destination::subtopic::inner'],
          isTrue,
        );
        await expectLater(
          provider.moveLessonGroup(
            ['Destination', 'Subtopic'],
            ['Destination', 'Subtopic', 'Inner'],
          ),
          throwsArgumentError,
        );

        final reloadedProvider = AppProvider();
        while (reloadedProvider.isLoading) {
          await Future<void>.delayed(Duration.zero);
        }
        expect(
          reloadedProvider.lessons
              .singleWhere((lesson) => lesson.id == nestedLesson.id)
              .folderPath,
          ['Destination', 'Subtopic', 'Inner'],
        );
        expect(
          reloadedProvider
              .lessonFolderExpansion['folder:destination::subtopic'],
          isFalse,
        );
        provider.dispose();
        reloadedProvider.dispose();
      },
    );

    test('Renaming a lesson folder preserves its hierarchy state', () async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_lessons': '[]',
        'lingua_srs_sentences': '[]',
      });
      final provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }

      final directLesson = await provider.importYaml(
        'Lesson: Lesson A\ntarget: ko\nnouns: []',
        defaultUnitTitle: 'Unit 1',
      );
      final nestedLesson = await provider.importYaml(
        'Lesson: Lesson B\ntarget: ko\nnouns: []',
        defaultUnitTitle: 'Unit 1::Grammar',
      );
      await provider.importYaml(
        'Lesson: Lesson C\ntarget: ko\nnouns: []',
        defaultUnitTitle: 'Unit 2',
      );
      await provider.setLessonFolderExpanded('folder:unit 1', false);
      await provider.setLessonFolderExpanded('folder:unit 1::grammar', true);
      await provider.saveLessonHierarchyOrder([
        'folder:unit 1',
        'folder:unit 1::grammar',
        'lesson:${directLesson.id}',
        'lesson:${nestedLesson.id}',
      ]);

      await expectLater(
        provider.renameLessonGroup(['Unit 1'], 'Unit 2'),
        throwsStateError,
      );
      await provider.renameLessonGroup(['Unit 1'], 'Custom Unit');

      expect(directLesson.folderPath, ['Custom Unit']);
      expect(nestedLesson.folderPath, ['Custom Unit', 'Grammar']);
      expect(provider.lessonFolderExpansion['folder:custom unit'], isFalse);
      expect(
        provider.lessonFolderExpansion['folder:custom unit::grammar'],
        isTrue,
      );
      expect(
        provider.lessonHierarchyOrder.keys,
        contains('folder:custom unit::grammar'),
      );
      expect(
        provider.lessonHierarchyOrder.keys,
        isNot(contains('folder:unit 1::grammar')),
      );

      final reloadedProvider = AppProvider();
      while (reloadedProvider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(
        reloadedProvider.lessons
            .singleWhere((lesson) => lesson.id == nestedLesson.id)
            .folderPath,
        ['Custom Unit', 'Grammar'],
      );
      provider.dispose();
      reloadedProvider.dispose();
    });

    test(
      'Moving into a not-yet-existing folder creates it, nested or not',
      () async {
        SharedPreferences.setMockInitialValues({
          'lingua_srs_windows_legacy_migration_complete': true,
          'lingua_srs_lessons': '[]',
          'lingua_srs_sentences': '[]',
        });
        final provider = AppProvider();
        while (provider.isLoading) {
          await Future<void>.delayed(Duration.zero);
        }

        final lesson = await provider.importYaml(
          'Lesson: Lesson A\ntarget: ko\nnouns: []',
        );
        final grouped = await provider.importYaml(
          'Lesson: Lesson B\ntarget: ko\nnouns: []',
          defaultUnitTitle: 'Old',
        );
        expect(lesson.folderPath, isEmpty);

        await provider.moveLessonToFolder(lesson.id, ['Unit 3', 'Grammar']);
        expect(lesson.folderPath, ['Unit 3', 'Grammar']);
        expect(lesson.displayTitle, 'Lesson A');

        await provider.moveLessonGroup(['Old'], ['Brand New', 'Parent']);
        expect(grouped.folderPath, ['Brand New', 'Parent', 'Old']);

        final reloadedProvider = AppProvider();
        while (reloadedProvider.isLoading) {
          await Future<void>.delayed(Duration.zero);
        }
        expect(
          reloadedProvider.lessons
              .singleWhere((candidate) => candidate.id == lesson.id)
              .folderPath,
          ['Unit 3', 'Grammar'],
        );
        expect(
          reloadedProvider.lessons
              .singleWhere((candidate) => candidate.id == grouped.id)
              .folderPath,
          ['Brand New', 'Parent', 'Old'],
        );
        provider.dispose();
        reloadedProvider.dispose();
      },
    );
  });
}

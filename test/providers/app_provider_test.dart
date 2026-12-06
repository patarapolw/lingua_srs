import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/storage/library_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/library_files.dart';
import '../support/unit_test_storage.dart';

void main() {
  setUpUnitTestStorage();

  group('Saved app state', () {
    test('Fresh install starts empty', () async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
      });
      final provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }

      expect(provider.lessons, isEmpty);
      expect(provider.sentences, isEmpty);
    });

    test(
      'Pronunciation options default off, are per target, and persist',
      () async {
        SharedPreferences.setMockInitialValues({
          'lingua_srs_windows_legacy_migration_complete': true,
        });
        final provider = AppProvider();
        while (provider.isLoading) {
          await Future<void>.delayed(Duration.zero);
        }
        for (final target in PronunciationTarget.values) {
          expect(provider.showRomanization(target), isFalse);
          expect(provider.showIpa(target), isFalse);
        }

        await provider.toggleRomanization(PronunciationTarget.vocabulary);
        await provider.toggleIpa(PronunciationTarget.sentence);

        // Targets are independent: the other two stay off.
        expect(provider.showIpa(PronunciationTarget.vocabulary), isFalse);
        expect(
          provider.showRomanization(PronunciationTarget.sentence),
          isFalse,
        );

        final reloaded = AppProvider();
        while (reloaded.isLoading) {
          await Future<void>.delayed(Duration.zero);
        }
        expect(
          reloaded.showRomanization(PronunciationTarget.vocabulary),
          isTrue,
        );
        expect(reloaded.showIpa(PronunciationTarget.sentence), isTrue);
        expect(reloaded.showIpa(PronunciationTarget.vocabulary), isFalse);
        expect(
          reloaded.showRomanization(PronunciationTarget.sentence),
          isFalse,
        );

        await reloaded.toggleRomanization(PronunciationTarget.vocabulary);
        expect(
          reloaded.showRomanization(PronunciationTarget.vocabulary),
          isFalse,
        );
      },
    );

    test('Persists full Markdown separately from lesson JSON', () async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_lessons': '[]',
        'lingua_srs_sentences': '[]',
      });
      final provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }

      final imported = await provider.importYaml('''
---
vocabulary:
  nouns:
    - ko: 배
      en: pear
---
# Lesson 1: Pears

The complete lesson body.
''');
      final storedJson =
          await savedLibrary(LibraryStore.lessonsKey) as List<dynamic>;
      expect(storedJson.single, isNot(contains('markdownContent')));

      final reloadedProvider = AppProvider();
      while (reloadedProvider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
      final reloadedLesson = reloadedProvider.lessons.single;
      expect(reloadedLesson.id, imported.id);
      expect(
        reloadedLesson.markdownContent,
        contains('The complete lesson body.'),
      );
      provider.dispose();
      reloadedProvider.dispose();
    });

    test('Edits and persists imported lesson Markdown', () async {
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
target: ko
vocabulary:
---
# Lesson 1
Original text.
''');
      await provider.updateLessonMarkdown(lesson.id, '# Lesson 1\nEdited.');

      expect(lesson.markdownContent, '# Lesson 1\nEdited.');
      final reloadedProvider = AppProvider();
      while (reloadedProvider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(
        reloadedProvider.lessons.single.markdownContent,
        '# Lesson 1\nEdited.',
      );
      provider.dispose();
      reloadedProvider.dispose();
    });

    test('Persists lesson hierarchy reorder ranks', () async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_lessons': '[]',
        'lingua_srs_sentences': '[]',
      });
      final provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }

      await provider.saveLessonHierarchyOrder([
        'folder:unit 2',
        'folder:unit 1',
        'lesson:second',
      ]);
      expect(provider.lessonHierarchyOrder['folder:unit 2'], 0);
      expect(provider.lessonHierarchyOrder['folder:unit 1'], 1);

      final reloadedProvider = AppProvider();
      while (reloadedProvider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(reloadedProvider.lessonHierarchyOrder['folder:unit 2'], 0);
      expect(reloadedProvider.lessonHierarchyOrder['folder:unit 1'], 1);
      provider.dispose();
      reloadedProvider.dispose();
    });

    test('Persists lesson folder expansion state', () async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_lessons': '[]',
        'lingua_srs_sentences': '[]',
      });
      final provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }

      await provider.setLessonFolderExpanded('folder:unit 2', false);
      await provider.setLessonFolderExpanded('folder:unit 1', true);
      expect(provider.lessonFolderExpansion['folder:unit 2'], isFalse);
      expect(provider.lessonFolderExpansion['folder:unit 1'], isTrue);

      final reloadedProvider = AppProvider();
      while (reloadedProvider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(reloadedProvider.lessonFolderExpansion['folder:unit 2'], isFalse);
      expect(reloadedProvider.lessonFolderExpansion['folder:unit 1'], isTrue);
      provider.dispose();
      reloadedProvider.dispose();
    });
  });
}

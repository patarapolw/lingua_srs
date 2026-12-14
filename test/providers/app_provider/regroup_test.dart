import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/shared_vocab.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/lesson/lesson_regroup.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/unit_test_storage.dart';

void main() {
  setUpUnitTestStorage();

  late AppProvider provider;
  const folder = ['Pleco', 'HSK', 'Level 7-9'];

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'lingua_srs_windows_legacy_migration_complete': true,
      'lingua_srs_lessons': '[]',
      'lingua_srs_sentences': '[]',
      'lingua_srs_max_new_cards_24h': -1,
    });
    provider = AppProvider();
    while (provider.isLoading) {
      await Future<void>.delayed(Duration.zero);
    }
  });

  tearDown(() => provider.dispose());

  /// A chunk of a Pleco category as import makes it, in the file folder
  /// `Pleco/HSK/Level 7-9`, holding [words] (`(id, word)`), the first with
  /// an example and notes.
  YamlParseResult chunk(
    String range,
    List<(String, String)> words,
  ) => YamlParserService.parseLessonYaml(
    '''
---
target: zh-CN
meaning: en
vocabulary:
  nouns:
${[for (final (index, (id, text)) in words.indexed) '    - id: $id\n      target: $text\n      en: meaning $id'
          '${index == 0 ? '\n      notes: from Pleco\n      examples:\n        - zh: 这是**$text**。\n          en: This is it.' : ''}'].join('\n')}
---

# Level 7-9 ($range)

Words from Pleco.
''',
    sourcePath: 'Pleco/HSK/Level 7-9/$range.md',
    defaultUnitTitle: joinHierarchyPath(folder),
  );

  /// Imports two chunks of 21 words: each has words of known characters
  /// (安心, known from a reviewed word in another lesson) and of new ones
  /// (猫狗), alphabetically mixed as Pleco's are.
  Future<(Lesson, Lesson)> importChunks() async {
    final [known] = await provider.importParsedLessons([
      YamlParserService.parseLessonYaml(
        '''
---
target: zh-CN
vocabulary:
  nouns:
    - id: pleco-PACE-0
      target: 安心
      en: at ease
---
# low HSK
''',
        sourcePath: 'Pleco/low HSK.md',
        defaultUnitTitle: 'Pleco',
      ),
    ]);
    known.vocabularies.single.cardTargetToNative
      ..status = SrsStatus.review
      ..interval = 20
      ..lastReviewed = DateTime.now()
      ..dueDate = DateTime.now().add(const Duration(days: 20));
    final [first, second] = await provider.importParsedLessons([
      chunk('01-21', [
        for (var i = 1; i <= 21; i++) ('pleco-PACE-$i', i.isOdd ? '心安' : '猫狗'),
      ]),
      chunk('22-42', [
        for (var i = 22; i <= 42; i++) ('pleco-PACE-$i', i.isOdd ? '心安' : '猫狗'),
      ]),
    ]);
    await provider.setActiveLanguage(first.languageKey);
    return (first, second);
  }

  List<String> folderLessons() => [
    for (final lesson in provider.lessons)
      if (isSameHierarchyPath(lesson.folderPath, folder)) lesson.displayTitle,
  ];

  test('the plan sorts the folder\'s words by what is known', () async {
    await importChunks();

    final plan = provider.regroupPlan(folder)!;

    expect(plan.map((lesson) => lesson.name), ['Ready', 'New characters']);
    expect(plan.map((lesson) => lesson.words.length), [21, 21]);
    expect(plan.first.words.map((word) => word.targetWord).toSet(), {'心安'});
    // Nothing changes yet.
    expect(folderLessons(), ['Level 7-9 (01-21)', 'Level 7-9 (22-42)']);
    expect(provider.lessonsWithTextIn(folder), hasLength(2));
  });

  test('regrouping makes those lessons, in the old ones\' place, keeping '
      'progress, sentences, the values the lessons gave and where new '
      'cards go on from', () async {
    final (first, second) = await importChunks();
    await provider.saveLessonHierarchyOrder([
      'lesson:${first.id}',
      'lesson:${second.id}',
    ]);
    // A new card of the second chunk started from it.
    final studied = second.vocabularies.firstWhere(
      (word) => word.targetWord == '心安',
    );
    await provider.recordCardReview(
      studied.cardTargetToNative,
      SrsRating.good,
      language: second.languageKey,
      fromLessonId: second.id,
    );
    final withExample = first.vocabularies.first;
    final sentenceId = withExample.sentenceIds.single;

    final created = await provider.regroupFolder(folder);

    // The studied word is reviewed now: too few for a lesson, it goes into
    // the next tier. (A word of 猫狗 would have made those characters known,
    // and every word Ready.)
    expect(created.map((lesson) => lesson.displayTitle), [
      'Ready',
      'New characters',
    ]);
    expect(folderLessons(), ['Ready', 'New characters']);
    expect(created.first.vocabularies.first, same(studied));
    expect(created.first.vocabularies, hasLength(21));
    expect(created.last.vocabularies, hasLength(21));
    expect(studied.cardTargetToNative.isNewCard, isFalse);
    for (final lesson in created) {
      expect(lesson.folderPath, folder);
      expect(lesson.fileFolder, 'Pleco/HSK/Level 7-9');
      expect(lesson.markdownContent, isEmpty);
    }
    expect(created.map((lesson) => lesson.regroup), [
      RegroupTier.ready.key,
      RegroupTier.newPieces.key,
    ]);
    final holder = created.firstWhere(
      (lesson) => lesson.vocabularies.contains(withExample),
    );
    expect(
      provider.sentences.firstWhere((s) => s.id == sentenceId).lessonId,
      holder.id,
    );
    expect(
      withExample.shared.meta[SharedVocab.notesField]?.lessonId,
      holder.id,
    );
    expect(provider.lessonHierarchyOrder['lesson:${created.first.id}'], 0);
    expect(provider.lessonHierarchyOrder['lesson:${created.last.id}'], 1);
    expect(
      provider.lessonHierarchyOrder.containsKey('lesson:${first.id}'),
      isFalse,
    );
    // New cards go on from the first new lesson with new cards.
    final newCards = [
      for (final item in provider.getStudyQueue())
        if (item.card.isNewCard) item.lesson.displayTitle,
    ];
    expect(newCards.first, 'Ready');

    final saved = await StorageService.loadLessons();
    expect(
      [
        for (final lesson in saved)
          if (isSameHierarchyPath(lesson.folderPath, folder))
            (lesson.displayTitle, lesson.regroup),
      ],
      [('Ready', 'ready'), ('New characters', 'new-pieces')],
    );
  });

  test('regrouping again sorts by what is known now', () async {
    await importChunks();
    var created = await provider.regroupFolder(folder);
    // Learn every new-character word.
    for (final word in created.last.vocabularies) {
      word.cardTargetToNative
        ..status = SrsStatus.review
        ..dueDate = DateTime.now().add(const Duration(days: 3));
    }

    created = await provider.regroupFolder(folder);

    expect(created.map((lesson) => lesson.displayTitle), ['Reviewed', 'Ready']);
  });

  test('a folder of a language without pieces has no plan', () async {
    final [korean] = await provider.importParsedLessons([
      YamlParserService.parseLessonYaml('''
---
target: ko
vocabulary:
  nouns:
    - ko: 학생
      en: student
---
# One
''', defaultUnitTitle: 'Korean'),
    ]);
    await provider.setActiveLanguage(korean.languageKey);

    expect(provider.regroupPlan(['Korean']), isNull);
    expect(await provider.regroupFolder(['Korean']), isEmpty);
    expect(provider.lessons.single, same(korean));
  });

  group('importing into a regrouped folder', () {
    test('updates each word where it is, puts new words in Added, and '
        'leaves no lesson of the file', () async {
      await importChunks();
      final created = await provider.regroupFolder(folder);
      final ready = created.first;
      final word = ready.vocabularies.firstWhere(
        (word) => word.id == 'pleco-PACE-3',
      );
      word.cardTargetToNative
        ..status = SrsStatus.review
        ..interval = 9;
      // A later export: the boundaries moved, a meaning changed, and a
      // card was added.
      final later = chunk('01-22', [
        ('pleco-PACE-3', '心安'),
        ('pleco-PACE-new', '新词'),
        for (var i = 4; i <= 23; i++) ('pleco-PACE-$i', i.isOdd ? '心安' : '猫狗'),
      ]);
      later.lesson.vocabularies.first.translation = 'peace of mind';

      expect(provider.hasLessonForFile(later.lesson), isTrue);
      // As the import screen asks about a file that hasn't changed: read
      // for its title and path only, with no language.
      final info = YamlParserService.lessonFileInfo(
        '---\ntarget: zh-CN\nvocabulary:\n  nouns:\n'
        '    - target: 心安\n      en: peace\n---\n\n# Level 7-9 (01-21)\n',
        sourcePath: 'Pleco/HSK/Level 7-9/01-21.md',
        defaultUnitTitle: joinHierarchyPath(folder),
      )!;
      expect(info.targetLanguage, YamlParserService.unknownLanguage);
      expect(provider.hasLessonForFile(info), isTrue);
      final [imported] = await provider.importParsedLessons([later]);

      expect(folderLessons(), ['Ready', 'New characters', 'Added']);
      expect(imported.displayTitle, 'Added');
      expect(imported.regroup, RegroupTier.imported.key);
      expect(imported.fileFolder, 'Pleco/HSK/Level 7-9');
      expect(imported.vocabularies.map((word) => word.id), ['pleco-PACE-new']);
      // Updated where it is, with its progress.
      expect(ready.vocabularies, contains(word));
      expect(word.translation, 'peace of mind');
      expect(word.cardTargetToNative.interval, 9);
      // Each word once in the folder.
      final ids = [
        for (final lesson in provider.lessons)
          if (isSameHierarchyPath(lesson.folderPath, folder))
            for (final word in lesson.vocabularies) word.id,
      ];
      expect(ids.toSet(), hasLength(ids.length));
      expect(ids, hasLength(43));

      // Another file with a new card adds it to the same Added lesson.
      final [again] = await provider.importParsedLessons([
        chunk('43-43', [('pleco-PACE-43', '新闻')]),
      ]);
      expect(again, same(imported));
      expect(imported.vocabularies.map((word) => word.id), [
        'pleco-PACE-new',
        'pleco-PACE-43',
      ]);
    });

    test('finds the folder by its files after it is moved', () async {
      await importChunks();
      final created = await provider.regroupFolder(folder);
      for (final lesson in created) {
        await provider.moveLessonToFolder(lesson.id, ['Moved']);
      }

      await provider.importParsedLessons([
        chunk('43-43', [('pleco-PACE-43', '新闻')]),
      ]);

      expect(folderLessons(), isEmpty);
      expect(
        [
          for (final lesson in provider.lessons)
            if (isSameHierarchyPath(lesson.folderPath, ['Moved']))
              lesson.displayTitle,
        ],
        ['Ready', 'New characters', 'Added'],
      );
    });

    test('a folder that was not regrouped imports as before', () async {
      await importChunks();

      await provider.importParsedLessons([
        chunk('43-43', [('pleco-PACE-43', '新闻')]),
      ]);

      expect(folderLessons(), [
        'Level 7-9 (01-21)',
        'Level 7-9 (22-42)',
        'Level 7-9 (43-43)',
      ]);
    });

    test('a folder moved before the regroup, as a library keeps its Pleco '
        'categories at the top, is found by its files', () async {
      final (first, second) = await importChunks();
      for (final lesson in [first, second]) {
        await provider.moveLessonToFolder(lesson.id, ['Level 7-9']);
      }
      await provider.regroupFolder(['Level 7-9']);

      final [imported] = await provider.importParsedLessons([
        chunk('43-43', [('pleco-PACE-43', '新闻')]),
      ]);

      expect(imported.folderPath, ['Level 7-9']);
      expect(folderLessons(), isEmpty);
      expect(
        [
          for (final lesson in provider.lessons)
            if (isSameHierarchyPath(lesson.folderPath, ['Level 7-9']))
              lesson.displayTitle,
        ],
        ['Ready', 'New characters', 'Added'],
      );
    });
  });

  group('undoing a regroup', () {
    test('puts back the old lessons, with progress made since, their text, '
        'sentences, detail owners, places and where new cards went on '
        'from', () async {
      final (first, second) = await importChunks();
      await provider.saveLessonHierarchyOrder([
        'lesson:${first.id}',
        'lesson:${second.id}',
      ]);
      final studied = second.vocabularies.firstWhere(
        (word) => word.targetWord == '心安',
      );
      await provider.recordCardReview(
        studied.cardTargetToNative,
        SrsRating.good,
        language: second.languageKey,
        fromLessonId: second.id,
      );
      List<Object?> shape(Lesson lesson) => [
        lesson.id,
        lesson.title,
        lesson.fileName,
        lesson.markdownContent,
        ...[for (final word in lesson.vocabularies) word.id],
      ];
      final before = [shape(first), shape(second)];
      final withExample = first.vocabularies.first;
      final sentenceId = withExample.sentenceIds.single;
      final created = await provider.regroupFolder(folder);
      expect(provider.lastRegroup?.folder, 'Level 7-9');
      // Studied after the regroup.
      final later = created.last.vocabularies.first;
      await provider.recordCardReview(
        later.cardTargetToNative,
        SrsRating.good,
        language: created.last.languageKey,
        fromLessonId: created.last.id,
      );

      expect(await provider.undoRegroup(), isTrue);

      final restored = [
        for (final lesson in provider.lessons)
          if (isSameHierarchyPath(lesson.folderPath, folder)) lesson,
      ];
      expect([for (final lesson in restored) shape(lesson)], before);
      expect(restored.every((lesson) => lesson.regroup == null), isTrue);
      final word = restored
          .expand((lesson) => lesson.vocabularies)
          .firstWhere((word) => word.id == later.id);
      expect(word.cardTargetToNative.isNewCard, isFalse);
      expect(
        provider.sentences.firstWhere((s) => s.id == sentenceId).lessonId,
        first.id,
      );
      expect(
        withExample.shared.meta[SharedVocab.notesField]?.lessonId,
        first.id,
      );
      expect(provider.lessonHierarchyOrder['lesson:${first.id}'], 0);
      expect(provider.lessonHierarchyOrder['lesson:${second.id}'], 1);
      expect(
        provider.lessonHierarchyOrder.containsKey('lesson:${created.first.id}'),
        isFalse,
      );
      final newCards = [
        for (final item in provider.getStudyQueue())
          if (item.card.isNewCard) item.lesson.id,
      ];
      expect(newCards.first, second.id);
      // Once.
      expect(provider.lastRegroup, isNull);
      expect(await provider.undoRegroup(), isFalse);
      final saved = await StorageService.loadLessons();
      expect(
        [
          for (final lesson in saved)
            if (isSameHierarchyPath(lesson.folderPath, folder))
              lesson.displayTitle,
        ],
        ['Level 7-9 (01-21)', 'Level 7-9 (22-42)'],
      );
    });

    test('only the newest regroup', () async {
      await importChunks();
      final firstRegroup = await provider.regroupFolder(folder);
      await provider.regroupFolder(folder);

      expect(await provider.undoRegroup(), isTrue);

      expect(
        [
          for (final lesson in provider.lessons)
            if (isSameHierarchyPath(lesson.folderPath, folder)) lesson.id,
        ],
        [for (final lesson in firstRegroup) lesson.id],
      );
      expect(provider.lastRegroup, isNull);
    });

    test(
      'is not offered once an import has added words to the folder',
      () async {
        await importChunks();
        await provider.regroupFolder(folder);
        await provider.importParsedLessons([
          chunk('43-43', [('pleco-PACE-43', '新闻')]),
        ]);

        expect(provider.lastRegroup, isNull);
        expect(await provider.undoRegroup(), isFalse);
      },
    );

    test('is not offered while another language is shown', () async {
      final (first, _) = await importChunks();
      await provider.regroupFolder(folder);
      await provider.importParsedLessons([
        YamlParserService.parseLessonYaml('''
---
target: ko
vocabulary:
  nouns:
    - ko: 학생
      en: student
---
# One
'''),
      ]);
      await provider.setActiveLanguage('ko');

      expect(provider.lastRegroup, isNull);
      await provider.setActiveLanguage(first.languageKey);
      expect(provider.lastRegroup, isNotNull);
    });
  });
}

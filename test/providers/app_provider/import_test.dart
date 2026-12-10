import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/review_log_entry.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:lingua_srs/services/study/imported_review.dart';
import 'package:lingua_srs/services/study/review_log.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/unit_test_storage.dart';

void main() {
  setUpUnitTestStorage();

  group('applyImportedReviews', () {
    Future<AppProvider> loaded() async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_lessons': '[]',
        'lingua_srs_sentences': '[]',
      });
      final provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
      return provider;
    }

    final last = DateTime(2026, 11, 1, 9);
    ImportedReview review(String id) => ImportedReview(
      vocabId: id,
      firstReviewed: DateTime(2026, 10, 1),
      lastReviewed: last,
      dueDate: last.add(const Duration(days: 9)),
      interval: 9,
      easeFactor: 2.5,
      repetitions: 3,
      lapses: 0,
      lastRating: SrsRating.good,
      source: 'pleco',
      grades: const [5, 3, 5, 5],
    );

    test(
      'puts Pleco progress on the target-to-native card, and saves',
      () async {
        final provider = await loaded();
        final lesson = await provider.importYaml('''
---
target: zh-CN
vocabulary:
  nouns:
    - id: pleco-PACE-1
      zh: 学生
      en: student
    - id: pleco-PACE-2
      zh: 老师
      en: teacher
---
# Level 1
''');

        final changed = await provider.applyImportedReviews([
          review('pleco-PACE-1'),
          review('pleco-PACE-9'),
        ]);

        expect(changed, 1);
        final student = lesson.vocabularies.first;
        expect(student.cardTargetToNative.status, SrsStatus.review);
        expect(student.cardTargetToNative.lastReviewed, last);
        expect(student.cardTargetToNative.interval, 9);
        expect(student.cardNativeToTarget.status, SrsStatus.isNew);
        expect(
          lesson.vocabularies.last.cardTargetToNative.status,
          SrsStatus.isNew,
        );

        final saved = await StorageService.loadLessons();
        final card = saved.single.vocabularies.first.cardTargetToNative;
        expect(card.lastReviewed, last);

        // The same export again changes nothing.
        expect(
          await provider.applyImportedReviews([review('pleco-PACE-1')]),
          0,
        );
      },
    );

    test('turns on the target-to-native card of a word the export '
        'reviewed, whatever its part of speech (#412)', () async {
      final provider = await loaded();
      final lesson = await provider.importYaml('''
---
target: zh-CN
vocabulary:
  adjectives:
    - id: pleco-PACE-1
      zh: 冷静
      en: calm
    - id: pleco-PACE-2
      zh: 认真
      en: conscientious
---
# Level 1
''');
      final calm = lesson.vocabularies.first;
      expect(calm.cardTargetToNative.isEnabled, isFalse);

      expect(await provider.applyImportedReviews([review('pleco-PACE-1')]), 1);

      expect(calm.cardTargetToNative.isEnabled, isTrue);
      expect(calm.cardTargetToNative.lastReviewed, last);
      // One direction: the cloze card its part of speech gave it goes off.
      // An unreviewed word keeps what its part of speech gives it.
      expect(calm.cardNativeToTarget.isEnabled, isFalse);
      final conscientious = lesson.vocabularies.last;
      expect(conscientious.cardTargetToNative.isEnabled, isFalse);
      expect(conscientious.cardNativeToTarget.isEnabled, isTrue);
      final saved = await StorageService.loadLessons();
      final savedCalm = saved.single.vocabularies.first;
      expect(savedCalm.cardTargetToNative.isEnabled, isTrue);
      expect(savedCalm.cardNativeToTarget.isEnabled, isFalse);

      // Hidden by the person: importing the export again leaves it hidden.
      calm.cardTargetToNative.isEnabled = false;
      expect(
        await provider.applyImportedReviews(
          [review('pleco-PACE-1')],
          known: {calm.id},
        ),
        0,
      );
      expect(calm.cardTargetToNative.isEnabled, isFalse);
    });

    test('importing again hides a reviewed word\'s cloze card only while it '
        'is new and not the word\'s last card', () async {
      final provider = await loaded();
      final lesson = await provider.importYaml('''
---
target: zh-CN
vocabulary:
  verbs:
    - id: pleco-PACE-1
      zh: 采取
      en: to adopt
    - id: pleco-PACE-2
      zh: 忽视
      en: to ignore
    - id: pleco-PACE-3
      zh: 设想
      en: to imagine
---
# Level 1
''');
      final [adopt, ignore, imagine] = lesson.vocabularies;
      // Imported by a version that left both directions on.
      for (final word in [adopt, ignore, imagine]) {
        word.cardTargetToNative.isEnabled = true;
        review(word.id).applyTo(word.cardTargetToNative);
      }
      // Studied in the app since: the person's.
      ignore.cardNativeToTarget
        ..status = SrsStatus.review
        ..lastReviewed = last;
      // Studied English → Chinese alone, by the person's choice.
      imagine.cardTargetToNative.isEnabled = false;
      final reviews = [for (final word in lesson.vocabularies) review(word.id)];
      final known = {for (final word in lesson.vocabularies) word.id};

      expect(await provider.applyImportedReviews(reviews, known: known), 1);

      expect(adopt.cardTargetToNative.isEnabled, isTrue);
      expect(adopt.cardNativeToTarget.isEnabled, isFalse);
      expect(ignore.cardTargetToNative.isEnabled, isTrue);
      expect(ignore.cardNativeToTarget.isEnabled, isTrue);
      expect(imagine.cardTargetToNative.isEnabled, isFalse);
      expect(imagine.cardNativeToTarget.isEnabled, isTrue);
      final saved = await StorageService.loadLessons();
      expect(
        saved.single.vocabularies.first.cardNativeToTarget.isEnabled,
        isFalse,
      );
      // Nothing more to change.
      expect(await provider.applyImportedReviews(reviews, known: known), 0);
    });

    test('turns off the new cloze card of an exported word without a '
        'meaning or a sentence to show (#412)', () async {
      final provider = await loaded();
      final pleco = await provider.importYaml('''
---
target: zh-CN
vocabulary:
  adjectives:
    - id: pleco-PACE-1
      zh: 冷静
      en: calm
      examples:
        - zh: 你要**冷静**。
          en: You must stay calm.
    - id: pleco-PACE-2
      zh: 认真
      en: conscientious
    - id: pleco-PACE-3
      zh: 畅快
      en: carefree
    - id: pleco-PACE-4
      zh: 孕育
      en: ""
      examples:
        - zh: 春天**孕育**着希望。
          en: Spring holds hope.
    - id: pleco-PACE-5
      zh: 灵活
      en: flexible
---
# Level 1
''');
      final own = await provider.importYaml('''
---
target: zh-CN
vocabulary:
  nouns:
    - id: own-1
      zh: 态度
      en: attitude
      examples:
        - zh: 他的**态度**很认真。
          en: He is serious about it.
  adjectives:
    - id: own-2
      zh: 安静
      en: quiet
---
# Mine
''');
      Map<String, bool> clozeOn() => {
        for (final word in [...pleco.vocabularies, ...own.vocabularies])
          word.targetWord: word.cardNativeToTarget.isEnabled,
      };
      expect(
        pleco.vocabularies.map((word) => word.cardNativeToTarget.isEnabled),
        everyElement(isTrue),
      );
      // Reviewed in the app: its cloze card is the person's.
      pleco.vocabularies.last.cardNativeToTarget
        ..status = SrsStatus.review
        ..lastReviewed = last;

      final changed = await provider.applyImportedReviews(
        const [],
        exported: [for (final word in pleco.vocabularies) word.id],
      );

      // Two cloze cards off, and each of those words' other card on.
      expect(changed, 4);
      expect(clozeOn(), {
        '冷静': true, // its own example
        '认真': true, // a pool sentence has it, which a review shows
        '畅快': false,
        '孕育': false, // no meaning: the card's front would be blank
        '灵活': true,
        '态度': false, // a noun's is off
        '安静': true, // not from the export
      });
      // A word is never left with no direction: one whose cloze card went
      // off is studied Chinese → English.
      expect(
        {
          for (final word in [...pleco.vocabularies, ...own.vocabularies])
            word.targetWord: word.cardTargetToNative.isEnabled,
        },
        {
          '冷静': false,
          '认真': false,
          '畅快': true,
          '孕育': true,
          '灵活': false,
          '态度': true,
          '安静': false,
        },
      );
      final saved = await StorageService.loadLessons();
      final savedWord = saved
          .firstWhere((lesson) => lesson.id == pleco.id)
          .vocabularies[2];
      expect(savedWord.cardNativeToTarget.isEnabled, isFalse);
      expect(savedWord.cardTargetToNative.isEnabled, isTrue);
    });

    test(
      'importing again turns no card on, and keeps a word\'s last card',
      () async {
        final provider = await loaded();
        final pleco = await provider.importYaml('''
---
target: zh-CN
vocabulary:
  verbs:
    - id: pleco-PACE-1
      zh: 孕育
      en: ""
    - id: pleco-PACE-2
      zh: 畅谈
      en: ""
---
# Level 1
''');
        final [conceive, talk] = pleco.vocabularies;
        // Left with no direction by a version that turned the cloze card off
        // alone, or by the person.
        conceive.cardTargetToNative.isEnabled = false;
        conceive.cardNativeToTarget.isEnabled = false;
        // Its cloze card alone, though it has no meaning: the person's choice.
        talk.cardTargetToNative.isEnabled = false;
        talk.cardNativeToTarget.isEnabled = true;

        expect(
          await provider.applyImportedReviews(
            const [],
            exported: [conceive.id, talk.id],
            known: {conceive.id, talk.id},
          ),
          0,
        );

        expect(conceive.cardTargetToNative.isEnabled, isFalse);
        expect(conceive.cardNativeToTarget.isEnabled, isFalse);
        expect(talk.cardTargetToNative.isEnabled, isFalse);
        expect(talk.cardNativeToTarget.isEnabled, isTrue);
      },
    );
    group('review log (#426)', () {
      tearDown(() => ReviewLog.enabled = true);

      const yaml = '''
---
target: zh-CN
vocabulary:
  nouns:
    - id: pleco-PACE-1
      zh: 学生
      en: student
    - id: pleco-PACE-2
      zh: 老师
      en: teacher
---
# Level 1
''';

      test('adds one marked entry for a card reviewed in Pleco, with its '
          'grades and times, and none for a card never reviewed', () async {
        final provider = await loaded();
        final lesson = await provider.importYaml(yaml);

        await provider.applyImportedReviews(
          [review('pleco-PACE-1')],
          exported: ['pleco-PACE-1', 'pleco-PACE-2'],
        );

        final card = lesson.vocabularies.first.cardTargetToNative;
        final entry = provider.reviewLog.single;
        expect(entry.session, ReviewSessionKind.imported);
        expect(entry.cardId, card.id);
        expect(entry.wordId, 'pleco-PACE-1');
        expect(entry.language, 'zh-cn');
        expect(entry.at, last);
        expect(entry.rating, SrsRating.good);
        expect(entry.lastReviewed, isNull);
        expect(entry.before, isNull);
        expect(entry.after.interval, 9);
        expect(entry.after.repetitions, 3);
        expect(entry.after.due, last.add(const Duration(days: 9)));
        final history = entry.imported!;
        expect(history.source, 'pleco');
        expect(history.grades, [5, 3, 5, 5]);
        expect(history.firstReviewed, DateTime(2026, 10, 1));
        expect(history.interval, 9);
        expect(history.ease, 2.5);

        final saved = await StorageService.loadReviewLog();
        expect(saved.single.toJson(), entry.toJson());
      });

      test('importing again adds no second entry, and fills in a card '
          'imported before the log with the state Pleco gave it', () async {
        final provider = await loaded();
        final lesson = await provider.importYaml(yaml);
        final card = lesson.vocabularies.first.cardTargetToNative;
        // Imported before the log, and studied in the app since.
        ReviewLog.enabled = false;
        await provider.applyImportedReviews([review('pleco-PACE-1')]);
        ReviewLog.enabled = true;
        await provider.recordCardReview(card, SrsRating.good);
        expect(provider.reviewLog, isEmpty);

        expect(
          await provider.applyImportedReviews([review('pleco-PACE-1')]),
          0,
        );
        expect(
          await provider.applyImportedReviews([review('pleco-PACE-1')]),
          0,
        );

        final entry = provider.reviewLog.single;
        expect(entry.isImported, isTrue);
        expect(card.interval, isNot(9));
        expect(entry.after.interval, 9);
        expect(entry.after.due, last.add(const Duration(days: 9)));
        expect(await StorageService.loadReviewLog(), hasLength(1));
      });

      test('an import that read the grades the wrong way round is '
          'corrected, card and entry, and a card studied since keeps its '
          'progress', () async {
        final provider = await loaded();
        final lesson = await provider.importYaml(yaml);
        ImportedReview misread(String id) => ImportedReview(
          vocabId: id,
          firstReviewed: DateTime(2026, 10, 1),
          lastReviewed: last,
          dueDate: last.add(const Duration(days: 9)),
          interval: 9,
          easeFactor: 2.5,
          repetitions: 0,
          lapses: 1,
          lastRating: SrsRating.again,
          lastMistake: last,
          source: 'pleco',
          grades: const [5, 5, 5, 3],
        );
        await provider.applyImportedReviews([
          misread('pleco-PACE-1'),
          misread('pleco-PACE-2'),
        ]);
        final student = lesson.vocabularies.first.cardTargetToNative;
        final teacher = lesson.vocabularies.last.cardTargetToNative;
        expect(student.status, SrsStatus.learning);
        // Studied in the app since.
        await provider.recordCardReview(teacher, SrsRating.good);
        final teacherInterval = teacher.interval;

        expect(
          await provider.applyImportedReviews([
            review('pleco-PACE-1'),
            review('pleco-PACE-2'),
          ]),
          1,
        );

        expect(student.status, SrsStatus.review);
        expect(student.interval, 9);
        expect(student.lastMistakeDate, isNull);
        expect(teacher.interval, teacherInterval);
        final entries = provider.reviewLog.where((e) => e.isImported);
        expect(entries, hasLength(2));
        for (final entry in entries) {
          expect(entry.rating, SrsRating.good);
          expect(entry.imported!.grades, [5, 3, 5, 5]);
        }
        final saved = await StorageService.loadReviewLog();
        expect(saved.where((e) => e.isImported), hasLength(2));
        expect(saved.first.imported!.grades, [5, 3, 5, 5]);
      });

      test('undoing a review made at the same time leaves it', () async {
        final provider = await loaded();
        await provider.importYaml(yaml);
        await provider.applyImportedReviews([review('pleco-PACE-1')]);

        await provider.undoCardReview(last, SrsRating.good);

        expect(provider.reviewLog, hasLength(1));
      });

      test('adds nothing when the log is off, as in release builds', () async {
        ReviewLog.enabled = false;
        final provider = await loaded();
        await provider.importYaml(yaml);

        await provider.applyImportedReviews([review('pleco-PACE-1')]);

        expect(provider.reviewLog, isEmpty);
        expect(await StorageService.loadReviewLog(), isEmpty);
      });
    });
  });

  group('importParsedLessons', () {
    Future<AppProvider> loaded() async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_lessons': '[]',
        'lingua_srs_sentences': '[]',
      });
      final provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
      return provider;
    }

    YamlParseResult lesson(String title, String translation) =>
        YamlParserService.parseLessonYaml('''
---
target: ko
vocabulary:
  adjectives:
    - ko: 크다
      en: $translation
---
# $title
''');

    test('a word edited in the app is found by its new meaning', () async {
      // An import finds a saved word by its word and translation, which it
      // works out once per word and keeps until either changes (#345).
      final provider = await loaded();
      final big = (await provider.importParsedLessons([lesson('Sizes', 'big')]))
          .single
          .vocabularies
          .single;
      big.translation = 'large';

      final newMeaning = (await provider.importParsedLessons([
        lesson('New meaning', 'large'),
      ])).single;

      expect(newMeaning.vocabularies.single.shared, same(big.shared));
      provider.dispose();
    });
  });

  group('meaning language (#352)', () {
    Future<AppProvider> loaded() async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_lessons': '[]',
        'lingua_srs_sentences': '[]',
      });
      final provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
      return provider;
    }

    test('words added without meaning: keep the lesson\'s', () async {
      final provider = await loaded();
      await provider.importYaml('''
---
target: nl
meaning: fr
vocabulary:
  nouns:
    - target: brood
      meaning: pain
---
# Woorden
''');

      final lesson = await provider.importYaml('''
target: nl
vocabulary:
  nouns:
    - target: kaas
      meaning: fromage
''', defaultTitle: 'Woorden');

      expect(provider.lessons, hasLength(1));
      expect(lesson.vocabularies, hasLength(2));
      expect(lesson.meaningLanguage, 'fr');
    });
  });
}

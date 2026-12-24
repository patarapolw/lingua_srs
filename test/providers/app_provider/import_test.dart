import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/review_log_entry.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/lesson/import_duplicates.dart';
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

    group('the cloze card of a new word', () {
      late AppProvider provider;
      setUp(() async => provider = await loaded());
      tearDown(() => provider.dispose());

      YamlParseResult verbs(String title, String entries, {String? path}) =>
          YamlParserService.parseLessonYaml(
            '---\ntarget: ja\nmeaning: en\nvocabulary:\n  verbs:\n$entries'
            '---\n# $title\n',
            sourcePath: path,
          );
      const swim =
          '    - target: 泳ぐ\n      reading: およぐ\n      meaning: to swim\n';
      const swam =
          '$swim'
          '      examples:\n'
          '        - target: "海で**泳いだ**。"\n'
          '          meaning: "I **swam** in the sea."\n';

      (bool, bool) cardsOf(VocabItem word) => (
        word.cardTargetToNative.isEnabled,
        word.cardNativeToTarget.isEnabled,
      );

      test('goes off without a sentence, and is saved so', () async {
        await provider.importParsedLessons([verbs('Sea', swim)]);
        final saved = await StorageService.loadLessons();
        expect(cardsOf(saved.single.vocabularies.single), (true, false));
      });

      test('stays when the pool has a sentence with the word', () async {
        await provider.importParsedLessons([
          verbs(
            'Pool',
            '    - target: 行く\n      meaning: to go\n      examples:\n'
                '        - target: "泳ぐために海へ**行く**。"\n'
                '          meaning: "I **go** to the sea to swim."\n',
          ),
        ]);
        final sea = await provider.importParsedLessons([verbs('Sea', swim)]);
        expect(cardsOf(sea.single.vocabularies.single), (false, true));
      });

      test('stays when only a later lesson of the import has its '
          'sentence', () async {
        final [first, second] = await provider.importParsedLessons([
          verbs('Sea', swim),
          verbs('Beach', swam),
        ]);
        expect(
          first.vocabularies.single.shared,
          same(second.vocabularies.single.shared),
        );
        expect(cardsOf(first.vocabularies.single), (false, true));
      });

      test('is left alone in a word the app had, in another lesson too, '
          'while new words beside it are set up', () async {
        final sea = await provider.importParsedLessons([verbs('Sea', swim)]);
        final word = sea.single.vocabularies.single;
        // The person's choice.
        word.cardTargetToNative.isEnabled = false;
        word.cardNativeToTarget.isEnabled = true;

        final [again] = await provider.importParsedLessons([
          verbs(
            'Sports',
            '$swim    - target: 走る\n      reading: はしる\n'
                '      meaning: to run\n',
          ),
        ]);

        expect(again.vocabularies.first.shared, same(word.shared));
        expect(cardsOf(again.vocabularies.first), (false, true));
        expect(cardsOf(again.vocabularies.last), (true, false));
      });

      test('is left alone in a word whose file changed its meaning, and so '
          'its id', () async {
        final [sea] = await provider.importParsedLessons([
          verbs('Sea', swim, path: 'sea.md'),
        ]);
        final word = sea.vocabularies.single;
        final id = word.id;
        word.cardTargetToNative.isEnabled = false;
        word.cardNativeToTarget.isEnabled = true;

        final [edited] = await provider.importParsedLessons([
          verbs(
            'Sea',
            swim.replaceFirst('to swim', 'to swim; to float'),
            path: 'sea.md',
          ),
        ]);

        final after = edited.vocabularies.single;
        expect(after.translation, 'to swim; to float');
        expect(after.id, isNot(id));
        expect(cardsOf(after), (false, true));
      });

      test('is previewed as the import leaves it', () async {
        await provider.importParsedLessons([
          verbs('Saved', '    - target: 食べる\n      meaning: to eat\n'),
        ]);
        final parsed = verbs(
          'Sea',
          '$swam    - target: 食べる\n      meaning: to eat\n'
              '    - target: 走る\n      meaning: to run\n'
              '    - target: 浮く\n      meaning: ""\n',
        );
        final saved = {
          ...provider.savedWordsAmong(parsed.lesson.vocabularies).keys,
        };

        final without = provider.newWordsWithoutCloze(parsed, saved: saved);

        expect(
          [
            for (final word in parsed.lesson.vocabularies)
              if (without.contains(word.id)) word.targetWord,
          ],
          ['走る', '浮く'],
        );
        final [sea] = await provider.importParsedLessons([parsed]);
        expect(
          {
            for (final word in sea.vocabularies)
              word.targetWord: word.cardNativeToTarget.isEnabled,
          },
          {'泳ぐ': true, '食べる': false, '走る': false, '浮く': false},
        );
      });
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

  group('Duplicate words, before an import (#501)', () {
    late AppProvider provider;
    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_lessons': '[]',
        'lingua_srs_sentences': '[]',
      });
      provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
    });
    tearDown(() => provider.dispose());

    // A lesson of [language] whose verbs are [words]: word, reading and
    // meaning.
    String lesson(
      String title,
      String language,
      List<(String, String, String)> words,
    ) =>
        '---\ntarget: $language\nmeaning: en\nvocabulary:\n  verbs:\n'
        '${[for (final (word, reading, meaning) in words) '    - target: $word\n${reading.isEmpty ? '' : '      reading: $reading\n'}      meaning: $meaning\n'].join()}'
        '---\n# $title\n';

    YamlParseResult parse(String text, {String? sourcePath}) =>
        YamlParserService.parseLessonYaml(text, sourcePath: sourcePath);

    // Each pair as `word to import | the word it is`.
    List<String> labels(List<ImportDuplicate> pairs) => [
      for (final pair in pairs) '${pair.incoming.label} | ${pair.other.label}',
    ];

    const eat = ('食べる', 'たべる', 'to eat');

    test('a word to import that is a saved word, nothing saved yet', () async {
      await provider.importYaml(
        lesson('Food', 'ja', [eat, ('飲む', 'のむ', 'to drink')]),
      );
      final pairs = await provider.duplicatesBeforeImport([
        parse(
          lesson('More food', 'ja', [
            ('食べる', 'たべる', 'eat; consume'),
            // Same meaning, another word.
            ('食う', 'くう', 'to eat'),
            // Same word, another meaning.
            ('飲む', 'のむ', 'to swallow'),
          ]),
        ),
      ]);
      expect(labels(pairs), ['食べる — eat; consume | 食べる — to eat']);
      expect(pairs.single.other.lessonTitles, ['Food']);
      expect(provider.lessons, hasLength(1));
    });

    test('none for words the import links to saved ones', () async {
      await provider.importYaml(lesson('Food', 'ja', [eat]));
      final pairs = await provider.duplicatesBeforeImport([
        parse(lesson('Food again', 'ja', [eat])),
      ]);
      expect(pairs, isEmpty);
    });

    test('words to import that are each other are paired too', () async {
      final pairs = await provider.duplicatesBeforeImport([
        parse(lesson('Seeing', 'ja', [('見る', 'みる', 'to see')])),
        parse(lesson('Watching', 'ja', [('見る', 'みる', 'to see; to watch')])),
      ]);
      expect(labels(pairs), ['見る — to see; to watch | 見る — to see']);
    });

    test('words are compared only within their language', () async {
      await provider.importYaml(
        lesson('Mandarin', 'zh-CN', [('学生', '', 'student')]),
      );
      await provider.importYaml(
        lesson('School', 'ja', [('学生', '', 'student')]),
      );
      final pairs = await provider.duplicatesBeforeImport([
        parse(lesson('People', 'ja', [('学生', 'がくせい', 'student; pupil')])),
      ]);
      expect(pairs, hasLength(1));
      expect(pairs.single.other.lessonTitles, ['School']);
    });

    test('words split apart are left out', () async {
      final food = await provider.importYaml(lesson('Food', 'ja', [eat]));
      final parsed = parse(
        lesson('More', 'ja', [('食べる', 'たべる', 'eat; consume')]),
      );
      expect(await provider.duplicatesBeforeImport([parsed]), hasLength(1));
      await provider.recordSplit(
        original: food.vocabularies.single,
        word: parsed.lesson.vocabularies.single,
        lessonId: food.id,
      );
      expect(await provider.duplicatesBeforeImport([parsed]), isEmpty);
    });

    test(
      'a file imported again edits its own words, not duplicates them',
      () async {
        await provider.importParsedLessons([
          parse(
            lesson('Lesson 1', 'ja', [eat]),
            sourcePath: 'unit-1/lesson-1.md',
          ),
        ]);
        final edited = lesson('Lesson 1', 'ja', [
          ('食べる', 'たべる', 'to eat; to consume'),
        ]);
        expect(
          await provider.duplicatesBeforeImport([
            parse(edited, sourcePath: 'unit-1/lesson-1.md'),
          ]),
          isEmpty,
        );
        expect(
          await provider.duplicatesBeforeImport([
            parse(
              edited.replaceFirst('# Lesson 1', '# Lesson 2'),
              sourcePath: 'unit-2/lesson-2.md',
            ),
          ]),
          hasLength(1),
        );
      },
    );

    test(
      'a Pleco export: its reviews count, pinyin as Pleco writes it',
      () async {
        await provider.importYaml(
          lesson('Mine', 'zh-CN', [('学生', 'xuésheng', 'student')]),
        );
        final parsed = parse(
          lesson('Pleco', 'zh-CN', [('学生', 'xue2sheng5', 'student; pupil')]),
        );
        final id = parsed.lesson.vocabularies.single.id;
        final last = DateTime(2026, 11, 1);
        final pairs = await provider.duplicatesBeforeImport(
          [parsed],
          reviews: [
            ImportedReview(
              vocabId: id,
              firstReviewed: DateTime(2026, 10, 1),
              lastReviewed: last,
              dueDate: last.add(const Duration(days: 9)),
              interval: 9,
              easeFactor: 2.5,
              repetitions: 3,
              lapses: 1,
              lastRating: SrsRating.good,
              source: 'pleco',
            ),
          ],
        );
        expect(pairs.single.incoming.reviews, 4);
        expect(pairs.single.other.reviews, 0);
      },
    );

    test(
      'mergeAfterImport merges what was picked, as an undoable merge',
      () async {
        final food = await provider.importYaml(lesson('Food', 'ja', [eat]));
        final parsed = parse(
          lesson('More', 'ja', [('食べる', 'たべる', 'eat; consume')]),
        );
        final pair = (await provider.duplicatesBeforeImport([parsed])).single;
        final more = (await provider.importParsedLessons([parsed])).single;
        expect(
          await provider.mergeAfterImport([
            (survivorId: pair.other.id, absorbedIds: [pair.incoming.id]),
            // A word the import did not bring is skipped.
            (survivorId: 'gone', absorbedIds: [pair.other.id]),
          ]),
          1,
        );
        expect(more.vocabularies.single.id, food.vocabularies.single.id);
        expect(provider.mergeHistory.single.source, 'import');
        await provider.undoMerge(provider.mergeHistory.single.id);
        expect(more.vocabularies.single.id, isNot(food.vocabularies.single.id));
      },
    );
  });

  group('Reading cards from a lesson file (#470)', () {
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

    const file = '''
target: ja
meaning: en
title: Verbs
cards: [reading, meaning-reading]
vocabulary:
  verbs:
    - target: 食べる
      reading: たべる
      meaning: to eat
  nouns:
    - target: すし
      meaning: sushi
''';

    test('turns on the cards a word has a reading for, and importing '
        'again keeps one turned off in the app off', () async {
      final provider = await loaded();
      var lesson = await provider.importYaml(file);
      final taberu = lesson.vocabularies.firstWhere(
        (word) => word.targetWord == '食べる',
      );
      final reading = taberu.cardOf(CardDirection.wordToReading)!;
      expect(reading.isEnabled, isTrue);
      expect(taberu.cardOf(CardDirection.meaningToReading)!.isEnabled, isTrue);
      // すし has no reading or kanji to ask from.
      expect(
        lesson.vocabularies
            .firstWhere((word) => word.targetWord == 'すし')
            .shared
            .readingCards,
        isEmpty,
      );

      reading.isEnabled = false;
      lesson = await provider.importYaml(file);
      final again = lesson.vocabularies.firstWhere(
        (word) => word.targetWord == '食べる',
      );
      expect(again.cardOf(CardDirection.wordToReading)!.isEnabled, isFalse);
      expect(again.cardOf(CardDirection.meaningToReading)!.isEnabled, isTrue);
    });

    test('taking cards: out of the file turns nothing off', () async {
      final provider = await loaded();
      await provider.importYaml(file);
      final lesson = await provider.importYaml(
        file.replaceFirst('cards: [reading, meaning-reading]\n', ''),
      );
      expect(
        lesson.vocabularies.first
            .cardOf(CardDirection.wordToReading)
            ?.isEnabled,
        isTrue,
      );
    });

    test('the study queue asks a reading card only while the word has its '
        'reading', () async {
      final provider = await loaded();
      final lesson = await provider.importYaml(file);
      List<CardDirection> queued() => [
        for (final item in provider.getStudyQueue(lessonId: lesson.id))
          item.card.direction,
      ];
      expect(queued(), contains(CardDirection.wordToReading));
      expect(queued(), contains(CardDirection.meaningToReading));

      lesson.vocabularies
              .firstWhere((word) => word.targetWord == '食べる')
              .reading =
          '';
      expect(queued(), isNot(contains(CardDirection.wordToReading)));
    });
  });
}

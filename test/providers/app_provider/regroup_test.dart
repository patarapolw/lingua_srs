import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/shared_vocab.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/lesson/lesson_regroup.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/unit_test_storage.dart';

/// Words to regroup in one language: 20 [reviewed], 25 [seen] and 25
/// [fresh], and one [added] later.
class _Sample {
  const _Sample({
    required this.target,
    required this.reviewed,
    required this.seen,
    required this.fresh,
    required this.added,
    required this.sentence,
    required this.newName,
  });

  final String target;
  final List<String> reviewed;
  final List<String> seen;
  final List<String> fresh;
  final String added;

  /// A sentence with a word, and none of the others.
  final String Function(String word) sentence;

  /// The name of the lesson of words not seen.
  final String newName;
}

/// [count] words of two different [characters].
List<String> _pairs(String characters, int count) => [
  for (final a in characters.split(''))
    for (final b in characters.split(''))
      if (a != b) '$a$b',
].sublist(0, count);

final _chinese = _Sample(
  target: 'zh-CN',
  reviewed: _pairs('天地日月星', 20),
  seen: _pairs('猫狗鱼鸟马牛', 25),
  fresh: _pairs('红绿蓝白黑灰', 25),
  added: '沙发',
  sentence: (word) => '这是$word。',
  newName: 'New characters',
);

final _korean = _Sample(
  target: 'ko',
  reviewed: '아침 점심 저녁 오늘 내일 어제 토끼 호랑이 사자 여우 늑대 고양이 강아지 돼지 염소 오리 거위 나비 개미 거미'
      .split(' '),
  seen: '학교 학생 친구 가방 의자 책상 시계 나무 바다 하늘 구름 사과 포도 수박 우유 커피 김치 라면 버스 기차 공항 병원 약국 은행 시장'
      .split(' '),
  fresh: '사전 연필 지갑 신발 모자 장갑 안경 우산 침대 창문 거울 접시 냄비 비누 수건 칫솔 치약 휴지 이불 베개 전화 신문 잡지 편지 우표'
      .split(' '),
  added: '도서관',
  sentence: (word) => '$word도 있어요.',
  newName: 'New',
);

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

  test('words equal in what is known go by how many sentences of the language '
      'use them', () async {
    YamlParseResult lesson(String target, String file, String words) =>
        YamlParserService.parseLessonYaml(
          '---\ntarget: $target\nvocabulary:\n  nouns:\n$words---\n',
          sourcePath: file,
          defaultUnitTitle: file.split('/').first,
        );
    String word(String text, [String? example]) =>
        '    - target: $text\n      en: meaning of $text\n'
        '${example == null ? '' : '      examples:\n        - target: "$example"\n          en: An example.\n'}';
    final [folder, _, other] = await provider.importParsedLessons([
      lesson(
        'zh-CN',
        'Deck/1.md',
        [word('猫狗'), word('鱼鸟'), word('马牛'), word('红绿', '**红绿**和鱼鸟')].join(),
      ),
      // In another folder, and in another language with the same characters.
      lesson(
        'zh-CN',
        'Reader/1.md',
        [word('蓝白', '鱼鸟和**蓝白**'), word('黑灰', '马牛和**黑灰**')].join(),
      ),
      lesson(
        'zh-TW',
        'Taiwan/1.md',
        [
          word('沙发', '猫狗和**沙发**'),
          word('桌椅', '猫狗和**桌椅**'),
          word('门窗', '猫狗和**门窗**'),
        ].join(),
      ),
    ]);
    expect(other.languageKey, isNot(folder.languageKey));
    await provider.setActiveLanguage(folder.languageKey);

    final [plan] = provider.regroupPlan(['Deck'])!;
    expect(
      [for (final word in plan.words) word.targetWord],
      ['鱼鸟', '马牛', '红绿', '猫狗'],
    );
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

  for (final sample in [_chinese, _korean]) {
    group('words of seen sentences, ${sample.target}:', () {
      const folder = ['Course', 'Words'];

      YamlParseResult file(String name, List<String> words) =>
          YamlParserService.parseLessonYaml(
            '''
---
target: ${sample.target}
meaning: en
vocabulary:
  nouns:
${[for (final word in words) '    - id: ${sample.target}-$word\n      target: $word\n      en: meaning of $word'].join('\n')}
---

# $name

Text of $name.
''',
            sourcePath: 'Course/Words/$name.md',
            defaultUnitTitle: joinHierarchyPath(folder),
          );

      /// Two lessons with the new words, seen or not, in turn, then the
      /// reviewed ones.
      Future<(Lesson, Lesson)> import() async {
        final words = [
          for (var i = 0; i < 25; i++) ...[sample.fresh[i], sample.seen[i]],
          ...sample.reviewed,
        ];
        final [first, second] = await provider.importParsedLessons([
          file('One', words.sublist(0, 30)),
          file('Two', words.sublist(30)),
        ]);
        for (final word in second.vocabularies) {
          if (!sample.reviewed.contains(word.targetWord)) continue;
          word.cardTargetToNative
            ..status = SrsStatus.review
            ..lastReviewed = DateTime.now()
            ..dueDate = DateTime.now().add(const Duration(days: 20));
        }
        await provider.setActiveLanguage(first.languageKey);
        return (first, second);
      }

      Future<void> see(Iterable<String> words, {String? language}) async {
        for (final word in words) {
          await provider.recordSentenceShown(
            await provider.addSentenceToPool(
              Sentence(
                targetText: sample.sentence(word),
                translationText: 'A sentence with $word.',
              ),
            ),
            language: language ?? Lesson.languageKeyOf(sample.target),
          );
        }
      }

      String lessonOf(String title, List<String> words) =>
          '$title: ${words.join(' ')}';
      List<String> shape(Iterable<Lesson> lessons) => [
        for (final lesson in lessons)
          lessonOf(lesson.displayTitle, [
            for (final word in lesson.vocabularies) word.targetWord,
          ]),
      ];
      List<Lesson> inFolder([AppProvider? of]) => [
        for (final lesson in (of ?? provider).lessons)
          if (isSameHierarchyPath(lesson.folderPath, folder)) lesson,
      ];

      test('Seen comes after Reviewed, which keeps its words', () async {
        await import();
        await see([...sample.seen, sample.reviewed.last]);

        expect(provider.canRegroup(folder), isTrue);
        final created = await provider.regroupFolder(folder);

        expect(shape(created), [
          lessonOf('Reviewed', sample.reviewed),
          lessonOf('Seen', sample.seen),
          lessonOf(sample.newName, sample.fresh),
        ]);
        expect(created[1].regroup, 'seen');
        expect(shape(inFolder()), shape(created));
        final saved = await StorageService.loadLessons();
        expect(saved.map((lesson) => lesson.regroup), [
          'reviewed',
          'seen',
          'new-pieces',
        ]);
      });

      test('regrouping again picks up what was seen and reviewed '
          'since', () async {
        await import();
        await see(sample.seen);
        final first = await provider.regroupFolder(folder);
        first[1].vocabularies.first.cardTargetToNative
          ..status = SrsStatus.review
          ..dueDate = DateTime.now().add(const Duration(days: 3));
        await see(sample.fresh.take(5));

        final again = await provider.regroupFolder(folder);

        // In Chinese, the word reviewed made its characters known: words
        // with more of them come first.
        final known = sample == _chinese
            ? sample.seen.first.split('')
            : const <String>[];
        final left = [...sample.seen.skip(1), ...sample.fresh.take(5)];
        final seen = [
          for (final count in [2, 1, 0])
            for (final word in left)
              if (known.where(word.contains).length == count) word,
        ];
        expect(shape(again), [
          lessonOf('Reviewed', [...sample.reviewed, sample.seen.first]),
          lessonOf('Seen', seen),
          lessonOf(sample.newName, sample.fresh.skip(5).toList()),
        ]);
      });

      test('a sentence of a reviewed word that no card showed, or one seen '
          'in another language, does not count', () async {
        final (_, second) = await import();
        final word = second.vocabularies.last;
        final sentence = await provider.addSentenceToPool(
          Sentence(
            targetText: sample.sentence(sample.seen.first),
            translationText: 'not shown yet',
          ),
        );
        await provider.linkSentenceToVocab(word, sentence.id);
        await see(sample.seen, language: 'ja');

        final plan = provider.regroupPlan(folder);
        if (sample == _korean) {
          expect(provider.canRegroup(folder), isFalse);
          expect(plan, isNull);
          expect(await provider.regroupFolder(folder), isEmpty);
          expect(inFolder().map((l) => l.displayTitle), ['One', 'Two']);
        } else {
          expect(provider.canRegroup(folder), isTrue);
          expect(plan!.map((l) => l.name), ['Reviewed', sample.newName]);
        }
      });

      test('new cards go on from Seen, and undo puts the lessons back as '
          'they were', () async {
        final (first, second) = await import();
        await see(sample.seen);
        // Started from the second lesson.
        await provider.recordCardReview(
          second.vocabularies.first.cardTargetToNative,
          SrsRating.good,
          language: second.languageKey,
          fromLessonId: second.id,
        );
        final before = shape([first, second]);
        String newCardsFrom() => provider
            .getStudyQueue()
            .firstWhere((item) => item.card.isNewCard)
            .lesson
            .displayTitle;
        expect(newCardsFrom(), 'Two');

        final created = await provider.regroupFolder(folder);
        expect(newCardsFrom(), 'Seen');
        final learnt = created[1].vocabularies.last;
        await provider.recordCardReview(
          learnt.cardTargetToNative,
          SrsRating.good,
          language: second.languageKey,
          fromLessonId: created[1].id,
        );

        expect(await provider.undoRegroup(), isTrue);

        expect(shape(inFolder()), before);
        expect(inFolder().map((l) => l.id), [first.id, second.id]);
        expect(first.markdownContent, contains('Text of One.'));
        expect(inFolder().first.markdownContent, first.markdownContent);
        expect(
          inFolder()
              .expand((lesson) => lesson.vocabularies)
              .firstWhere((word) => word.id == learnt.id)
              .cardTargetToNative
              .isNewCard,
          isFalse,
        );
        expect(newCardsFrom(), 'Two');
      });

      test('importing into it updates words where they are and puts new '
          'ones in Added', () async {
        await import();
        await see(sample.seen);
        await provider.regroupFolder(folder);
        final later = file('One', [sample.seen.first, sample.added]);
        later.lesson.vocabularies.first.translation = 'changed';

        expect(provider.hasLessonForFile(later.lesson), isTrue);
        await provider.importParsedLessons([later]);

        expect(shape(inFolder()), [
          lessonOf('Reviewed', sample.reviewed),
          lessonOf('Seen', sample.seen),
          lessonOf(sample.newName, sample.fresh),
          lessonOf('Added', [sample.added]),
        ]);
        expect(inFolder()[1].vocabularies.first.translation, 'changed');

        // Regrouped again once it was seen, it moves out of Added.
        await see([sample.added]);
        expect(shape(await provider.regroupFolder(folder)), [
          lessonOf('Reviewed', sample.reviewed),
          lessonOf('Seen', [...sample.seen, sample.added]),
          lessonOf(sample.newName, sample.fresh),
        ]);
      });

      test('syncs its lessons, and a sentence seen on another device '
          'counts', () async {
        // Made while nothing is saved, so it starts empty.
        final other = AppProvider();
        addTearDown(other.dispose);
        while (other.isLoading) {
          await Future<void>.delayed(Duration.zero);
        }
        final (first, _) = await import();
        await see(sample.seen);
        await other.apply('a', provider.syncSnapshot('a'), firstSync: true);
        await other.setActiveLanguage(first.languageKey);
        expect(inFolder(other).map((l) => l.displayTitle), ['One', 'Two']);

        final created = await other.regroupFolder(folder);
        expect(created.map((l) => l.displayTitle), [
          'Reviewed',
          'Seen',
          sample.newName,
        ]);
        final after = other.syncSnapshot('b');
        await provider.apply('b', {
          for (final key in provider.syncSnapshot('b').keys)
            if (!after.containsKey(key)) key: null,
          ...after,
        });

        expect(shape(inFolder()), shape(inFolder(other)));
        expect(inFolder().map((l) => l.regroup), [
          'reviewed',
          'seen',
          'new-pieces',
        ]);
      });
    });
  }

  test('a Korean folder is regrouped by the Hanja of its words, those '
      'without going with those of new Hanja', () async {
    const folder = ['Course', 'Words'];
    String entry(String word, String hanja) =>
        '    - target: $word\n      en: meaning of $word'
        '${hanja.isEmpty ? '' : '\n      hanja: $hanja'}';
    final known = _pairs('學生校長先後', 20);
    final some = _pairs('學電話時間食', 30).where((w) => w.contains('學'));
    final fresh = _pairs('電話時間食', 11);
    // Hangul for each word: only the Hanja say what is known.
    final hanjaOf = <String, String>{
      for (final (i, hanja) in [...fresh, ...some, ...known].indexed)
        '단어${String.fromCharCode(0xAC00 + i * 28)}': hanja,
    };
    final native = _korean.fresh.take(20).toList();
    final [lesson, old] = await provider.importParsedLessons([
      for (final (title, unit, words) in [
        (
          'Words',
          joinHierarchyPath(folder),
          [
            for (final word in native) entry(word, ''),
            for (final MapEntry(:key, :value) in hanjaOf.entries)
              entry(key, value),
          ],
        ),
        ('Old', 'Elsewhere', [entry('옛말', '學生校長先後')]),
      ])
        YamlParserService.parseLessonYaml('''
---
target: ko
meaning: en
vocabulary:
  nouns:
${words.join('\n')}
---

# $title
''', defaultUnitTitle: unit),
    ]);
    old.vocabularies.single.cardTargetToNative
      ..status = SrsStatus.review
      ..dueDate = DateTime.now().add(const Duration(days: 3));
    await provider.setActiveLanguage(lesson.languageKey);

    expect(provider.canRegroup(folder), isTrue);
    expect(provider.regroupPiecesName(folder), 'Hanja');
    final plan = provider.regroupPlan(folder)!;

    // Ten words of some known Hanja are too few for a lesson, so they go
    // to the front of the next tier.
    expect(some, hasLength(10));
    expect(plan.map((l) => (l.name, l.tier)), [
      ('Ready', RegroupTier.ready),
      ('New', RegroupTier.newPieces),
    ]);
    expect(plan.first.words.map((w) => w.hanja), known);
    expect(plan.last.words.map((w) => w.hanja), [
      ...some,
      for (final _ in native) '',
      ...fresh,
    ]);
  });

  test('a folder with lessons in two languages is regrouped by the one '
      'shown', () async {
    const folder = ['Mixed'];
    YamlParseResult file(
      _Sample sample,
    ) => YamlParserService.parseLessonYaml('''
---
target: ${sample.target}
meaning: en
vocabulary:
  nouns:
${[
      for (final word in [...sample.fresh, ...sample.seen]) '    - target: $word\n      en: meaning of $word',
    ].join('\n')}
---

# Lesson ${sample.target}
''', defaultUnitTitle: 'Mixed');
    final [chinese, korean] = await provider.importParsedLessons([
      file(_chinese),
      file(_korean),
    ]);
    // Korean words seen on Korean cards, and one on a Chinese card.
    for (final (word, lesson) in [
      for (final word in _korean.seen.skip(1)) (word, korean),
      (_korean.seen.first, chinese),
    ]) {
      await provider.recordSentenceShown(
        await provider.addSentenceToPool(
          Sentence(
            targetText: _korean.sentence(word),
            translationText: 'with $word',
          ),
        ),
        language: lesson.languageKey,
      );
    }

    await provider.setActiveLanguage(chinese.languageKey);
    expect(provider.regroupPlan(folder)!.map((l) => (l.name, l.words.length)), [
      ('New characters', 50),
    ]);

    await provider.setActiveLanguage(korean.languageKey);
    final created = await provider.regroupFolder(folder);
    expect(created.map((l) => (l.displayTitle, l.vocabularies.length)), [
      ('Seen', 24),
      ('New', 26),
    ]);
    expect(created.map((l) => l.languageKey).toSet(), {korean.languageKey});
    expect(provider.lessons, [same(chinese), ...created]);
    expect(chinese.vocabularies, hasLength(50));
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

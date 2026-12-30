// Checks *Regroup words* (#531) on the real library, with sync off: the
// steps of the PR's manual checks, done through the provider.
//
// 1. Regroups the folder (REGROUP_FOLDER, `Level 7-9` by default) and times
//    it: every word once, its progress and due cards as before, new words
//    of sentences seen on review cards in *Seen* and no others, *Ready*
//    words made of known characters, and Learn New Words of *Ready 1*
//    picking only such words. (A tier of under 20 words is at the front of
//    the next one, so *Ready* can hold seen words, and *Seen* reviewed
//    ones.)
// 2. Studies a new card of *Ready 1* (or of *Seen 1*, in a folder without
//    *Ready*, as in any language but Chinese), then undoes the regroup: the
//    folder's lessons come back with their ids, titles, text and words in
//    order, and the card keeps its progress.
// 3. Regroups again twice and undoes the newest: the first's lessons come
//    back as they were. Undo works only once.
// 4. With PLECO_XML, reads that export as the import screen does, imports
//    what it offers, and counts what the folder then holds: no lesson but
//    *Added*, every word once.
//
// It writes the app's real data, so back it up first and restore it after,
// with windows_data.sh (AGENTS.md, "Automated device checks"):
//
//   tool/device_checks/windows_data.sh backup
//   flutter drive --profile -d windows \
//     --driver=tool/device_checks/driver.dart \
//     --target=tool/device_checks/regroup_folder.dart \
//     --dart-define=PLECO_XML=C:/path/to/flash-2612031019.xml
//   tool/device_checks/windows_data.sh restore
//
// Counts and times, with each step's longest gap between frames (how long
// the window could not redraw), are printed on a REGROUP_CHECK line and
// written to build/integration_response_data.json; no word is named.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/languages/pleco/pleco_places.dart';
import 'package:lingua_srs/main.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/services/storage/coalescing_preferences_store.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:lingua_srs/services/study/word_readiness.dart';
import 'package:lingua_srs/views/yaml_import_view.dart';
import 'package:provider/provider.dart';

import 'check_provider.dart';

const _xmlPath = String.fromEnvironment('PLECO_XML');
const _folderName = String.fromEnvironment(
  'REGROUP_FOLDER',
  defaultValue: 'Level 7-9',
);

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Regroup words on the real library', (tester) async {
    CoalescingPreferencesStore.install();
    final provider = DeviceCheckProvider();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppProvider>.value(value: provider),
          ChangeNotifierProvider(create: (_) => AudioService()),
        ],
        child: const LinguaSrsApp(),
      ),
    );
    for (var i = 0; i < 600 && provider.isLoading; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(provider.isLoading, isFalse, reason: 'library never loaded');

    final report = <String, Object?>{};
    final steps = <String, Map<String, int>>{};
    report['steps'] = steps;

    /// Runs [work] while frames go on, as the app does, and returns its
    /// result and how long it took.
    Future<(T, int)> timed<T>(String step, Future<T> Function() work) async {
      final watch = Stopwatch()..start();
      T? result;
      var done = false;
      // Work done before its first await blocks the frames too, so the
      // first gap counts from here.
      final running = work().then((value) {
        result = value;
        done = true;
      });
      var last = Duration.zero;
      var longestGap = Duration.zero;
      var frames = 0;
      while (!done) {
        await tester.pump(const Duration(milliseconds: 16));
        frames++;
        final gap = watch.elapsed - last;
        if (gap > longestGap) longestGap = gap;
        last = watch.elapsed;
      }
      await running;
      watch.stop();
      steps[step] = {
        'ms': watch.elapsedMilliseconds,
        'frames': frames,
        'longestFrameGapMs': longestGap.inMilliseconds,
      };
      await tester.pump();
      return (result as T, watch.elapsedMilliseconds);
    }

    final broken = <String, int>{};
    void fail(String what) => broken[what] = (broken[what] ?? 0) + 1;

    // The folder, and the language it is in.
    final paths = {
      for (final lesson in provider.lessons)
        if (lesson.folderPath.isNotEmpty &&
            lesson.folderPath.last == _folderName)
          lesson.folderPath.join('/'): lesson,
    };
    expect(paths, hasLength(1), reason: 'one folder named $_folderName');
    final folder = paths.values.single.folderPath;
    final language = paths.values.single.languageKey;
    final support = LanguageSupport.of(paths.values.single.targetLanguage);
    await provider.setActiveLanguage(language);
    await tester.pump();

    // In the order the lesson list shows them: by their saved ranks, and
    // those without one after the last rank, in the order they are stored.
    List<Lesson> inFolder() {
      final order = provider.lessonHierarchyOrder;
      final last = order.values.fold(-1, (a, b) => a > b ? a : b);
      final ranked = [
        for (final (index, lesson) in provider.lessons.indexed)
          if (lesson.languageKey == language &&
              lesson.folderPath.join('/') == folder.join('/'))
            (order['lesson:${lesson.id}'] ?? last + index + 1, index, lesson),
      ];
      ranked.sort(
        (a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2),
      );
      return [for (final (_, _, lesson) in ranked) lesson];
    }

    String cards(VocabItem word) => jsonEncode([
      word.cardTargetToNative.toJson(),
      word.cardNativeToTarget.toJson(),
    ]);
    bool isDue(VocabItem word) =>
        (word.cardTargetToNative.isEnabled && word.cardTargetToNative.isDue) ||
        (word.cardNativeToTarget.isEnabled && word.cardNativeToTarget.isDue);
    Set<String> known() => {
      for (final lesson in provider.lessons)
        if (lesson.languageKey == language)
          for (final word in lesson.vocabularies)
            if (word.cardTargetToNative.status != SrsStatus.isNew ||
                word.cardNativeToTarget.status != SrsStatus.isNew)
              ...support.knownPieces(pieceForms(word, support)),
    };
    final sentenceText = {
      for (final sentence in provider.sentences)
        sentence.id: sentence.targetText,
    };
    final seenSentences = SentenceWords([
      for (final id in provider.seenSentencesOf(language).keys)
        ?sentenceText[id],
    ]);
    // Found as the study queue finds it.
    bool isSeen(VocabItem word) =>
        !word.isReviewed &&
        seenSentences.hasAny(
          [
            ...pieceForms(word, support),
            if (support.formFields.contains(WordForm.kanji)) word.kanji,
          ].expand(support.findInSentences),
        );
    // The lessons in the folder: ids, titles, text and word ids in order.
    String shape(List<Lesson> lessons) => jsonEncode([
      for (final lesson in lessons)
        [
          lesson.id,
          lesson.title,
          lesson.markdownContent,
          [for (final word in lesson.vocabularies) word.id],
        ],
    ]);

    /// Each word of the folder once, by id, with its cards.
    Map<String, String> progress() => {
      for (final lesson in inFolder())
        for (final word in lesson.vocabularies) word.id: cards(word),
    };
    void checkWordsOnce(String step, Set<String> expected) {
      final ids = [
        for (final lesson in inFolder())
          for (final word in lesson.vocabularies) word.id,
      ];
      if (ids.length != ids.toSet().length) fail('$step: a word twice');
      if (!ids.toSet().containsAll(expected)) fail('$step: a word lost');
    }

    final original = inFolder();
    final originalShape = shape(original);
    final before = progress();
    final dueBefore = {
      for (final lesson in original)
        for (final word in lesson.vocabularies)
          if (isDue(word)) word.id,
    };
    final seenWords = {
      for (final lesson in original)
        for (final word in lesson.vocabularies)
          if (isSeen(word)) word.id,
    };
    report['before'] = {
      'seenSentences': provider.seenSentencesOf(language).length,
      'seenWords': seenWords.length,
      'lessons': original.length,
      'withText': provider.lessonsWithTextIn(folder).length,
      'entries': original.fold(0, (sum, l) => sum + l.vocabularies.length),
      'words': before.length,
      'due': dueBefore.length,
      'lessonsInLanguage': provider.lessons
          .where((l) => l.languageKey == language)
          .length,
    };

    // 1. Regroup.
    expect(
      provider.canRegroup(folder),
      isTrue,
      reason: 'without characters, needs new words in seen sentences',
    );
    final plan = provider.regroupPlan(folder)!;
    final (first, firstMs) = await timed(
      'regroup',
      () => provider.regroupFolder(folder),
    );
    report['regroupMs'] = firstMs;
    final tiers = <String, Map<String, Object>>{};
    for (final lesson in first) {
      final tier = tiers.putIfAbsent(
        lesson.regroup!,
        () => {'lessons': 0, 'words': 0, 'min': 1 << 30, 'max': 0},
      );
      final size = lesson.vocabularies.length;
      tier['lessons'] = (tier['lessons']! as int) + 1;
      tier['words'] = (tier['words']! as int) + size;
      if (size < (tier['min']! as int)) tier['min'] = size;
      if (size > (tier['max']! as int)) tier['max'] = size;
    }
    report['tiers'] = tiers;
    report['names'] = [
      for (final lesson in first)
        if (lesson == first.first ||
            lesson == first.last ||
            lesson.regroup != first[first.indexOf(lesson) - 1].regroup)
          lesson.title,
    ];
    if (plan.length != first.length) fail('1: plan and lessons differ');
    if (shape(inFolder()) != shape(first)) fail('1: folder is not the new');
    checkWordsOnce('1', before.keys.toSet());
    final afterFirst = progress();
    for (final MapEntry(:key, :value) in before.entries) {
      if (afterFirst[key] != value) fail('1: progress changed');
    }
    for (final lesson in first) {
      for (final word in lesson.vocabularies) {
        if (dueBefore.contains(word.id) && !isDue(word)) fail('1: due lost');
      }
    }
    final seenPlaced = {
      for (final lesson in first)
        if (lesson.regroup == 'seen')
          for (final word in lesson.vocabularies)
            if (!word.isReviewed) word.id,
    };
    if (seenPlaced.isNotEmpty && !seenPlaced.containsAll(seenWords)) {
      fail('1: seen word outside Seen');
    }
    // Under 20 seen words, they are in the next tier.
    if (seenPlaced.isEmpty && seenWords.length >= 20) fail('1: no Seen');
    // The last tier, when small, goes to the end of the one before.
    if (first.last.regroup != 'seen' && !seenWords.containsAll(seenPlaced)) {
      fail('1: word in Seen without a seen sentence');
    }
    final knownNow = known();
    for (final lesson in first.where((l) => l.regroup == 'ready')) {
      for (final word in lesson.vocabularies) {
        if (seenWords.contains(word.id)) continue;
        final pieces = support.knownPieces(pieceForms(word, support));
        if (pieces.isEmpty || !knownNow.containsAll(pieces)) {
          fail('1: Ready word with a new character');
        }
      }
    }
    final ready1 = first.firstWhere(
      (l) => l.regroup == 'ready',
      orElse: () => first.firstWhere((l) => l.regroup == 'seen'),
    );
    final learn = provider
        .getLearnNewQueue(ready1.id)
        .where((item) => item.card.isNewCard)
        .toList();
    report['ready1'] = {
      'title': ready1.title,
      'words': ready1.vocabularies.length,
      'newCards': ready1.newCardsCount,
      'learnNewPicked': learn.length,
    };
    for (final item in learn) {
      if (ready1.regroup == 'ready' &&
          !seenWords.contains(item.vocab.id) &&
          !knownNow.containsAll(
            support.knownPieces(pieceForms(item.vocab, support)),
          )) {
        fail('1: Learn New picked a word with a new character');
      }
    }

    // 2. Study a new card of Ready 1, then undo.
    expect(learn, isNotEmpty, reason: 'the lesson has new cards to study');
    final studied = learn.first;
    await provider.recordCardReview(
      studied.card,
      SrsRating.good,
      fromLessonId: ready1.id,
    );
    final studiedCards = cards(studied.vocab);
    final (undone, undoMs) = await timed('undo', provider.undoRegroup);
    report['undoMs'] = undoMs;
    if (!undone) fail('2: undo refused');
    if (shape(inFolder()) != originalShape) {
      fail('2: old lessons differ');
      final back = inFolder();
      final was = {for (final lesson in original) lesson.id: lesson};
      report['undoDiff'] = {
        'lessons': [original.length, back.length],
        'sameOrder':
            [for (final lesson in original) lesson.id].join() ==
            [for (final lesson in back) lesson.id].join(),
        'missing': original.where((l) => !back.any((b) => b.id == l.id)).length,
        for (final (what, of) in <(String, Object Function(Lesson))>[
          ('title', (l) => l.title),
          ('text', (l) => l.markdownContent),
          ('words', (l) => [for (final w in l.vocabularies) w.id].join(',')),
          ('wordCount', (l) => l.vocabularies.length),
        ])
          what: back
              .where((l) => was[l.id] != null && of(was[l.id]!) != of(l))
              .length,
      };
    }
    final afterUndo = progress();
    if (afterUndo[studied.vocab.id] != studiedCards) {
      fail('2: studied word lost its progress');
    }
    for (final MapEntry(:key, :value) in before.entries) {
      if (key != studied.vocab.id && afterUndo[key] != value) {
        fail('2: progress changed');
      }
    }
    if (await provider.undoRegroup()) fail('2: undone twice');

    // 3. Regroup twice, undo the newest.
    final (second, secondMs) = await timed(
      'regroup 2',
      () => provider.regroupFolder(folder),
    );
    report['secondRegroupMs'] = secondMs;
    report['secondLessons'] = second.length;
    final secondShape = shape(inFolder());
    final (third, _) = await timed(
      'regroup 3',
      () => provider.regroupFolder(folder),
    );
    report['thirdLessons'] = third.length;
    final (undoneAgain, _) = await timed('undo 2', provider.undoRegroup);
    if (!undoneAgain) fail('3: undo refused');
    if (shape(inFolder()) != secondShape) fail('3: first regroup not back');
    if (progress()[studied.vocab.id] != studiedCards) {
      fail('3: studied word lost its progress');
    }
    if (provider.lastRegroup != null) fail('3: undo offered again');
    checkWordsOnce('3', before.keys.toSet());

    // 4. Import the export again.
    if (_xmlPath.isNotEmpty) {
      final file = File(_xmlPath);
      final sources = [
        PickedMarkdownSource(
          name: file.uri.pathSegments.last,
          sourceKey: file.uri.toString(),
          bytes: await file.readAsBytes(),
        ),
      ];
      final importedSources =
          await StorageService.loadImportedMarkdownSources();
      final places = PlecoPlaces.of(provider.lessons);
      var read = parsePickedMarkdownSources(
        sources,
        importedSources,
        plecoPlaces: places,
      );
      final lessonless = {
        for (var i = 0; i < read.unchangedKeys.length; i++)
          if (!provider.hasLessonForFile(read.unchangedLessons[i]))
            read.unchangedKeys[i],
      };
      if (lessonless.isNotEmpty) {
        read = parsePickedMarkdownSources(
          sources,
          importedSources,
          reimport: lessonless,
          plecoPlaces: places,
        );
      }
      bool ofFolder(MarkdownImportFile file) =>
          file.preview.lesson.folderPath.isNotEmpty &&
          file.preview.lesson.folderPath.last == _folderName;
      final lessonsBefore = provider.lessons.map((l) => l.id).toSet();
      final folderBefore = inFolder().map((l) => l.id).toSet();
      final (_, importMs) = await timed(
        'import',
        () => provider.importLessonFiles(
          [for (final file in read.imports) file.preview],
          reviews: [for (final file in read.imports) ...file.reviews],
          exported: {...exportedWordIds(read.imports)},
        ),
      );
      final made = provider.lessons.where((l) => !lessonsBefore.contains(l.id));
      final folderMade = inFolder().where((l) => !folderBefore.contains(l.id));
      report['reimport'] = {
        'offered': read.imports.length,
        'offeredInFolder': read.imports.where(ofFolder).length,
        'unchanged': read.unchanged,
        'lessonless': lessonless.length,
        'errors': read.errors.length,
        'ms': importMs,
        'lessonsMade': made.length,
        'lessonsMadeInFolder': [for (final l in folderMade) l.title],
        'wordsInFolder': progress().length,
      };
      for (final lesson in folderMade) {
        if (lesson.regroup != 'imported') fail('4: a lesson besides Added');
      }
      checkWordsOnce('4', before.keys.toSet());
    }

    report['broken'] = broken;
    binding.reportData = report;
    debugPrint('REGROUP_CHECK ${jsonEncode(report)}');
    expect(broken, isEmpty);
  });
}

/// The written forms of [word] its pieces are read from, as the app does.
List<String> pieceForms(VocabItem word, LanguageSupport support) => [
  word.targetWord,
  word.simplified,
  word.traditional,
  if (support.formFields.contains(WordForm.hanja)) word.hanja,
];

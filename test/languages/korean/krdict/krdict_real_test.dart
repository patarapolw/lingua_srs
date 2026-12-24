import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/korean/krdict/krdict_data.dart';
import 'package:lingua_srs/languages/korean/krdict/krdict_lessons.dart';
import 'package:lingua_srs/models/vocab_merge_record.dart';
import 'package:lingua_srs/services/lesson/dictionary_lessons.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

import '../../../support/krdict_sample.dart';

/// The whole of the Korean Basic Dictionary, when `KRDICT_FILE` names the
/// file `tool/krdict/build.dart` made: it is too big for the repo. Every tag
/// that can be picked, each in full, as words, lessons and lessons read
/// back.
void main() {
  final path = Platform.environment['KRDICT_FILE'];

  test(
    'every tag of the real krdict makes lessons that read back whole',
    () async {
      final store = MemoryKrdictStore(kept: File(path!).readAsBytesSync());
      final watch = Stopwatch()..start();
      final index = (await store.load())!;
      printOnFailure('load ${watch.elapsedMilliseconds} ms');
      final tags = index.tags;
      // Read once: the app reads the file again for each choice of tags.
      final every = await store.entries([
        for (var place = 0; place < index.entries; place++) place,
      ]);
      expect(every, hasLength(index.entries));
      expect(
        {for (final entry in every) KrdictLessons.wordId(entry)},
        hasLength(every.length),
        reason: 'word ids are unique',
      );
      final report = <(int, String)>[];
      for (final (place, tag) in tags.indexed) {
        final codes = {tag.code};
        final found = index.matching(codes);
        expect(found, hasLength(index.counts[place]), reason: tag.code);
        final entries = [for (final place in found) every[place]];
        final words = KrdictLessons.newWords(
          entries,
          saved: const [],
          limit: found.length,
        );
        expect(words, hasLength(found.length), reason: tag.code);
        final files = KrdictLessons.write(
          words,
          path: DictionaryLessons.folderPath(KrdictLessons.folder, [tag]),
          numbers: DictionaryLessons.freeNumbers(const [], const []),
          perLesson: 100,
          tags: tags,
        );
        var total = 0;
        var withSentence = 0;
        for (final file in files) {
          final lesson = YamlParserService.parseLessonYaml(file.contents)
              .lesson;
          total += lesson.vocabularies.length;
          withSentence += lesson.vocabularies
              .where((word) => word.sentenceIds.isNotEmpty)
              .length;
          expect(lesson.folderPath, file.path.take(2), reason: tag.code);
        }
        expect(total, min(found.length, 5000), reason: tag.code);
        expect(files.length, lessThanOrEqualTo(50), reason: tag.code);
        report.add((
          found.length,
          '${tag.code} [${tag.label}] ${files.length} lessons, '
              '$withSentence of $total with a sentence: '
              '${words.take(10).map((w) => w.word).join(' ')}',
        ));
      }
      report.sort((a, b) => b.$1.compareTo(a.$1));
      for (final (count, line) in report) {
        // ignore: avoid_print
        print('$count $line');
      }
      // Of every word with a sentence in krdict, how many lessons give one.
      final sentences = [
        for (final entry in every)
          if (entry.senses.firstOrNull?.examples.isNotEmpty ?? false) entry,
      ];
      final marked = sentences.where(
        (entry) => entry.senses.first.examples.any(
          (example) => KrdictLessons.emphasized(example, entry) != null,
        ),
      );
      // ignore: avoid_print
      print(
        'sentences: ${marked.length} of ${sentences.length} words with one '
        'get one',
      );

      // Saved words of a big library, which beginner words are passed for.
      final beginner = index.matching({KrdictTag.beginner});
      final all = await store.entries(beginner);
      final saved = <VocabGroup>[
        for (final entry in all.take(2000)) KrdictLessons.group(entry),
      ];
      watch.reset();
      final next = KrdictLessons.newWords(all, saved: saved, limit: 300);
      // ignore: avoid_print
      print(
        'beginner: ${beginner.length}; 300 after 2000 saved in '
        '${watch.elapsedMilliseconds} ms',
      );
      final ids = {for (final group in saved) group.id};
      expect(next, isNotEmpty);
      expect(next.any((w) => ids.contains(KrdictLessons.wordId(w))), isFalse);
    },
    skip: path == null ? 'KRDICT_FILE is not set' : false,
    timeout: const Timeout(Duration(minutes: 8)),
  );
}

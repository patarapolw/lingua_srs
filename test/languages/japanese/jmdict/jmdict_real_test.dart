import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_data.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_lessons.dart';
import 'package:lingua_srs/models/vocab_merge_record.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

import '../../../support/jmdict_sample.dart';

/// The whole of JMdict, when `JMDICT_FILE` names the file
/// `tool/jmdict/build.dart` made: it is too big for the repo. Every tag that
/// can be picked, each in full, as words, lessons and lessons read back.
void main() {
  final path = Platform.environment['JMDICT_FILE'];

  test(
    'every tag of the real JMdict makes lessons that read back whole',
    () async {
      final store = MemoryJmdictStore(kept: File(path!).readAsBytesSync());
      final watch = Stopwatch()..start();
      final index = (await store.load())!;
      printOnFailure('load ${watch.elapsedMilliseconds} ms');
      final tags = index.header.tags;
      // Read once: the app reads the file again for each choice of tags.
      final every = await store.entries([
        for (var place = 0; place < index.header.entries; place++) place,
      ]);
      expect(every, hasLength(index.header.entries));
      final report = <(int, String)>[];
      for (final (place, tag) in tags.indexed) {
        final codes = {tag.code};
        final found = index.matching(codes);
        expect(found, hasLength(index.counts[place]), reason: tag.code);
        watch.reset();
        final entries = [for (final place in found) every[place]];
        final words = JmdictLessons.newWords(
          entries,
          codes: codes,
          tags: tags,
          saved: const [],
          limit: found.length,
        );
        expect(words, hasLength(found.length), reason: tag.code);
        final files = JmdictLessons.write(
          words,
          path: JmdictLessons.folderPath([tag]),
          numbers: JmdictLessons.freeNumbers(const [], const []),
          perLesson: 100,
          tags: tags,
        );
        final made = watch.elapsedMilliseconds;
        var total = 0;
        for (final file in files) {
          final lesson = YamlParserService.parseLessonYaml(file.contents)
              .lesson;
          total += lesson.vocabularies.length;
          expect(lesson.folderPath, file.path.take(2), reason: tag.code);
        }
        expect(total, min(found.length, 5000), reason: tag.code);
        expect(files.length, lessThanOrEqualTo(50), reason: tag.code);
        report.add((
          found.length,
          '${tag.code} [${tag.label}] ${files.length} lessons; made $made, parsed ${watch.elapsedMilliseconds} ms: '
              '${words.take(12).map((w) => w.$1.kanji.isEmpty ? w.$1.kana : w.$1.kanji).join(' ')}',
        ));
      }
      report.sort((a, b) => b.$1.compareTo(a.$1));
      for (final (count, line) in report) {
        // ignore: avoid_print
        print('$count $line');
      }
      // Saved words of a big library, which the most common are passed for.
      final common = {JmdictTag.common.code};
      final found = index.matching(common);
      watch.reset();
      final all = await store.entries(found);
      // ignore: avoid_print
      print('common: read in ${watch.elapsedMilliseconds} ms');
      final saved = <VocabGroup>[
        for (final (entry, sense) in JmdictLessons.newWords(
          all,
          codes: common,
          tags: tags,
          saved: const [],
          limit: 10000,
        ))
          JmdictLessons.group(entry, sense),
      ];
      watch.reset();
      final next = JmdictLessons.newWords(
        all,
        codes: common,
        tags: tags,
        saved: saved,
        limit: 500,
      );
      // ignore: avoid_print
      print(
        'common: ${found.length}; 500 after 10000 saved in '
        '${watch.elapsedMilliseconds} ms',
      );
      expect(next, hasLength(500));
      final ids = {for (final group in saved) group.id};
      expect(
        next.any((w) => ids.contains(JmdictLessons.wordId(w.$1, w.$2))),
        isFalse,
      );
    },
    skip: path == null ? 'JMDICT_FILE is not set' : false,
    timeout: const Timeout(Duration(minutes: 8)),
  );
}

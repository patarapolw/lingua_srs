import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/mandarin/wiktionary/wiktionary_data.dart';
import 'package:lingua_srs/languages/mandarin/wiktionary/wiktionary_index.dart';
import 'package:lingua_srs/languages/mandarin/wiktionary/wiktionary_lessons.dart';
import 'package:lingua_srs/services/lesson/dictionary_lessons.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

import '../../../support/wiktionary_sample.dart';

/// The whole of Wiktionary's Mandarin words, when `WIKTIONARY_FILE` names the
/// file `tool/wiktionary/build.dart` made: it is too big for the repo. Every
/// tag that can be picked, as lessons read back.
void main() {
  final path = Platform.environment['WIKTIONARY_FILE'];

  for (final language in ['zh-cn', 'zh-tw']) {
    test(
      '$language: every tag of the real file makes lessons that read back '
      'whole',
      () async {
        final store = MemoryWiktionaryStore(
          kept: File(path!).readAsBytesSync(),
        );
        final index = (await store.load())!;
        final tags = index.tags;
        // Read once: the app reads the file again for each choice of tags.
        final every = await store.entries([
          for (var place = 0; place < index.entries; place++) place,
        ]);
        expect(every, hasLength(index.entries));
        final ids = <String>{};
        for (final entry in every) {
          for (final sense in entry.senses) {
            final id = WiktionaryLessons.wordId(entry, sense, language);
            expect(ids.add(id), isTrue, reason: 'one id for two words: $id');
          }
        }
        final report = <(int, String)>[];
        for (final (place, tag) in tags.indexed) {
          final found = index.matching({tag.code});
          expect(found, hasLength(index.counts[place]), reason: tag.code);
          final words = <WiktionaryWord>[
            for (final at in found.take(5000))
              (
                every[at],
                WiktionaryIndex.senseOf(every[at], {tag.code}, tags)!,
              ),
          ];
          final files = WiktionaryLessons.write(
            words,
            language: language,
            path: DictionaryLessons.folderPath(WiktionaryLessons.folder, [tag]),
            numbers: DictionaryLessons.freeNumbers(const [], const []),
            perLesson: 100,
            tags: tags,
          );
          var total = 0;
          for (final file in files) {
            final lesson = YamlParserService.parseLessonYaml(file.contents)
                .lesson;
            total += lesson.vocabularies.length;
            for (final word in lesson.vocabularies) {
              expect(word.targetWord, isNotEmpty, reason: tag.code);
              expect(word.reading, isNotEmpty, reason: word.targetWord);
              expect(word.translation, isNotEmpty, reason: word.targetWord);
            }
          }
          expect(total, min(found.length, 5000), reason: tag.code);
          if (tag.kind != WiktionaryTagKind.subject || found.length > 400) {
            report.add((
              found.length,
              '${tag.code}: '
                  '${words.take(8).map((w) => w.$1.traditional).join(' ')}',
            ));
          }
        }
        report.sort((a, b) => b.$1.compareTo(a.$1));
        for (final (count, line) in report) {
          // ignore: avoid_print
          print('$count $line');
        }
      },
      skip: path == null ? 'WIKTIONARY_FILE is not set' : false,
      timeout: const Timeout(Duration(minutes: 8)),
    );
  }
}

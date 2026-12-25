import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/mandarin/wiktionary/mandarin_wiktionary_lessons.dart';
import 'package:lingua_srs/services/dictionary/dictionary_file.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_data.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_index.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_language.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_lessons.dart';
import 'package:lingua_srs/services/lesson/dictionary_lessons.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

import '../../../support/wiktionary_sample.dart';

/// The whole of Wiktionary's words, when `WIKTIONARY_FOLDER` names the folder
/// `tool/wiktionary/fetch.sh` filled: they are too big for the repo. Every
/// tag that can be picked, as lessons read back. `WIKTIONARY_LANGUAGES` picks
/// some (`es,zh-tw`), to run them side by side.
void main() {
  final folder = Platform.environment['WIKTIONARY_FOLDER'];
  final only = Platform.environment['WIKTIONARY_LANGUAGES']?.split(',');

  for (final lessons in [
    const MandarinWiktionaryLessons('zh-cn'),
    const MandarinWiktionaryLessons('zh-tw'),
    for (final source in WiktionaryLanguage.all.skip(1))
      WiktionaryLessons(source, source.code),
  ]) {
    final language = lessons.language;
    if (only != null && !only.contains(language)) continue;
    test(
      '$language: every tag of the real file makes lessons that read back '
      'whole',
      () async {
        final store = MemoryWiktionaryStore(
          source: lessons.source,
          kept: File(
            '$folder/${DictionaryFile.hosted(lessons.source.file, WiktionaryHeader.format)}',
          ).readAsBytesSync(),
        );
        final index = (await store.load())!;
        final tags = index.tags;
        // Read once: the app reads the file again for each choice of tags.
        final every = await store.entries([
          for (var place = 0; place < index.entries; place++) place,
        ]);
        expect(every, hasLength(index.entries));
        expect(every.length, greaterThan(lessons.source.fewest));
        final chinese = lessons.source.section == 'Chinese';
        final ids = <String>{};
        for (final entry in every) {
          if (chinese) expect(entry.reading, isNotEmpty, reason: entry.word);
          for (final sense in entry.senses) {
            final id = lessons.wordId(entry, sense);
            expect(ids.add(id), isTrue, reason: 'one id for two words: $id');
            for (final example in sense.examples) {
              expect(example.text, isNot(contains('****')), reason: id);
              expect(example.english, isNotEmpty, reason: id);
            }
          }
        }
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
          final files = lessons.write(
            words,
            path: DictionaryLessons.folderPath(lessons.folder, [tag]),
            first: 1,
            perLesson: 100,
            tags: tags,
          );
          final sent = {
            for (final (entry, sense) in words)
              lessons.wordId(entry, sense): (entry, sense),
          };
          var total = 0;
          for (final file in files) {
            final read = YamlParserService.parseLessonYaml(file.contents);
            expect(
              read.lesson.targetLanguage.toLowerCase(),
              language,
              reason: tag.code,
            );
            final byId = {for (final s in read.sentences) s.id: s};
            total += read.lesson.vocabularies.length;
            for (final word in read.lesson.vocabularies) {
              final (entry, sense) = sent[word.id]!;
              expect(word.targetWord, lessons.wordOf(entry));
              expect(word.reading, lessons.readingOf(entry));
              expect(word.translation, isNotEmpty, reason: word.targetWord);
              // Each sentence has the word emphasized as in the file, and
              // blanked.
              final sentences = [
                for (final id in word.sentenceEmphasis.keys) byId[id]!,
              ];
              expect(
                {for (final s in sentences) word.targetTextFor(s)},
                {
                  for (final example in sense.examples)
                    if (example.text.contains('**'))
                      lessons.simplified && example.simplified.isNotEmpty
                          ? example.simplified
                          : example.text,
                },
                reason: '${tag.code}: ${word.targetWord}',
              );
              for (final sentence in sentences) {
                expect(word.clozeFor(sentence), contains('(___)'));
              }
            }
          }
          expect(total, min(found.length, 5000), reason: tag.code);
        }
        // ignore: avoid_print
        print('$language: ${every.length} words, ${tags.length} tags');
      },
      skip: folder == null ? 'WIKTIONARY_FOLDER is not set' : false,
      timeout: const Timeout(Duration(minutes: 8)),
    );
  }
}

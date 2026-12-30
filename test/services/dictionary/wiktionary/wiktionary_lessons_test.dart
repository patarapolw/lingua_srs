import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/note_formats.dart';
import 'package:lingua_srs/models/vocab_merge_record.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_data.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_language.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_lessons.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_words_json.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

import '../../../support/wiktionary_sample.dart';
import '../../../support/wiktionary_words_sample.dart';

void main() {
  YamlParseResult parse(
    WiktionaryLessons lessons,
    List<WiktionaryEntry> entries,
    WiktionaryHeader header,
  ) => YamlParserService.parseLessonYaml(
    lessons
        .write(
          [for (final entry in entries) (entry, entry.senses.first)],
          path: const [WiktionaryLessons.name, 'test'],
          first: 1,
          perLesson: 50,
          tags: header.tags,
        )
        .single
        .contents,
  );

  for (final source in WiktionaryLanguage.others.values) {
    test('${source.name}: words with their notes and conjugated sentence', () {
      final (header, entries) = wordsSample(source.code);
      final read = parse(
        WiktionaryLessons(source, source.code),
        entries,
        header,
      );
      expect(read.lesson.targetLanguage, source.code);
      expect(read.lesson.meaningLanguage, 'en');
      final go = read.lesson.vocabularies.firstWhere((w) => w.pos == 'verbs');
      expect(go.targetWord, entries.first.word);
      expect(go.reading, '');
      expect(go.translation, 'to go');
      expect(go.notes, startsWith('```wiktionary ${go.targetWord}\n'));
      // The source opens as a link.
      final shown = NoteFormats.expand(go.notes);
      expect(shown, startsWith('[Wiktionary](https://en.wiktionary.org/wiki/'));
      expect(shown, contains('#${source.section}), CC BY-SA 4.0: verb'));
      expect(shown, contains('\n\n(colloquial) to go [with to ‘somewhere’]'));
      // Vietnamese has only its classifiers there.
      expect(
        go.notes,
        source.code == 'vi'
            ? isNot(contains('(past'))
            : contains('${entries.first.word} (past went)'),
      );
      expect(read.sentences.single.targetText, endsWith('went home.'));
      // Blanks the word as it is conjugated.
      expect(go.clozeFor(read.sentences.single), contains('(___) home.'));
    });
  }

  test('a region\'s lessons are of that region, with ids of their own', () {
    final (header, entries) = wordsSample('pt');
    final source = WiktionaryLanguage.others['pt']!;
    final brazil = parse(WiktionaryLessons(source, 'pt-br'), entries, header);
    expect(brazil.lesson.targetLanguage, 'pt-BR');
    final plain = parse(WiktionaryLessons(source, 'pt'), entries, header);
    expect(
      brazil.lesson.vocabularies.first.id,
      isNot(plain.lesson.vocabularies.first.id),
    );
  });

  test('a sentence whose word isn\'t found goes in the notes', () {
    final (header, entries) = readWiktionary([
      wordEntry('es', 'fijar', 'verb', [
        {
          'glosses': ['to pin'],
          'examples': [wordExample('tweet fijado', 'pinned tweet')],
        },
      ]),
    ], WiktionaryWordsJson('es'));
    final read = parse(
      WiktionaryLessons(WiktionaryLanguage.others['es']!, 'es'),
      entries,
      header,
    );
    expect(read.sentences, isEmpty);
    final notes = read.lesson.vocabularies.single.notes;
    expect(
      notes,
      contains('example: tweet fijado\nexample meaning: pinned tweet\n'),
    );
    expect(
      NoteFormats.expand(notes),
      endsWith('\n\ntweet fijado — pinned tweet'),
    );
    // So the tag doesn't promise one.
    expect(entries.single.senses.single.tags, ['partOfSpeech:verb']);
  });

  test('an example has the meaning in bold in its translation too', () {
    final (header, entries) = readWiktionary([
      wordEntry('es', 'perro', 'noun', [
        {
          'glosses': ['dog'],
          'examples': [wordExample('El perro ladra.', 'The dog barks.')],
        },
      ]),
    ], WiktionaryWordsJson('es'));
    final read = parse(
      WiktionaryLessons(WiktionaryLanguage.others['es']!, 'es'),
      entries,
      header,
    );
    final word = read.lesson.vocabularies.single;
    final sentence = read.sentences.single;
    expect(sentence.translationText, 'The dog barks.');
    expect(word.targetTextFor(sentence), 'El **perro** ladra.');
    expect(word.translationTextFor(sentence), 'The **dog** barks.');
  });

  test('a verb\'s meaning is in bold in another form too', () {
    final (header, entries) = readWiktionary([
      wordEntry('es', 'correr', 'verb', [
        {
          'glosses': ['run'],
          'examples': [wordExample('Ella quiere correr.', 'She ran home.')],
        },
      ]),
    ], WiktionaryWordsJson('es'));
    final read = parse(
      WiktionaryLessons(WiktionaryLanguage.others['es']!, 'es'),
      entries,
      header,
    );
    expect(
      read.lesson.vocabularies.single.translationTextFor(read.sentences.single),
      'She **ran** home.',
    );
  });

  test('Russian words show their stress as the reading', () {
    final (header, entries) = readWiktionary([
      wordEntry(
        'ru',
        'собака',
        'noun',
        [
          {
            'glosses': ['dog'],
          },
        ],
        forms: [
          {
            'form': 'соба́ка',
            'tags': ['canonical'],
          },
        ],
      ),
    ], WiktionaryWordsJson('ru'));
    final word = parse(
      WiktionaryLessons(WiktionaryLanguage.others['ru']!, 'ru'),
      entries,
      header,
    ).lesson.vocabularies.single;
    expect(word.targetWord, 'собака');
    expect(word.reading, 'соба́ка');
  });

  test('leaves out words saved before', () {
    final (header, entries) = wordsSample('fr');
    final lessons = WiktionaryLessons(WiktionaryLanguage.others['fr']!, 'fr');
    List<String> left(List<VocabGroup> saved) => [
      for (final (entry, _) in lessons.newWords(
        entries.take(2).toList(),
        codes: {'partOfSpeech:verb', 'partOfSpeech:noun'},
        tags: header.tags,
        saved: saved,
        limit: 10,
      ))
        entry.word,
    ];
    expect(left(const []), ['xgo', 'xfood0']);
    expect(left([lessons.group(entries.first, entries.first.senses.first)]), [
      'xfood0',
    ]);
  });
}

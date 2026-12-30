import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/word_sound.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_language.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_lessons.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_words_json.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

import '../support/wiktionary_sample.dart';
import '../support/wiktionary_words_sample.dart';

void main() {
  String? sound(String notes) => WordSound.of(
    VocabItem(id: 'x', targetWord: 'x', translation: '', pos: '', notes: notes),
  );

  test('is the line of the notes that says it in IPA', () {
    expect(sound('maison f\n\nIPA: /mɛ.zɔ̃/\n\nmore'), '/mɛ.zɔ̃/');
    expect(sound('ipa: [sɐˈbakə] '), '[sɐˈbakə]');
    expect(sound('```wiktionary x\nipa: /mɛ.zɔ̃/\n```'), '/mɛ.zɔ̃/');
    expect(sound('IPA: /fis/\n\nIPA: /fil/\n\nIPA: /fis/'), '/fis/, /fil/');
  });

  test('is nothing else in the notes', () {
    for (final notes in [
      '',
      'IPA: maison',
      'IPA: /a/ or /b/',
      'The IPA: /a/',
      '/a/',
      'IPA:\n/a/ b',
    ]) {
      expect(sound(notes), isNull, reason: notes);
    }
  });

  test('a word of a lesson made from Wiktionary has it', () {
    final (header, entries) = readWiktionary([
      wordEntry(
        'fr',
        'maison',
        'noun',
        [
          {
            'glosses': ['house'],
          },
        ],
        sounds: [
          {'ipa': '/mɛ.zɔ̃/'},
        ],
      ),
    ], WiktionaryWordsJson('fr'));
    final lesson = WiktionaryLessons(WiktionaryLanguage.others['fr']!, 'fr')
        .write(
          [(entries.single, entries.single.senses.single)],
          path: const ['test'],
          first: 1,
          perLesson: 50,
          tags: header.tags,
        )
        .single;
    final word = YamlParserService.parseLessonYaml(lesson.contents)
        .lesson
        .vocabularies
        .single;
    expect(word.notes, contains('\nipa: /mɛ.zɔ̃/\n'));
    expect(WordSound.of(word), '/mɛ.zɔ̃/');
  });
}

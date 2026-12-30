import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/noun_gender.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_language.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_lessons.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_words_json.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

import '../support/wiktionary_sample.dart';
import '../support/wiktionary_words_sample.dart';

void main() {
  String? gender(
    String word,
    String notes, {
    String pos = 'nouns',
    String reading = '',
  }) => NounGender.of(
    VocabItem(
      id: word,
      targetWord: word,
      translation: '',
      pos: pos,
      notes: notes,
      reading: reading,
    ),
  );

  // Lines as they are in the app's dictionaries.
  for (final (word, line, expected) in [
    ('maison', 'maison f (plural maisons)', 'f'),
    ('eau', 'eau f', 'f'),
    ('livre', 'livre m (plural livres)', 'm'),
    ('machiniste', 'machiniste m or f by sense (plural machinistes)', 'm or f'),
    ('légume', 'légume m or (Louisiana) f (plural légumes)', 'm or f'),
    ('disquete', 'disquete (Brazil) m or (Portugal) f (plural x)', 'm or f'),
    ('négraille', 'négraille f m or f by sense (countable)', 'f or m'),
    ('beaux-parents', 'beaux-parents m pl (plural only)', 'm pl'),
    ('génitoires', 'génitoires m pl or f pl (plural only)', 'm or f pl'),
    ('ouros', 'ouros m or m pl (sometimes plural only)', 'm'),
    ('Haus', 'Haus n (strong, genitive Hauses, plural Häuser, …)', 'n'),
    ('Kader', 'Kader n or m (strong, genitive (x) y, …', 'n or m'),
    ('chat noir', 'chat noir m (plural chats noirs)', 'm'),
    // No gender, or not known.
    ('Sommerferien', 'Sommerferien pl (plural only)', null),
    ('hyraceum', 'hyraceum ? (?)', null),
    ('OVNI', 'OVNI or O.V.N.I.', null),
    // About another word, or a sentence.
    ('mai', 'maison f (plural maisons)', null),
    ('maison', 'une maison f', null),
    ('maison', 'maison f is a common word', null),
    ('maison', '', null),
  ]) {
    test('$line: $expected', () => expect(gender(word, line), expected));
  }

  test('the line is found among others', () {
    expect(gender('eau', 'Source: noun\n\n eau f (plural eaux) \n\nx'), 'f');
  });

  test('the line is found in a dictionary\'s block', () {
    expect(
      gender('eau', '```wiktionary eau\ngrammar: eau f (plural eaux)\n```'),
      'f',
    );
  });

  test('a word merged from two genders has both', () {
    expect(gender('livre', 'livre m (plural livres)\n\nlivre f'), 'm or f');
  });

  test('a Russian noun is found by its stress, without its animacy', () {
    expect(
      gender('собака', 'соба́ка f anim (genitive соба́ки)', reading: 'соба́ка'),
      'f',
    );
  });

  test('a verb or adjective has none', () {
    expect(gender('grande', 'grande m or f', pos: 'adjectives'), isNull);
  });

  test('it is said in words', () {
    expect(NounGender.spoken('m or f pl'), 'masculine or feminine plural');
    expect(NounGender.spoken('n'), 'neuter');
  });

  test('a word of a lesson made from Wiktionary has its gender', () {
    final (header, entries) = readWiktionary([
      wordEntry('fr', 'maison', 'noun', [
        {
          'glosses': ['house'],
        },
      ], headword: 'maison f (plural maisons)'),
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
    expect(word.notes, contains('\ngrammar: maison f (plural maisons)\n'));
    expect(NounGender.of(word), 'f');
  });
}

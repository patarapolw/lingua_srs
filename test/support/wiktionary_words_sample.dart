import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_data.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_words_json.dart';

import 'wiktionary_sample.dart';

/// An entry laid out as Kaikki's files of languages with an alphabet.
Map<String, Object?> wordEntry(
  String code,
  String word,
  String pos,
  List<Map<String, Object?>> senses, {
  String? headword,
  List<Object?> forms = const [],
  List<Object?> sounds = const [],
}) => {
  'word': word,
  'lang_code': code,
  'pos': pos,
  'head_templates': [
    {'expansion': headword ?? word},
  ],
  'forms': forms,
  'sounds': sounds,
  'senses': senses,
};

/// A sentence with what Wiktionary emphasizes at [bold].
Map<String, Object?> wordExample(
  String text,
  String english, [
  List<List<int>>? bold,
  String type = 'example',
]) => {
  'type': type,
  'text': text,
  'translation': english,
  'bold_text_offsets': ?bold,
};

/// A few words of the language [code], enough of them foods for the subject
/// to be a tag, and one with an example whose word is conjugated.
(WiktionaryHeader, List<WiktionaryEntry>) wordsSample(String code) {
  final letter = code == 'ru' ? 'ж' : 'x';
  return readWiktionary([
    wordEntry(code, '${letter}go', 'verb', [
      {
        'raw_glosses': ['(colloquial) to go [with to ‘somewhere’]'],
        'glosses': ['to go'],
        'tags': ['colloquial'],
        'examples': [
          wordExample('$letter went home.', 'He went home.', [
            [2, 6],
          ]),
        ],
      },
    ], headword: '${letter}go (past went)'),
    for (var number = 0; number < 20; number++)
      wordEntry(code, '${letter}food$number', 'noun', [
        {
          'glosses': ['food $number'],
          'categories': [
            {'name': 'Foods', 'orig': '$code:Foods', 'langcode': code},
          ],
        },
      ]),
  ], WiktionaryWordsJson(code));
}

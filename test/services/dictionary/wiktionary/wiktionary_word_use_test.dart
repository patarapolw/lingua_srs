import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_data.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_index.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_word_use.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_words_json.dart';

import '../../../support/wiktionary_sample.dart';
import '../../../support/wiktionary_words_sample.dart';

void main() {
  /// [words] in the order [use] gives them, none with an example but those
  /// of [examples].
  List<String> order(
    WiktionaryWordUse use,
    List<String> words, {
    Set<String> examples = const {},
  }) => use.inOrder(words, wordOf: (w) => w, hasExample: examples.contains);

  test('a word used more goes first, in any of its forms', () {
    final use = WiktionaryWordUse()
      ..addText('Les maisons sont grandes. Une maison, un toit.')
      ..addWord('grive')
      ..addWord('toit')
      ..addWord('maison', forms: ['maisons']);
    expect(order(use, ['grive', 'toit', 'maison']), [
      'maison',
      'toit',
      'grive',
    ]);
  });

  test('a form of several words counts for each in part', () {
    final use = WiktionaryWordUse()
      ..addText('je suis, je suis, je suis, un toit, un toit')
      ..addWord('suivre', forms: ['suis'])
      ..addWord('être', forms: ['suis'])
      ..addWord('toit');
    expect(order(use, ['suivre', 'être', 'toit']), ['toit', 'suivre', 'être']);
  });

  test('more words made from it, and an example, move a word up', () {
    final use = WiktionaryWordUse()
      ..addText('eau')
      ..addWord('a')
      ..addWord('b', derived: 3)
      ..addWord('c')
      ..addWord('eau', derived: 50);
    expect(order(use, ['a', 'b', 'c', 'eau']), ['eau', 'b', 'a', 'c']);
    expect(order(use, ['a', 'b', 'c', 'eau'], examples: {'c'}), [
      'eau',
      'c',
      'b',
      'a',
    ]);
  });

  test('a word in parts is found whole', () {
    final use = WiktionaryWordUse()
      ..addText("Aujourd'hui, il y a du monde. Il y a de l'eau.")
      ..addWord('hui')
      ..addWord('demain')
      ..addWord('aujourd’hui')
      ..addWord('il y a');
    expect(order(use, ['demain', 'aujourd’hui', 'il y a']), [
      'il y a',
      'aujourd’hui',
      'demain',
    ]);
  });

  test('digits and abbreviations are not taken for the letters in them', () {
    final use = WiktionaryWordUse()
      ..addText('Il va à Paris, à pied, à midi. Un toit.')
      ..addWord('5 à 7')
      ..addWord('5ª')
      ..addWord('à.')
      ..addWord('/à')
      ..addWord('toit');
    expect(order(use, ['5 à 7', '5ª', 'à.', '/à', 'toit']).first, 'toit');
  });

  test('a capital counts as one, but at the start of a sentence', () {
    final use = WiktionaryWordUse()
      ..addText('Pomme ! « Pomme. » La CE et la CE.')
      ..addWord('Pomme')
      ..addWord('ce')
      ..addWord('CE')
      ..addWord('pomme');
    expect(order(use, ['Pomme', 'ce', 'CE', 'pomme']).take(2), ['CE', 'pomme']);

    final german = WiktionaryWordUse(nounsAreCapitalized: true)
      ..addText('Essen ist gut.')
      ..addWord('essen')
      ..addWord('Essen');
    expect(order(german, ['essen', 'Essen']), ['Essen', 'essen']);
  });

  test('the file has the common words first, whatever has an example', () {
    Map<String, Object?> glossed(String gloss, [List<Object?>? examples]) => {
      'glosses': [gloss],
      'examples': ?examples,
    };
    final (header, entries) = readWiktionary([
      wordEntry('fr', 'grive', 'noun', [
        glossed('thrush', [wordExample('une grive', 'a thrush')]),
      ]),
      // Quotations and the sentences of names count too, but aren't shown.
      wordEntry('fr', 'Paris', 'name', [
        glossed('Paris', [
          for (var i = 0; i < 10; i++)
            wordExample('des maisons', 'houses', null, 'quotation'),
        ]),
      ]),
      wordEntry('fr', 'perlimpinpin', 'noun', [glossed('hocus-pocus')]),
      wordEntry(
        'fr',
        'maison',
        'noun',
        [glossed('house')],
        forms: [
          {
            'form': 'maisons',
            'tags': ['plural'],
          },
          // Not a form: it would share the uses of that word.
          {
            'form': 'grive',
            'tags': ['auxiliary'],
          },
        ],
      ),
    ], WiktionaryWordsJson('fr'));
    expect(
      [for (final entry in entries) entry.word],
      ['maison', 'grive', 'perlimpinpin'],
    );
    expect({for (final entry in entries) entry.rank}, {WiktionaryRank.others});
    // And so do the lessons made of a tag.
    final builder = WiktionaryIndexBuilder();
    WiktionaryFormat.encode(header, entries).forEach(builder.add);
    expect(builder.build().matching({'partOfSpeech:noun'}), [0, 1, 2]);
  });
}

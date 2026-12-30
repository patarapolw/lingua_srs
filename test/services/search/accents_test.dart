import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/english/english_text_search.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/models/vocab_merge_record.dart';
import 'package:lingua_srs/services/search/accents.dart';
import 'package:lingua_srs/services/search/text_search.dart';
import 'package:lingua_srs/services/search/vocab_pool_search.dart';

VocabGroup _word(String word, String meaning) => VocabGroup(
  id: word,
  entry: VocabItem(id: word, targetWord: word, translation: meaning, pos: ''),
  reviews: 0,
  language: 'fr',
);

void main() {
  test('only Latin letters lose their accents', () {
    for (final (text, folded) in [
      ('École, garçon, Noël', 'Ecole, garcon, Noel'),
      ('cœur Straße Łódź', 'coeur Strasse Lodz'),
      ('cafe\u0301', 'cafe'),
      ('người Việt', 'nguoi Viet'),
      // Another letter without its mark, or in pieces.
      ('がぎ か\u3099', 'がぎ か\u3099'),
      ('한국어 й', '한국어 й'),
      ('3 × 4 ÷ 2', '3 × 4 ÷ 2'),
    ]) {
      expect(Accents.fold(text), folded);
    }
  });

  test('an accent left out is ignored, and a typed one counts', () {
    expect(Accents.contains('Une École', 'ecole'), isTrue);
    expect(Accents.contains('Une École', 'école'), isTrue);
    expect(Accents.contains('le péché', 'pêche'), isFalse);
    expect(Accents.contains('sur', 'sûr'), isFalse);
  });

  test('words keep their accented letters', () {
    expect(TextSearch.words("l'été à l'école"), [
      'l',
      'été',
      'à',
      'l',
      'école',
    ]);
    expect(TextSearch.words('это дом, дом'), ['это', 'дом', 'дом']);
  });

  test('sentences are found by several words, with or without accents', () {
    bool found(String query) => TextSearch.matches(
      query: query,
      targetText: "L'été, l'école est fermée.",
      translationText: 'In summer the school is closed.',
    );
    expect(found('école été'), isTrue);
    expect(found('ecole ete'), isTrue);
    expect(found('fermee ecole'), isTrue);
    // Were cut to "t" and "cole", which are in other words.
    expect(found('école hiver'), isFalse);
    expect(found('étà école'), isFalse);
  });

  test('a word is found in the Vocab Pool without its accents', () {
    final words = [_word('école', 'school'), _word('colle', 'glue')];
    List<String> ids(String query) => [
      for (final group in VocabPoolSearch.search(query, words)) group.id,
    ];
    expect(ids('ecole'), ['école']);
    expect(ids('école'), ['école']);
  });

  test('a meaning is found by a word with an accent', () {
    expect(EnglishTextSearch.score('cafe', translation: 'café'), 100);
    expect(EnglishTextSearch.score('été', translation: "don't"), 0);
  });
}

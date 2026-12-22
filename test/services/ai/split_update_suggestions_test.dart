import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/vocab_split_record.dart';
import 'package:lingua_srs/services/ai/split_update_suggestions.dart';

const SplitWord _karai = (
  sense: SplitSense(
    word: '辛い',
    meaning: 'spicy; painful',
    reading: 'からい / つらい',
    forms: {'variants': '鹹い / 辛い'},
  ),
  pos: 'adjectives',
  tts: '',
  hint: '',
);
const SplitWord _tsurai = (
  sense: SplitSense(word: '辛い', meaning: 'painful', reading: 'つらい'),
  pos: 'adjectives',
  tts: '',
  hint: '',
);

SplitUpdateSuggestion _parse(
  String reply, {
  SplitWord original = _karai,
  SplitWord newWord = _tsurai,
  List<String> ids = const ['curry', 'work'],
}) => SplitUpdateSuggestions.parse(
  reply,
  original: original,
  newWord: newWord,
  exampleIds: ids,
);

void main() {
  test('gives the AI both words and the numbered examples', () {
    final messages = SplitUpdateSuggestions.messages(
      targetLanguage: 'ja',
      meaningLanguage: 'th',
      original: _karai,
      newWord: _tsurai,
      examples: ['このカレーは**辛い**。', '仕事が**辛い**。'],
    );
    expect(messages.map((m) => m.role), ['system', 'user']);
    final system = messages.first.content;
    expect(system, contains('"examples_of_new_word_only"'));
    // The meaning and the hints are in the learner's language.
    expect(system, contains('whose language is th'));
    expect(system, contains('1 to 3 words in th'));
    final user = messages.last.content;
    expect(user, contains('"meaning":"spicy; painful"'));
    expect(user, contains('"reading":"つらい"'));
    expect(user, contains('"variants":"鹹い / 辛い"'));
    expect(user, contains('2. 仕事が**辛い**。'));
  });

  test('asks for both hints when the words are written alike, else for '
      'none', () {
    String system(SplitWord newWord) => SplitUpdateSuggestions.messages(
      targetLanguage: 'ja',
      meaningLanguage: 'en',
      original: _karai,
      newWord: newWord,
      examples: const [],
    ).first.content;
    expect(system(_tsurai), contains('always give both'));
    expect(system(_tsurai), contains('"new_word_hint"'));
    const SplitWord kana = (
      sense: SplitSense(word: 'つらい', meaning: 'painful'),
      pos: '',
      tts: '',
      hint: '',
    );
    expect(system(kana), isNot(contains('hint')));
  });

  test('reads every field, and which examples are of the new word', () {
    final suggestion = _parse(
      '{"meaning": " spicy ", "reading": "からい", '
      '"forms": {"variants": "鹹い", "kanji": "made up"}, "tts": "からい", '
      '"hint": "\\"taste\\"", "new_word_hint": "feeling", '
      '"examples_of_new_word_only": [2, 9]}',
    );
    expect(suggestion.meaning, 'spicy');
    expect(suggestion.reading, 'からい');
    // Only the forms the original has.
    expect(suggestion.forms, {'variants': '鹹い'});
    expect(suggestion.tts, 'からい');
    expect(suggestion.hint, 'taste');
    expect(suggestion.newWordHint, 'feeling');
    expect(suggestion.examples, {'curry': false, 'work': true});
  });

  test('fields left out, blank or not text stay as they are', () {
    final suggestion = _parse('{"meaning": " ", "reading": 3, "hint": ""}');
    expect(suggestion.meaning, isNull);
    expect(suggestion.reading, isNull);
    expect(suggestion.forms, isEmpty);
    expect(suggestion.tts, isNull);
    expect(suggestion.hint, isNull);
    // No list: the ticks stay.
    expect(suggestion.examples, isEmpty);
  });

  test('no reading for a word without one, when the new word has one', () {
    const SplitWord lift = (
      sense: SplitSense(word: '들다', meaning: 'to lift'),
      pos: '',
      tts: '',
      hint: '',
    );
    const SplitWord enter = (
      sense: SplitSense(word: '들다', meaning: 'to enter', reading: 'deulda'),
      pos: '',
      tts: '',
      hint: '',
    );
    final suggestion = _parse(
      '{"reading": "deulda", "hint": "with hands"}',
      original: lift,
      newWord: enter,
    );
    expect(suggestion.reading, isNull);
    expect(suggestion.hint, 'with hands');
  });

  test('no reading for words without one, no hints for words written '
      'differently', () {
    const SplitWord pear = (
      sense: SplitSense(word: '배', meaning: 'pear; boat'),
      pos: '',
      tts: '',
      hint: '',
    );
    const SplitWord boat = (
      sense: SplitSense(word: '배편', meaning: 'boat'),
      pos: '',
      tts: '',
      hint: '',
    );
    final suggestion = _parse(
      '{"reading": "bae", "hint": "fruit", "new_word_hint": "vehicle"}',
      original: pear,
      newWord: boat,
    );
    expect(suggestion.reading, isNull);
    expect(suggestion.hint, isNull);
    expect(suggestion.newWordHint, isNull);
  });

  test('says nothing of examples past those sent', () {
    final ids = [for (var i = 1; i <= 25; i++) 's$i'];
    final suggestion = _parse(
      '{"examples_of_new_word_only": [20, 21]}',
      ids: ids,
    );
    expect(suggestion.examples, hasLength(20));
    expect(suggestion.examples['s20'], isTrue);
    expect(suggestion.examples.containsKey('s21'), isFalse);
  });

  test('a reply that is not an object is an error', () {
    expect(() => _parse('[1]'), throwsFormatException);
  });
}

/// Reads the words of English Wiktionary in a language written with an
/// alphabet (`WiktionaryLanguage.others`), as Kaikki has them
/// (https://kaikki.org/dictionary/). Plain Dart, for
/// `tool/wiktionary/build.dart`.
library;

import 'dart:convert';
import 'dart:math';

import 'wiktionary_data.dart';
import 'wiktionary_reader.dart';
import 'wiktionary_word_use.dart';

/// The same for every such language: [code] only says which it is.
class WiktionaryWordsJson extends WiktionaryReader {
  final String code;

  WiktionaryWordsJson(this.code)
    : _letter = RegExp(
        code == 'ru' ? r'\p{Script=Cyrillic}' : r'\p{Script=Latin}',
        unicode: true,
      );

  /// A letter the language is written in: Vietnamese entries in Chinese
  /// characters, and French ones in Braille, are left out.
  final RegExp _letter;

  /// How much each word is used, for the order of the file.
  late final _use = WiktionaryWordUse(nounsAreCapitalized: code == 'de');

  @override
  bool get examplesFirst => false;

  /// The words a learner is likely to need first, first.
  @override
  Iterable<KaikkiWord> inOrder(Iterable<KaikkiWord> words) => _use.inOrder(
    words,
    wordOf: (word) => word.word,
    hasExample: (word) => word.senses.any((sense) => sense.hasExample),
  );

  /// Names, parts of words, letters and symbols have none, and are left out.
  @override
  Map<String, String> get partsOfSpeech => _partsOfSpeech;

  static const _partsOfSpeech = {
    'noun': 'noun',
    'verb': 'verb',
    'adj': 'adjective',
    'adv': 'adverb',
    'phrase': 'phrase',
    'prep_phrase': 'prepositional phrase',
    'proverb': 'proverb',
    'intj': 'interjection',
    'pron': 'pronoun',
    'conj': 'conjunction',
    'classifier': 'measure word',
    'num': 'numeral',
    'prep': 'preposition',
    'postp': 'postposition',
    'particle': 'particle',
    'det': 'determiner',
    'article': 'article',
    'contraction': 'contraction',
  };

  /// What Wiktextract has among a word's forms that isn't one: how its table
  /// is named, and the verb its compound tenses are made with (`haben`).
  static const _notForms = {
    'table-tags',
    'inflection-template',
    'class',
    'auxiliary',
  };

  /// Names Wiktextract has for a few words, read as one above.
  static const _sameAs = {
    'adv_phrase': 'adv',
    'counter': 'classifier',
    'circumpos': 'prep',
  };

  @override
  void add(String line) {
    // Most lines are inflected forms; skipping them before reading the JSON
    // makes the tool several times as fast.
    if (!line.contains('"glosses"') ||
        '"form-of"'.allMatches(line).length >=
            '"glosses"'.allMatches(line).length) {
      return;
    }
    final json = (jsonDecode(line) as Map).cast<String, Object?>();
    final word = json['word'];
    final pos = _sameAs[json['pos']] ?? '${json['pos']}';
    if (json['lang_code'] != code || word is! String) return;
    // Those of a name are sentences too.
    for (final sense in WiktionaryReader.maps(json['senses'])) {
      for (final example in WiktionaryReader.maps(sense['examples'])) {
        _use.addText(_unstressed('${example['text'] ?? ''}'));
      }
    }
    if (!_partsOfSpeech.containsKey(pos) ||
        !_letter.hasMatch(word) ||
        // Part of a word (Italian -ne), or one with letters starred out.
        word.startsWith('-') ||
        word.contains('*') ||
        // A capital alone is an abbreviation or a letter's name.
        (word.length == 1 && word != word.toLowerCase())) {
      return;
    }
    final entryNames = WiktionaryReader.categories(json);
    final grammar = _grammar(json, word);
    final sound = _sound(json);
    final read = [
      for (final sense in WiktionaryReader.maps(json['senses']))
        ?_sense(sense, word: word, pos: pos, grammar: grammar, sound: sound),
    ];
    if (read.isEmpty) return;
    _use.addWord(
      word,
      forms: [
        for (final form in WiktionaryReader.maps(json['forms']))
          if (!WiktionaryReader.strings(form['tags']).any(_notForms.contains))
            _unstressed('${form['form']}'),
      ],
      derived: [
        json,
        ...WiktionaryReader.maps(json['senses']),
      ].fold(0, (sum, m) => sum + WiktionaryReader.maps(m['derived']).length),
    );
    final reading = _stressed(json, word);
    final entry = words[(word, reading)] ??= KaikkiWord(word, reading);
    for (final sense in read) {
      entry.senses.add(sense);
      // The raw data has a word's categories on the entry instead.
      sense.subjects.addAll(WiktionaryReader.subjects(entryNames, code));
    }
  }

  KaikkiSense? _sense(
    Map<String, Object?> json, {
    required String word,
    required String pos,
    required String grammar,
    required String sound,
  }) {
    final glosses = WiktionaryReader.strings(json['glosses']);
    final tags = WiktionaryReader.strings(json['tags']).toSet();
    if (glosses.isEmpty || tags.contains('form-of')) return null;
    if (tags.contains('alt-of') && !tags.contains('abbreviation')) return null;
    // Points to the phrase a form is in, or names a letter.
    if (glosses.any((gloss) => gloss.startsWith('only used in ')) ||
        _inflected.hasMatch(glosses.last) ||
        (word.length == 1 &&
            (tags.contains('abbreviation') ||
                _letterName.hasMatch(glosses.last)))) {
      return null;
    }
    final labelled = WiktionaryReader.labelledGloss(json);
    return KaikkiSense(
      pos: pos,
      gloss: glosses.last,
      context: glosses.take(glosses.length - 1).join(': '),
      grammar: grammar,
      labelled: labelled,
      sound: sound,
      tags: tags,
      subjects: WiktionaryReader.subjects(
        WiktionaryReader.categories(json),
        code,
      ),
      examples: _examples(json, word),
    );
  }

  /// An inflected form that isn't tagged as one, thousands of them in
  /// Portuguese and Italian: `third-person plural preterite/pluperfect
  /// indicative of arrumar`, `compound of limitando, the gerund of limitare,
  /// with lo`. A `feminine equivalent of Besteller` is a word of its own.
  static final _inflected = RegExp(
    r'^(?!feminine equivalent)(?:(?:first|second|third)-person|plural|'
    r'singular|feminine|masculine|genitive|dative|accusative|nominative|'
    r'past|present|imperative|inflection|short past)\b[^,;:()]*\bof '
    r'[^,;:]+$'
    r'|^compound of .*\bwith \S+$'
    r'|\b(?:singular|plural) combined of ',
  );

  /// The languages whose words are given how they sound, with Wiktionary's
  /// labels for the standard kind, which it only names beside others
  /// (*France* beside *Quebec*). Spanish, Portuguese and Vietnamese aren't
  /// here: they have more than one standard, and a lesson doesn't say which.
  static const _standardSound = {
    'fr': {'France', 'Europe', 'Paris', 'standard'},
    'de': {'Germany', 'standard'},
    'it': {'standard'},
    'ru': {'standard'},
  };

  /// Labels that go with a standard one: `Belgium, France`.
  static const _besideStandard = {'Belgium', 'Switzerland'};

  /// How the word sounds: the first that Wiktionary gives without a label,
  /// or with that of the standard kind. Not one of another region or kind of
  /// speech (*Quebec*, *informal*), or of part of the word (`[zy.no-]`).
  /// Empty when there is none.
  String _sound(Map<String, Object?> json) {
    final standard = _standardSound[code];
    if (standard == null) return '';
    bool isStandard(List<String> labels) =>
        labels.isEmpty ||
        labels.any(standard.contains) &&
            labels.every(
              (l) => standard.contains(l) || _besideStandard.contains(l),
            );
    for (final sound in WiktionaryReader.maps(json['sounds'])) {
      final ipa = sound['ipa'];
      if (ipa is String &&
          _ipa.hasMatch(ipa) &&
          isStandard(WiktionaryReader.strings(sound['tags'])) &&
          sound['note'] == null) {
        return ipa;
      }
    }
    return '';
  }

  /// In slashes or brackets, with no hyphen at either end.
  static final _ipa = RegExp(
    r'^(?:/(?!-)[^/]*[^/-]/|\[(?!-)[^\[\]]*[^\[\]-]\])$',
  );

  static final _letterName = RegExp(r'\bletters?\b');

  /// The most characters of a headword's forms that are kept: German's
  /// diminutives can go on for lines.
  static const _grammarLength = 160;

  /// The headword's line, when it says more than the word: `maison f (plural
  /// maisons)`.
  /// Vietnamese has the word in old characters there, and its classifiers
  /// apart.
  String _grammar(Map<String, Object?> json, String word) {
    if (code == 'vi') {
      final classifiers = {
        for (final form in WiktionaryReader.maps(json['forms']))
          if (WiktionaryReader.strings(form['tags']).contains('classifier'))
            '${form['form']}',
      };
      return classifiers.isEmpty ? '' : 'Classifier: ${classifiers.join(', ')}';
    }
    final line =
        '${WiktionaryReader.maps(json['head_templates']).firstOrNull?['expansion'] ?? ''}'
            // Russian has a romanization, which its learners don't need.
            .replaceFirst(RegExp(r' • \([^)]*\)'), '')
            // An asterisk marks a form as irregular.
            .replaceAll('*', '')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
    // Nothing but the word, and perhaps its stress, which the reading has.
    if (_unstressed(line) == word) return '';
    return _cut(line, max(_grammarLength, word.length + 40));
  }

  static String _cut(String text, int length) {
    if (text.length <= length) return text;
    final end = text.lastIndexOf(', ', length);
    final cut = text.substring(0, end < 0 ? length : end);
    final open = '('.allMatches(cut).length - ')'.allMatches(cut).length;
    return '$cut, …${')' * max(0, open)}';
  }

  /// The marks for the stress on a vowel, which Russian is written without:
  /// only dictionaries and books for learners have them.
  static final _stress = RegExp('[\u0300\u0301]');

  String _unstressed(String text) =>
      code == 'ru' ? text.replaceAll(_stress, '') : text;

  /// A Russian word with its stress marked, which tells за́мок (castle) from
  /// замо́к (lock); empty for a word without a mark, and other languages.
  String _stressed(Map<String, Object?> json, String word) {
    if (code != 'ru') return '';
    return WiktionaryReader.maps(json['forms'])
        .where(
          (form) =>
              WiktionaryReader.strings(form['tags']).contains('canonical'),
        )
        .map((form) => '${form['form']}')
        .firstWhere(
          (form) => form != word && _unstressed(form) == word,
          orElse: () => '',
        );
  }

  /// Those with the word marked first, as only those are examples in a
  /// lesson.
  List<WiktionaryExample> _examples(Map<String, Object?> json, String word) {
    final found = <WiktionaryExample>[];
    for (final example in WiktionaryReader.maps(json['examples'])) {
      final english = example['translation'] ?? example['english'];
      final text = '${example['text'] ?? ''}';
      if (example['type'] != 'example' ||
          english is! String ||
          !_letter.hasMatch(text) ||
          // Vietnamese in old characters, or text with marks of its own.
          _unusable.hasMatch(text)) {
        continue;
      }
      final marked = WiktionaryReader.mark(
        text,
        _places(example, text, word),
      ).replaceAll(_spaces, ' ').trim();
      final stressed = marked.replaceAll('**', '');
      found.add(
        WiktionaryExample(
          text: _unstressed(marked),
          simplified: '',
          reading: _unstressed(stressed) == stressed ? '' : stressed,
          english: english.replaceAll(_spaces, ' ').trim(),
        ),
      );
    }
    bool isMarked(WiktionaryExample example) => example.text.contains('**');
    return [
      ...found.where(isMarked),
      ...found.where((example) => !isMarked(example)),
    ].take(WiktionaryReader.maxExamples).toList();
  }

  static final _spaces = RegExp(r'\s+');
  static final _unusable = RegExp(r'[*_]|\p{Script=Han}', unicode: true);
  static final _wordCharacter = RegExp(r'[\p{L}\p{M}\p{N}]', unicode: true);

  /// Where [word] is in [text], by Wiktionary's emphasis, as conjugated and
  /// split forms can't be found by the word.
  ///
  /// Wiktextract finds what is emphasized everywhere in the text, also
  /// inside other words (`in` in `sind in`), so a place inside a word counts
  /// only when there is no other (`Heliumballon`). When the word stands in
  /// the sentence as it is written, and what is emphasized isn't it, or is
  /// past the sentence's end, that is its place.
  List<(int, int)> _places(
    Map<String, Object?> example,
    String text,
    String word,
  ) {
    final runes = [for (final rune in text.runes) String.fromCharCode(rune)];
    bool isWord(int at) => _wordCharacter.hasMatch(runes[at]);
    bool isWhole((int, int) place) {
      final (start, end) = place;
      return (start == 0 || !isWord(start - 1) || !isWord(start)) &&
          (end == runes.length || !isWord(end) || !isWord(end - 1));
    }

    final emphasized = [
      for (var (start, end) in WiktionaryReader.emphasis(example, runes.length))
        () {
          while (start < end && runes[start].trim().isEmpty) {
            start++;
          }
          while (start < end && runes[end - 1].trim().isEmpty) {
            end--;
          }
          return (start, end);
        }(),
    ].where((place) => place.$1 < place.$2).toList();
    final whole = emphasized.where(isWhole).toList();
    final places = whole.isEmpty ? emphasized : whole;
    final written = _written(runes, word).where(isWhole).toList();
    final covered = places.any(
      (place) => written.any((at) => place.$1 <= at.$1 && place.$2 >= at.$2),
    );
    return (written.isEmpty || covered ? places : written)..sort((a, b) {
      final byStart = a.$1.compareTo(b.$1);
      return byStart != 0 ? byStart : b.$2.compareTo(a.$2);
    });
  }

  /// Everywhere [runes] has [word], whatever its case and stress marks.
  List<(int, int)> _written(List<String> runes, String word) {
    final wanted = [
      for (final rune in word.runes) String.fromCharCode(rune).toLowerCase(),
    ];
    bool skipped(int at) => code == 'ru' && _stress.hasMatch(runes[at]);
    return [
      for (var start = 0; start < runes.length; start++)
        ?() {
          var at = start;
          for (final character in wanted) {
            while (at > start && at < runes.length && skipped(at)) {
              at++;
            }
            if (at == runes.length || runes[at].toLowerCase() != character) {
              return null;
            }
            at++;
          }
          while (at < runes.length && skipped(at)) {
            at++;
          }
          return (start, at);
        }(),
    ];
  }
}

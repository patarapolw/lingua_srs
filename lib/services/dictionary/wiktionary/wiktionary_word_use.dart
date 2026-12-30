/// Guesses which words of a language are the common ones from Wiktionary
/// itself, which doesn't say. Plain Dart, for `tool/wiktionary/build.dart`.
library;

import 'dart:math';

/// Counts how often the sentences in Wiktionary use each word, and how many
/// words are made from it, to put the common words first: no list of common
/// words is needed.
///
/// Give it every sentence and word, then ask for the order.
class WiktionaryWordUse {
  /// Whether a capital letter in the middle of a sentence is part of the
  /// word, and one at its start may be, as in German.
  final bool nounsAreCapitalized;

  WiktionaryWordUse({this.nounsAreCapitalized = false});

  /// The most parts of a word that is looked for in the sentences: `il y a`
  /// has three.
  static const _mostParts = 3;

  /// How much the words made from a word count, beside how often it is used.
  static const _derivedWeight = 0.5;

  /// How much a word with an example gains: as one used four times as much.
  /// A card can ask for it in a sentence, but a common word still goes before
  /// a rare one.
  static const _exampleGain = 1.5;

  /// A part of a word. Digits are in it, or `5 à 7` would be every `à`.
  static final _parts = RegExp(r'[\p{L}\p{M}\p{N}]+', unicode: true);
  static final _sentenceEnd = RegExp(r'[.!?…:\n]');

  /// How often the sentences have each run of up to [_mostParts] words.
  final _uses = <String, int>{};

  /// The words each form is of, by [_key].
  final _wordsOf = <String, Set<String>>{};

  /// How many words are made from each word, by [_key].
  final _derived = <String, int>{};

  /// [word] as its parts are found in a sentence: `aujourd'hui` is
  /// `aujourd hui`. Empty when it can't be: it has more than [_mostParts], or
  /// is an abbreviation, whose letters are also words (Russian `в.`, French
  /// `s/`).
  static String _key(String word) {
    if (word.contains('.') || word.contains('/')) return '';
    final parts = [for (final part in _parts.allMatches(word)) part[0]!];
    return parts.length > _mostParts ? '' : parts.join(' ');
  }

  /// Counts the words of [text], a sentence.
  void addText(String text) {
    final parts = <String>[];
    var end = 0;
    for (final match in _parts.allMatches(text)) {
      final starts =
          end == 0 || text.substring(end, match.start).contains(_sentenceEnd);
      final part = match[0]!;
      parts.add(starts && !nounsAreCapitalized ? _uncapitalized(part) : part);
      end = match.end;
    }
    for (var from = 0; from < parts.length; from++) {
      var run = '';
      for (var at = from; at < min(from + _mostParts, parts.length); at++) {
        run = run.isEmpty ? parts[at] : '$run ${parts[at]}';
        _uses[run] = (_uses[run] ?? 0) + 1;
      }
    }
  }

  /// [word] without the capital a sentence starts with; an abbreviation in
  /// capitals keeps them.
  static String _uncapitalized(String word) {
    final lower = word.toLowerCase();
    return word.substring(1) == lower.substring(min(1, lower.length))
        ? lower
        : word;
  }

  /// Counts [word], an entry, with its inflected [forms] and the number of
  /// words [derived] from it. An entry read in several parts is given each.
  void addWord(
    String word, {
    Iterable<String> forms = const [],
    int derived = 0,
  }) {
    final key = _key(word);
    if (key.isEmpty) return;
    for (final form in {key, for (final form in forms) _key(form)}) {
      if (form.isNotEmpty) (_wordsOf[form] ??= {}).add(key);
    }
    _derived[key] = (_derived[key] ?? 0) + derived;
  }

  /// [words] with the common ones first, by how often they are used in any
  /// form, how many words are made from them, and whether they have an
  /// example ([hasExample]); as they were among equals. A form of several
  /// words, as French `suis` is, counts for each in part.
  List<T> inOrder<T>(
    Iterable<T> words, {
    required String Function(T word) wordOf,
    required bool Function(T word) hasExample,
  }) {
    final uses = <String, double>{};
    for (final MapEntry(key: form, value: count) in _uses.entries) {
      final of = _wordsOf[form];
      if (of == null) continue;
      for (final word in of) {
        uses[word] = (uses[word] ?? 0) + count / of.length;
      }
    }
    final scored =
        [
          for (final (place, word) in words.indexed)
            () {
              final key = _key(wordOf(word));
              final score =
                  log(1 + (uses[key] ?? 0)) +
                  _derivedWeight * log(1 + (_derived[key] ?? 0)) +
                  (hasExample(word) ? _exampleGain : 0);
              return (word: word, place: place, score: score);
            }(),
        ]..sort((a, b) {
          final byScore = b.score.compareTo(a.score);
          return byScore != 0 ? byScore : a.place.compareTo(b.place);
        });
    return [for (final (:word, place: _, score: _) in scored) word];
  }
}

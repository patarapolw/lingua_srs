/// How common each word probably is, from the sentences of the learner's own
/// lessons: a word that other words' sentences use often is generally more
/// common. Orders the words *Regroup words* finds equally ready
/// (`LessonRegroup`, #687), without a list of common words.
library;

import '../../languages/word_in_sentence.dart';
import 'word_readiness.dart';

/// A sentence of the lessons: its [text], and the ids of the words that have
/// it as theirs.
typedef OwnedSentence = ({String text, Set<String> words});

class WordUse {
  WordUse(Iterable<OwnedSentence> sentences) {
    for (final sentence in sentences) {
      _sentences.add(sentence.text);
      _owners.add(sentence.words);
      for (final word in sentence.words) {
        _own[word] = (_own[word] ?? 0) + 1;
      }
    }
  }

  /// How much a sentence of a word's own counts, beside one of another word.
  /// It says less, as a word has some whether or not it is common. But a
  /// common one often has more, and a Chinese word of one character has no
  /// other count: it isn't looked for in sentences.
  static const _ownWeight = 0.5;

  final _sentences = SentenceWords();

  /// The words of each sentence, in the order of [_sentences].
  final _owners = <Set<String>>[];

  /// How many sentences each word has.
  final _own = <String, int>{};

  /// How much the word [id] is used, which any of [ways] finds.
  double of(String id, Iterable<WordInSentence> ways) {
    final others = _sentences
        .find(ways)
        .where((at) => _owners[at].any((word) => word != id))
        .length;
    return others + _ownWeight * (_own[id] ?? 0);
  }
}

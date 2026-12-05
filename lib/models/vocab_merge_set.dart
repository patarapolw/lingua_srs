import 'vocab_merge_record.dart';

/// Words picked to become one vocabulary in a single merge, and which of
/// them keeps its SRS progress.
class VocabMergeSet {
  VocabMergeSet(List<VocabGroup> words) : words = List.unmodifiable(words) {
    if (this.words.length < 2) {
      throw ArgumentError.value(words, 'words', 'Needs two words or more.');
    }
  }

  /// In the order they were picked: on a tie, the first one wins.
  final List<VocabGroup> words;

  /// The words with reviews: only these are offered as the survivor.
  List<VocabGroup> get reviewed => [
    for (final word in words)
      if (word.reviews > 0) word,
  ];

  /// Whether someone has to pick the survivor: only when two or more words
  /// have progress to lose. Otherwise the one with reviews is kept, or the
  /// first word when none has any.
  bool get needsChoice => reviewed.length >= 2;

  /// The word with most reviews; the first one on a tie.
  VocabGroup get defaultSurvivor {
    var best = words.first;
    for (final word in words.skip(1)) {
      if (word.reviews > best.reviews) best = word;
    }
    return best;
  }

  /// Every word but [survivorId], for `mergeVocab`'s `absorbedIds`.
  List<String> absorbedIds(String survivorId) => [
    for (final word in words)
      if (word.id != survivorId) word.id,
  ];

  /// Ticked pairs as sets: pairs that share a word become one set, since
  /// once a word is merged away it can't be merged again. Sets and their
  /// words keep the order in which they first appear.
  static List<VocabMergeSet> fromPairs(
    Iterable<(VocabGroup, VocabGroup)> pairs,
  ) {
    final setOf = <String, List<VocabGroup>>{};
    final sets = <List<VocabGroup>>[];
    for (final (a, b) in pairs) {
      if (a.id == b.id) continue;
      final setA = setOf[a.id];
      final setB = setOf[b.id];
      if (setA == null && setB == null) {
        final set = [a, b];
        sets.add(set);
        setOf[a.id] = set;
        setOf[b.id] = set;
      } else if (setA != null && setB == null) {
        setA.add(b);
        setOf[b.id] = setA;
      } else if (setA == null && setB != null) {
        setB.add(a);
        setOf[a.id] = setB;
      } else if (!identical(setA, setB)) {
        // Join the later set into the earlier one.
        final (keep, drop) = sets.indexOf(setA!) < sets.indexOf(setB!)
            ? (setA, setB)
            : (setB, setA);
        keep.addAll(drop);
        for (final word in drop) {
          setOf[word.id] = keep;
        }
        sets.remove(drop);
      }
    }
    return [for (final set in sets) VocabMergeSet(set)];
  }
}

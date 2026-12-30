/// How *Regroup words* sorts the words of a folder of lessons into new
/// lessons: by how ready each word is to learn, from the sentences review
/// cards have shown (#584) and, in a language that has them, the pieces of
/// it the learner knows (Chinese characters, Hanja), in lessons of
/// [LessonRegroup.minSize] to [LessonRegroup.maxSize] words.
library;

import '../../models/vocab_item.dart';
import '../study/word_readiness.dart';

/// The tiers a regroup sorts words into, in the order their lessons are
/// listed. Saved on each lesson a regroup makes ([key], `Lesson.regroup`).
enum RegroupTier {
  /// Words with a reviewed card.
  reviewed('reviewed', 'Reviewed'),

  /// New words in a sentence a review card has shown, whatever share of
  /// their pieces is known.
  seen('seen', 'Seen'),

  /// New words whose pieces are all known.
  ready('ready', 'Ready'),

  /// New words with some of their pieces known.
  someKnown('some', 'Some known'),

  /// New words with none of their pieces known, or with no pieces: every
  /// word left in a language without them.
  newPieces('new-pieces', 'New'),

  /// Words an import brought into a regrouped folder after the regroup.
  imported('imported', 'Added');

  const RegroupTier(this.key, this.label);

  /// What a lesson saves (`Lesson.regroup`).
  final String key;

  /// The name of its lessons, before their numbers, when the language's
  /// pieces have no name; [LessonRegroup.lessonName] adds it.
  final String label;

  /// The tier saved as [key], or null.
  static RegroupTier? ofKey(String? key) {
    for (final tier in values) {
      if (tier.key == key) return tier;
    }
    return null;
  }
}

/// One lesson a regroup makes: its [name], [tier] and [words], and the name
/// its tier's lessons share, without a number ([tierName]).
class RegroupLesson {
  final String name;
  final String tierName;
  final RegroupTier tier;
  final List<VocabItem> words;

  const RegroupLesson({
    required this.name,
    required this.tierName,
    required this.tier,
    required this.words,
  });
}

abstract final class LessonRegroup {
  /// The fewest words a lesson of a regroup has, unless the folder has
  /// fewer: a tier with fewer goes into the next one.
  static const minSize = 20;

  /// The most words a lesson of a regroup has: a tier with more is split
  /// into lessons of nearly equal size.
  static const maxSize = 100;

  /// [tier]'s lesson name, with the name of the language's pieces
  /// ([piecesName], `characters`) where it says which: `New characters`.
  /// Null for lessons not named after them: `New`.
  static String tierName(RegroupTier tier, String? piecesName) =>
      tier == RegroupTier.newPieces && piecesName != null
      ? 'New $piecesName'
      : tier.label;

  /// The lessons [words] are regrouped into, in their tiers' order. A word
  /// is in [RegroupTier.reviewed] when [isReviewed]; otherwise in
  /// [RegroupTier.seen] when [isInSeenSentence]; otherwise by the share of
  /// its pieces ([piecesOf]) in [known]. Within a tier, words with the
  /// larger share come first, as new cards do (`pickNewCards`); of those, new
  /// words with a sentence whose other pieces are all known
  /// ([sentencePiecesOf], [hasKnownSentence]); then the most used ([useOf],
  /// `WordUse`), which is what orders words without pieces; then in the order
  /// of [words].
  /// A word is in one lesson however many times it is in [words] (by
  /// [VocabItem.id]).
  /// [piecesName] names the pieces in the tier of new ones, and is null for
  /// lessons not named after them.
  static List<RegroupLesson> plan(
    Iterable<VocabItem> words, {
    required Set<String> Function(VocabItem word) piecesOf,
    required Set<String> known,
    required Iterable<Set<String>> Function(VocabItem word) sentencePiecesOf,
    required bool Function(VocabItem word) isReviewed,
    required bool Function(VocabItem word) isInSeenSentence,
    required double Function(VocabItem word) useOf,
    required String? piecesName,
  }) {
    final placed = <String>{};
    final byTier = <RegroupTier, List<(VocabItem, double, int, double)>>{};
    for (final word in words) {
      if (!placed.add(word.id)) continue;
      final pieces = piecesOf(word);
      final share = knownShare(pieces, known);
      final tier = isReviewed(word)
          ? RegroupTier.reviewed
          : isInSeenSentence(word)
          ? RegroupTier.seen
          : share == 1
          ? RegroupTier.ready
          : share > 0
          ? RegroupTier.someKnown
          : RegroupTier.newPieces;
      final knownSentence =
          tier != RegroupTier.reviewed &&
          pieces.isNotEmpty &&
          hasKnownSentence(pieces, sentencePiecesOf(word), known);
      byTier.putIfAbsent(tier, () => []).add((
        word,
        share,
        knownSentence ? 1 : 0,
        useOf(word),
      ));
    }
    // Larger shares first, then known sentences, then the most used, keeping
    // the order of [words] among equals.
    final tiers = <(RegroupTier, List<VocabItem>)>[
      for (final tier in RegroupTier.values)
        if (byTier[tier] case final entries?)
          (
            tier,
            [
              for (final (_, (word, _, _, _))
                  in [...entries.indexed]..sort((a, b) {
                    final byShare = b.$2.$2.compareTo(a.$2.$2);
                    if (byShare != 0) return byShare;
                    final bySentence = b.$2.$3.compareTo(a.$2.$3);
                    if (bySentence != 0) return bySentence;
                    final byUse = b.$2.$4.compareTo(a.$2.$4);
                    return byUse != 0 ? byUse : a.$1.compareTo(b.$1);
                  }))
                word,
            ],
          ),
    ];
    // A tier too small for a lesson of its own goes into the next one, or
    // the last into the one before.
    for (var i = 0; i < tiers.length && tiers.length > 1;) {
      final (_, tierWords) = tiers[i];
      if (tierWords.length >= minSize) {
        i++;
        continue;
      }
      tiers.removeAt(i);
      if (i < tiers.length) {
        final (next, nextWords) = tiers[i];
        tiers[i] = (next, [...tierWords, ...nextWords]);
      } else {
        final (previous, previousWords) = tiers[i - 1];
        tiers[i - 1] = (previous, [...previousWords, ...tierWords]);
      }
    }
    return [
      for (final (tier, tierWords) in tiers)
        ..._split(tierWords).indexed.map((part) {
          final (index, partWords) = part;
          final name = tierName(tier, piecesName);
          final count = (tierWords.length / maxSize).ceil();
          return RegroupLesson(
            name: count == 1 ? name : '$name ${index + 1}/$count',
            tierName: name,
            tier: tier,
            words: partWords,
          );
        }),
    ];
  }

  /// [words] in lessons of at most [maxSize], of nearly equal size.
  static List<List<VocabItem>> _split(List<VocabItem> words) {
    final count = (words.length / maxSize).ceil();
    if (count <= 1) return [words];
    final base = words.length ~/ count;
    final extra = words.length % count;
    final parts = <List<VocabItem>>[];
    var start = 0;
    for (var i = 0; i < count; i++) {
      final size = base + (i < extra ? 1 : 0);
      parts.add(words.sublist(start, start + size));
      start += size;
    }
    return parts;
  }
}

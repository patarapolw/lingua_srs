import '../../languages/language_support.dart';
import '../../models/vocab_merge_record.dart';
import 'vocab_picker_search.dart';

/// Browsing and searching every distinct vocabulary, for the Vocab Pool tab.
class VocabPoolSearch {
  static String _posKey(String pos) => pos.trim().toLowerCase();

  /// A part of speech as shown to people: `proper_nouns` becomes
  /// `proper nouns`. Matching and filtering still use the stored spelling.
  ///
  /// In a lesson of [language], the section of characters is shown by the
  /// language's name for them: `character` is *Kanji* in Japanese (#211).
  static String posLabel(String pos, {String language = ''}) =>
      LanguageSupport.of(language)
          .sectionTitle(pos.trim())
          .replaceAll('_', ' ')
          .replaceAll(_repeatedSpaces, ' ');

  // Built once: posLabel runs for every row shown.
  static final _repeatedSpaces = RegExp(r' {2,}');

  /// The parts of speech in [groups], one per spelling, the one with the most
  /// words first, and alphabetically among equals. Words without one are left
  /// out.
  static List<String> posOptions(List<VocabGroup> groups) {
    final names = <String, String>{};
    final counts = <String, int>{};
    for (final g in groups) {
      final key = _posKey(g.entry.pos);
      if (key.isEmpty) continue;
      names.putIfAbsent(key, () => g.entry.pos.trim());
      counts[key] = (counts[key] ?? 0) + 1;
    }
    final keys = counts.keys.toList()
      ..sort((a, b) {
        final byCount = counts[b]!.compareTo(counts[a]!);
        return byCount != 0 ? byCount : a.compareTo(b);
      });
    return [for (final k in keys) names[k]!];
  }

  /// Whether a card of [group]'s word is suspended.
  static bool isSuspended(VocabGroup group) =>
      group.entry.cards.any((card) => card.isSuspended);

  /// When a card of [group]'s word was last suspended, of those still
  /// suspended; null when none is, or none says when.
  static DateTime? lastSuspended(VocabGroup group) {
    DateTime? latest;
    for (final card in group.entry.cards) {
      final at = card.isSuspended ? card.suspendedAt : null;
      if (at != null && (latest == null || at.isAfter(latest))) latest = at;
    }
    return latest;
  }

  /// Without a [query], every word sorted by its target form. With one, the
  /// words that match it, best first. [pos] keeps only that part of speech.
  /// Hangul, kana or Han characters in the query search the words, anything
  /// else the meanings ([VocabPickerSearch.hasTargetScript]).
  ///
  /// [suspendedOnly] keeps only words with a suspended card; without a
  /// query, the one suspended most recently comes first, and those suspended
  /// before the time was kept come last.
  static List<VocabGroup> search(
    String query,
    List<VocabGroup> groups, {
    String? pos,
    bool suspendedOnly = false,
    int? limit,
  }) {
    final posKey = pos == null ? '' : _posKey(pos);
    final q = query.trim();
    final candidates = [
      for (final g in groups)
        if ((posKey.isEmpty || _posKey(g.entry.pos) == posKey) &&
            (!suspendedOnly || isSuspended(g)))
          g,
    ];

    final List<VocabGroup> result;
    if (q.isEmpty) {
      result = candidates
        ..sort((a, b) {
          if (suspendedOnly) {
            final at = lastSuspended(a);
            final bt = lastSuspended(b);
            if (at != bt) {
              if (at == null) return 1;
              if (bt == null) return -1;
              return bt.compareTo(at);
            }
          }
          final byTarget = a.entry.targetWord.compareTo(b.entry.targetWord);
          return byTarget != 0
              ? byTarget
              : a.entry.translation.compareTo(b.entry.translation);
        });
    } else {
      final scored = <MapEntry<VocabGroup, int>>[];
      for (final g in candidates) {
        final score = VocabPickerSearch.textScore(q, g);
        if (score > 0) scored.add(MapEntry(g, score));
      }
      scored.sort((a, b) {
        final byScore = b.value.compareTo(a.value);
        return byScore != 0 ? byScore : a.key.label.compareTo(b.key.label);
      });
      result = [for (final e in scored) e.key];
    }
    return limit != null && result.length > limit
        ? result.sublist(0, limit)
        : result;
  }
}

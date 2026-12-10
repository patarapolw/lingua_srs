/// Ranks vocabulary for the merge picker; scores a typed query; finds likely
/// duplicate pairs.
library;

import 'dart:math';

import 'package:flutter/foundation.dart' show compute;

import '../../models/vocab_item.dart';
import '../../models/vocab_merge_record.dart';
import '../../languages/english/english_text_search.dart';
import '../../languages/korean/korean_text_search.dart';
import '../ai/vocab_ai_service.dart';
import 'text_search.dart';

/// How a word relates to another: the same word (spelled the same), a
/// similar word (another form of it: a Korean stem's conjugations), the
/// same meaning, or a similar meaning.
enum PickerMatch { sameWord, similarWord, sameMeaning, similarMeaning }

class PickerHit {
  const PickerHit(this.group, this.score, this.matches);
  final VocabGroup group;
  final int score;
  final Set<PickerMatch> matches;
}

/// Ranks vocabulary for the "Merge with another word" picker, by the word
/// (its spelling, and a Korean word's other forms) and by its English
/// meaning.
class VocabPickerSearch {
  /// Below this, a word is not shown as a suggestion before typing.
  static const int suggestionThreshold = 250;

  static bool hasHangul(String s) => s.runes.any(
    (r) =>
        (r >= 0xAC00 && r <= 0xD7A3) || // syllables
        (r >= 0x1100 && r <= 0x11FF) || // jamo
        (r >= 0x3130 && r <= 0x318F), // compatibility jamo (IME typing)
  );

  /// Whether [s] is written in the script of a word being learned: Hangul,
  /// or kana and Han characters for Japanese and Chinese (#293). A query in
  /// one searches the words; any other searches their meanings.
  static bool hasTargetScript(String s) =>
      hasHangul(s) || TextSearch.hasKanaOrHan(s);

  /// How [other] relates to [current]; null when it doesn't.
  static PickerHit? _relation(VocabGroup current, VocabGroup other) {
    var score = 0;
    final matches = <PickerMatch>{};
    final ko = VocabSimilarity.normalizeTarget(current.entry.targetWord);
    final otherKo = VocabSimilarity.normalizeTarget(other.entry.targetWord);
    if (ko.isNotEmpty && ko == otherKo) {
      score += 1000;
      matches.add(PickerMatch.sameWord);
    } else if (KoreanTextSearch.areVariants(
      current.entry.targetWord,
      other.entry.targetWord,
    )) {
      score += 700;
      matches.add(PickerMatch.similarWord);
    }
    final en = EnglishTextSearch.score(
      current.entry.translation,
      translation: other.entry.translation,
      notes: other.entry.notes,
    );
    if (en == 100) {
      score += 500;
      matches.add(PickerMatch.sameMeaning);
    } else if (en >= 60) {
      score += 300;
      matches.add(PickerMatch.similarMeaning);
    } else if (en >= 40) {
      score += 200; // a prefix-level match only helps next to a Korean match
      matches.add(PickerMatch.similarMeaning);
    }
    if (score == 0) return null;
    if (_samePos(current, other)) score += 30;
    return PickerHit(other, score, matches);
  }

  static bool _samePos(VocabGroup a, VocabGroup b) =>
      a.entry.pos.trim().toLowerCase() == b.entry.pos.trim().toLowerCase();

  static void _sort(List<PickerHit> hits) => hits.sort((a, b) {
    final byScore = b.score.compareTo(a.score);
    return byScore != 0 ? byScore : a.group.label.compareTo(b.group.label);
  });

  /// Shown before the user types anything.
  static List<PickerHit> suggest(
    VocabGroup current,
    List<VocabGroup> groups, {
    int limit = 30,
  }) {
    final hits = <PickerHit>[];
    for (final g in groups) {
      if (g.id == current.id) continue;
      final hit = _relation(current, g);
      if (hit != null && hit.score >= suggestionThreshold) hits.add(hit);
    }
    _sort(hits);
    return hits.length > limit ? hits.sublist(0, limit) : hits;
  }

  // Built once: textScore runs for every word on each keystroke.
  static final _latinLetter = RegExp(r'[A-Za-z]');

  /// How well [g] matches a typed [query] by its own text, ignoring any
  /// relation to another word; 0 means no match. Hangul, kana or Han
  /// characters in the query ([hasTargetScript]) search the words; anything
  /// else searches meanings. The old label-substring match stays as a last
  /// resort.
  static int textScore(String query, VocabGroup g) {
    final q = query.trim();
    if (q.isEmpty) return 0;
    final nq = VocabSimilarity.normalizeTarget(q);
    final korean = hasTargetScript(q);
    final latin = _latinLetter.hasMatch(q);
    var score = 0;
    if (korean) {
      final target = VocabSimilarity.normalizeTarget(g.entry.targetWord);
      if (target == nq) {
        score = 1000;
      } else if (target.startsWith(nq)) {
        score = 800;
      } else if (target.contains(nq)) {
        score = 600;
      } else if (KoreanTextSearch.areVariants(q, g.entry.targetWord)) {
        score = 500;
      } else if (TextSearch.matches(
        query: q,
        targetText: g.entry.targetWord,
        translationText: g.entry.translation,
      )) {
        score = 300;
      }
    }
    if (latin || !korean) {
      final en = EnglishTextSearch.score(
        q,
        translation: g.entry.translation,
        notes: g.entry.notes,
      );
      final enScore = en == 100
          ? 900
          : en >= 60
          ? 700
          : en >= 40
          ? 450
          : en >= 20
          ? 200
          : en > 0
          ? 50
          : 0;
      if (enScore > score) score = enScore;
    }
    if (score == 0 && g.label.toLowerCase().contains(q.toLowerCase())) {
      score = 100;
    }
    return score;
  }

  /// Korean and English at once, for the "Merge with another word" picker.
  static List<PickerHit> search(
    String query,
    VocabGroup current,
    List<VocabGroup> groups, {
    int limit = 100,
  }) {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final hits = <PickerHit>[];
    for (final g in groups) {
      if (g.id == current.id) continue;
      final score = textScore(q, g);
      if (score == 0) continue;
      // Among equal text matches, prefer words close to the one being edited.
      final related = _relation(current, g);
      hits.add(
        PickerHit(
          g,
          score + (related == null ? 0 : related.score ~/ 100),
          related?.matches ?? const <PickerMatch>{},
        ),
      );
    }
    _sort(hits);
    return hits.length > limit ? hits.sublist(0, limit) : hits;
  }

  /// Every word whose own text matches [query], best first, for finding a
  /// word to merge when no word is picked yet.
  static List<VocabGroup> searchAll(
    String query,
    List<VocabGroup> groups, {
    int limit = 100,
  }) {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final scored =
        [
          for (final g in groups)
            if (textScore(q, g) case final score when score > 0) (g, score),
        ]..sort((a, b) {
          final byScore = b.$2.compareTo(a.$2);
          return byScore != 0 ? byScore : a.$1.label.compareTo(b.$1.label);
        });
    return [for (final (g, _) in scored.take(limit)) g];
  }

  /// Pairs of words across the whole collection that look like duplicates,
  /// as [suggest] would offer one for the other. Pairs where both words have
  /// reviews come first, since merging them needs a choice of whose progress
  /// to keep, then pairs where one word has reviews, then the rest; best
  /// first within each ([reviewRank]).
  ///
  /// Comparing every pair is too slow for a large collection, so only words
  /// that share a key are compared: the same word, the same meaning, or the
  /// same start ([_wordStart]). Words alike only in meaning, with different
  /// words and different meanings as written, are not found here; the
  /// per-word picker still finds them. A start shared by more than
  /// [maxStartGroup] words is too common to tell anything, so it is not
  /// compared.
  static List<DuplicatePair> likelyDuplicates(
    List<VocabGroup> groups, {
    int limit = 200,
  }) {
    final buckets = <String, List<int>>{};
    // A word with no value for a key (no meaning, no Hangul start) is not
    // grouped by it: otherwise all of them would be compared with each other.
    void add(String kind, String value, int i) {
      if (value.isNotEmpty) (buckets['$kind:$value'] ??= []).add(i);
    }

    for (var i = 0; i < groups.length; i++) {
      final entry = groups[i].entry;
      add('word', VocabSimilarity.normalizeTarget(entry.targetWord), i);
      add(
        'meaning',
        VocabSimilarity.normalizeTranslation(entry.translation),
        i,
      );
      add('start', _wordStart(entry.targetWord), i);
    }

    final seen = <(int, int)>{};
    final pairs = <DuplicatePair>[];
    for (final MapEntry(:key, value: members) in buckets.entries) {
      if (key.startsWith('start:') && members.length > maxStartGroup) continue;
      for (var x = 0; x < members.length; x++) {
        for (var y = x + 1; y < members.length; y++) {
          final i = min(members[x], members[y]);
          final j = max(members[x], members[y]);
          if (!seen.add((i, j))) continue;
          final hit = _relation(groups[i], groups[j]);
          if (hit == null || hit.score < suggestionThreshold) continue;
          pairs.add(
            DuplicatePair(groups[i], groups[j], hit.score, hit.matches),
          );
        }
      }
    }
    pairs.sort((a, b) {
      final byReviews = reviewRank(a).compareTo(reviewRank(b));
      if (byReviews != 0) return byReviews;
      final byScore = b.score.compareTo(a.score);
      return byScore != 0 ? byScore : a.a.label.compareTo(b.a.label);
    });
    return pairs.length > limit ? pairs.sublist(0, limit) : pairs;
  }

  /// See [likelyDuplicates].
  static const maxStartGroup = 300;

  /// Where [pair] goes in [likelyDuplicates]: 0 when both words have
  /// reviews, 1 when one has, 2 when neither has.
  static int reviewRank(DuplicatePair pair) =>
      (pair.a.reviews > 0 ? 0 : 1) + (pair.b.reviews > 0 ? 0 : 1);

  /// [likelyDuplicates] off the UI thread (inline on the web, which has no
  /// isolates): it can take a second for a large collection.
  static Future<List<DuplicatePair>> likelyDuplicatesInBackground(
    List<VocabGroup> groups,
  ) async {
    final words = [
      for (final g in groups)
        (
          g.entry.targetWord,
          g.entry.translation,
          g.entry.notes,
          g.entry.pos,
          g.reviews,
        ),
    ];
    final found = await compute(_duplicatesOfWords, words);
    return [
      for (final (i, j, score, matches) in found)
        DuplicatePair(groups[i], groups[j], score, {
          for (final m in matches) PickerMatch.values[m],
        }),
    ];
  }

  /// The isolate side of [likelyDuplicatesInBackground]: plain words in,
  /// indexes and match kinds out.
  static List<(int, int, int, List<int>)> _duplicatesOfWords(
    List<(String, String, String, String, int)> words,
  ) {
    final groups = [
      for (var i = 0; i < words.length; i++)
        VocabGroup(
          id: '$i',
          entry: VocabItem(
            id: '$i',
            targetWord: words[i].$1,
            translation: words[i].$2,
            notes: words[i].$3,
            pos: words[i].$4,
          ),
          // Orders the pairs ([reviewRank]).
          reviews: words[i].$5,
        ),
    ];
    return [
      for (final pair in likelyDuplicates(groups))
        (
          int.parse(pair.a.id),
          int.parse(pair.b.id),
          pair.score,
          [for (final m in pair.matches) m.index],
        ),
    ];
  }

  /// How [word] starts, to group words worth comparing: for Korean, its
  /// first syllable without a final consonant (which keeps 듣다 with 들어);
  /// for any other script, its first two characters, as written in
  /// lowercase. '' for an empty word.
  static String _wordStart(String word) {
    final normalized = VocabSimilarity.normalizeTarget(word);
    if (normalized.isEmpty) return '';
    final first = normalized.runes.first;
    if (first >= 0xAC00 && first <= 0xD7A3) {
      final offset = first - 0xAC00;
      return String.fromCharCode(0xAC00 + offset - offset % 28);
    }
    return String.fromCharCodes(normalized.runes.take(2));
  }
}

/// Two words that look like duplicates of each other.
class DuplicatePair {
  const DuplicatePair(this.a, this.b, this.score, this.matches);
  final VocabGroup a;
  final VocabGroup b;
  final int score;
  final Set<PickerMatch> matches;
}

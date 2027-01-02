/// Ranks vocabulary for the merge picker; scores a typed query; finds likely
/// duplicate pairs.
library;

import 'dart:math';

import 'package:flutter/foundation.dart' show compute;

import '../../models/vocab_item.dart';
import '../../models/vocab_merge_record.dart';
import '../../languages/english/english_text_search.dart';
import '../../languages/language_support.dart';
import '../ai/vocab_ai_service.dart';
import 'accents.dart';
import 'text_search.dart';
import 'word_forms.dart';

/// How a word relates to another: the same word (written and read the
/// same), a similar word (another form of it, by its language's rules:
/// [WordForms.relation]), the same meaning, or a similar meaning.
enum PickerMatch { sameWord, similarWord, sameMeaning, similarMeaning }

class PickerHit {
  const PickerHit(this.group, this.score, this.matches);
  final VocabGroup group;
  final int score;
  final Set<PickerMatch> matches;
}

/// Ranks vocabulary for the "Merge with another word" picker, by the word
/// (how it is written and read, and its other forms, by the rules of its
/// language: [WordForms]) and by its English meaning.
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

  /// How [group] is written and read, by the rules of [language], or of
  /// its own language when [language] is null.
  static WordForms formsOf(VocabGroup group, [String? language]) =>
      WordForms(group.entry, language ?? group.language);

  /// The language two words are compared in: [current]'s, or [other]'s
  /// when [current]'s isn't known.
  static String _languageOf(VocabGroup current, VocabGroup other) =>
      current.language.isNotEmpty ? current.language : other.language;

  /// How [other] relates to [current]; null when it doesn't. [currentForms]
  /// and [otherForms] are theirs ([formsOf]), when already worked out.
  static PickerHit? _relation(
    VocabGroup current,
    VocabGroup other, {
    WordForms? currentForms,
    WordForms? otherForms,
  }) {
    var score = 0;
    final matches = <PickerMatch>{};
    final en = EnglishTextSearch.score(
      current.entry.translation,
      translation: other.entry.translation,
      notes: other.entry.notes,
    );
    final language = _languageOf(current, other);
    switch (WordForms.relation(
      currentForms ?? formsOf(current, language),
      otherForms ?? formsOf(other, language),
    )) {
      case WordRelation.same:
        score += 1000;
        matches.add(PickerMatch.sameWord);
      case WordRelation.similar:
        score += 700;
        matches.add(PickerMatch.similarWord);
      // Only alike in sound: similar when the meanings overlap too (はし
      // "bridge" is not 箸 "chopsticks").
      case WordRelation.similarByReading when en >= 40:
        score += 700;
        matches.add(PickerMatch.similarWord);
      case WordRelation.similarByReading || null:
        break;
    }
    if (en == 100) {
      score += 500;
      matches.add(PickerMatch.sameMeaning);
    } else if (en >= 60) {
      score += 300;
      matches.add(PickerMatch.similarMeaning);
    } else if (en >= 40) {
      score += 200; // a prefix-level match only helps next to a word match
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
    final forms = formsOf(current);
    for (final g in groups) {
      if (g.id == current.id) continue;
      final hit = _relation(
        current,
        g,
        currentForms: current.language.isEmpty ? null : forms,
      );
      if (hit != null && hit.score >= suggestionThreshold) hits.add(hit);
    }
    _sort(hits);
    return hits.length > limit ? hits.sublist(0, limit) : hits;
  }

  // Built once: textScore runs for every word on each keystroke.
  static final _latinLetter = RegExp(r'[A-Za-z]');

  /// How well [g] matches a typed [query] by its own text, ignoring any
  /// relation to another word; 0 means no match. Hangul, kana or Han
  /// characters in the query ([hasTargetScript]) search the words
  /// ([wordScore]); anything else searches meanings, and French words by
  /// their forms ([_ownFormScore]). The old label-substring
  /// match stays as a last resort.
  static int textScore(String query, VocabGroup g) {
    final q = query.trim();
    if (q.isEmpty) return 0;
    final targetScript = hasTargetScript(q);
    final latin = _latinLetter.hasMatch(q);
    var score = targetScript ? wordScore(q, g.entry, formsOf(g)) : 0;
    if (latin || !targetScript) {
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
    if (latin && !targetScript) {
      final own = _ownFormScore(q, g);
      if (own > score) score = own;
    }
    if (score == 0 && Accents.contains(g.label, q)) {
      score = 100;
    }
    return score;
  }

  /// How well [g] matches [query] in Latin letters as a word of its own
  /// language, when that has forms to look for
  /// ([LanguageSupport.searchesOnlyOwnText]): the word itself first, then one
  /// it is a form of, such as French `parler` for `parlons`.
  static int _ownFormScore(String query, VocabGroup g) {
    final support = LanguageSupport.of(g.language);
    if (!support.searchesOnlyOwnText) return 0;
    final q = VocabSimilarity.normalizeTarget(query);
    final variants = support.searchVariants(support.searchQuery(q));
    var score = 0;
    for (final writing in formsOf(g).spellings) {
      if (writing == q || Accents.fold(writing) == q) return 1000;
      if (variants.contains(support.searchQuery(writing))) score = 500;
    }
    return score;
  }

  /// How well [entry], written and read as [forms] says, matches [query],
  /// a word typed in the script of the words being learned; 0 means no
  /// match. Any way the word is written counts ([WordForms.writings]: its
  /// other forms, and its reading where that is a way to write it, as kana
  /// is): the whole of it best, then its start, then any part. Then another
  /// form of it ([LanguageSupport.areWordForms]), then any word of its
  /// text or meaning ([TextSearch.matches]).
  static int wordScore(String query, VocabItem entry, WordForms forms) {
    final q = VocabSimilarity.normalizeTarget(query);
    if (q.isEmpty) return 0;
    var score = 0;
    for (final writing in forms.writings) {
      final value = writing == q
          ? 1000
          : writing.startsWith(q)
          ? 800
          : writing.contains(q)
          ? 600
          : forms.support.areWordForms(q, writing)
          ? 500
          : 0;
      if (value > score) score = value;
    }
    if (score == 0 &&
        TextSearch.matches(
          query: query.trim(),
          targetText: entry.targetWord,
          translationText: entry.translation,
          target: forms.support,
        )) {
      score = 300;
    }
    return score;
  }

  /// The word and its meaning at once, for the "Merge with another word"
  /// picker.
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
  /// that share a key are compared: a way they are written, the same
  /// meaning, or a key of their language for forms of one word
  /// ([WordForms.keys]: for Korean, the same start; for Chinese, the word a
  /// reduplication repeats). Words alike only in meaning, with different
  /// words and different meanings as written, are not found here; the
  /// per-word picker still finds them. A key of the language, or a reading,
  /// shared by more than [maxStartGroup] words is too common to tell
  /// anything, so it is not compared.
  static List<DuplicatePair> likelyDuplicates(
    List<VocabGroup> groups, {
    int limit = 200,
  }) {
    final buckets = <String, List<int>>{};
    // A word with no value for a key (no meaning, no start) is not grouped
    // by it: otherwise all of them would be compared with each other. A word
    // is added to a bucket once, however many of its forms share the key.
    void add(String kind, String value, int i) {
      if (value.isEmpty) return;
      final members = buckets['$kind:$value'] ??= [];
      if (members.isEmpty || members.last != i) members.add(i);
    }

    final forms = [for (final g in groups) formsOf(g)];
    for (var i = 0; i < groups.length; i++) {
      final entry = groups[i].entry;
      for (final spelling in forms[i].spellings) {
        add('word', spelling, i);
      }
      // A word written in its reading (すし) with words read that way (寿司).
      if (forms[i].support.readingIsWritten) {
        for (final reading in forms[i].readings) {
          add('reading', reading, i);
        }
      }
      add(
        'meaning',
        VocabSimilarity.normalizeTranslation(entry.translation),
        i,
      );
      for (final key in forms[i].keys) {
        add('start', key, i);
      }
    }

    final seen = <(int, int)>{};
    final pairs = <DuplicatePair>[];
    for (final MapEntry(:key, value: members) in buckets.entries) {
      if ((key.startsWith('start:') || key.startsWith('reading:')) &&
          members.length > maxStartGroup) {
        continue;
      }
      for (var x = 0; x < members.length; x++) {
        for (var y = x + 1; y < members.length; y++) {
          final i = min(members[x], members[y]);
          final j = max(members[x], members[y]);
          if (!seen.add((i, j))) continue;
          // A character is never a duplicate of a word, whatever they have
          // in common (#211).
          if (groups[i].entry.isCharacter != groups[j].entry.isCharacter) {
            continue;
          }
          // Each word as the language of the first sees it.
          final language = _languageOf(groups[i], groups[j]);
          final hit = _relation(
            groups[i],
            groups[j],
            currentForms: groups[i].language == language ? forms[i] : null,
            otherForms: groups[j].language == language ? forms[j] : null,
          );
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
          [
            g.entry.targetWord,
            g.entry.translation,
            g.entry.notes,
            g.entry.pos,
            g.entry.reading,
            g.entry.simplified,
            g.entry.traditional,
            g.entry.hanja,
            g.entry.kanji,
            g.entry.variants,
            g.language,
            if (g.entry.isCharacter) 'character' else '',
          ],
          List<String>.of(g.entry.sectionPath),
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
    List<(List<String>, List<String>, int)> words,
  ) {
    final groups = [
      for (var i = 0; i < words.length; i++)
        if (words[i] case (final f, final sectionPath, final reviews))
          VocabGroup(
            id: '$i',
            entry: VocabItem(
              id: '$i',
              targetWord: f[0],
              translation: f[1],
              notes: f[2],
              pos: f[3],
              reading: f[4],
              simplified: f[5],
              traditional: f[6],
              hanja: f[7],
              kanji: f[8],
              variants: f[9],
              sectionPath: sectionPath,
              isCharacter: f[11].isNotEmpty,
            ),
            // Orders the pairs ([reviewRank]).
            reviews: reviews,
            language: f[10],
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
}

/// Two words that look like duplicates of each other.
class DuplicatePair {
  const DuplicatePair(this.a, this.b, this.score, this.matches);
  final VocabGroup a;
  final VocabGroup b;
  final int score;
  final Set<PickerMatch> matches;
}

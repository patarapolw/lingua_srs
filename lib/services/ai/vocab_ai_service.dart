/// AI merge suggestions and similar-meaning hints.
library;

import 'dart:convert';

import '../../languages/language_support.dart';
import '../../models/ai_discussion_message.dart';
import '../../models/vocab_item.dart';
import '../../models/vocab_merge_record.dart';
import '../locale_names.dart';

class VocabMergeGroup {
  const VocabMergeGroup(this.number, this.target, this.items);
  final int number;
  final String target; // normalized target word
  final List<VocabGroup> items;
}

class VocabMergeSuggestion {
  const VocabMergeSuggestion({
    required this.keepId,
    required this.mergeIds,
    this.reason = '',
  });
  final String keepId;
  final List<String> mergeIds;
  final String reason;

  /// Survivor = the entry with the most reviews (ties keep the AI's choice).
  VocabMergeSuggestion withSurvivor(Map<String, int> reviewsById) {
    final ids = [keepId, ...mergeIds];
    var best = keepId;
    for (final id in ids) {
      if ((reviewsById[id] ?? 0) > (reviewsById[best] ?? 0)) best = id;
    }
    if (best == keepId) return this;
    return VocabMergeSuggestion(
      keepId: best,
      mergeIds: ids.where((id) => id != best).toList(),
      reason: reason,
    );
  }
}

/// What an AI search for duplicates found, and what it could not check.
class VocabMergeSearch {
  const VocabMergeSearch({
    this.suggestions = const [],
    this.unchecked = const [],
    this.error,
  });

  final List<VocabMergeSuggestion> suggestions;

  /// The groups with no usable answer, because of [error]: their answer could
  /// not be read, or a request failed before their turn came. To ask about
  /// again on their own.
  final List<VocabMergeGroup> unchecked;

  /// Why there are [unchecked] groups; null without any.
  final Object? error;

  int get uncheckedWords =>
      unchecked.fold(0, (sum, group) => sum + group.items.length);
}

class SimilarVocabHint {
  const SimilarVocabHint({required this.id, required this.hint});
  final String id;
  final String hint; // may be empty
}

class SimilarMeaningResult {
  const SimilarMeaningResult({required this.hint, required this.similar});
  final String hint; // for the vocab being edited; may be empty
  final List<SimilarVocabHint> similar;
}

class SimilarPrompt {
  const SimilarPrompt(this.messages, this.ids);
  final List<AiDiscussionMessage> messages;
  final List<String> ids; // ids[n - 1] is the vocab shown as number n
}

class VocabSimilarity {
  static const int maxPoolSize = 1200;

  static final _wordSplit = RegExp(r'[^\p{L}\p{N}]+', unicode: true);
  static Set<String> _words(String value) =>
      value.split(_wordSplit).where((w) => w.isNotEmpty).toSet();

  /// Every other vocabulary with the same POS but a different Korean form.
  static List<VocabGroup> similarPool(
    VocabItem target,
    List<VocabGroup> groups,
  ) {
    final pos = target.pos.trim().toLowerCase();
    final form = normalizeTarget(target.targetWord);
    return [
      for (final g in groups)
        if (g.id != target.id &&
            g.entry.pos.trim().toLowerCase() == pos &&
            normalizeTarget(g.entry.targetWord) != form)
          g,
    ];
  }

  /// Distinct vocabularies spelled exactly like [target] (any POS), other ids.
  static List<VocabGroup> sameFormPool(
    VocabItem target,
    List<VocabGroup> groups,
  ) {
    final form = normalizeTarget(target.targetWord);
    if (form.isEmpty) return const [];
    return [
      for (final g in groups)
        if (g.id != target.id && normalizeTarget(g.entry.targetWord) == form) g,
    ];
  }

  /// Keeps the [limit] most lexically similar entries when the pool is huge.
  static List<VocabGroup> shortlist(
    VocabItem target,
    List<VocabGroup> pool, {
    int limit = maxPoolSize,
  }) {
    if (pool.length <= limit) return pool;
    final targetWords = _words(normalizeTranslation(target.translation));
    final targetChars = target.targetWord.runes.toSet();
    int score(VocabGroup g) =>
        _words(normalizeTranslation(g.entry.translation))
                .intersection(targetWords)
                .length *
            4 +
        g.entry.targetWord.runes.toSet().intersection(targetChars).length;
    final scored = [for (final g in pool) MapEntry(g, score(g))]
      ..sort((a, b) => b.value.compareTo(a.value));
    return [for (final e in scored.take(limit)) e.key];
  }

  static String normalizeTarget(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  /// "To be beautiful" / "a beautiful (thing)" -> "beautiful"
  static String normalizeTranslation(String value) {
    final base = normalizeTarget(value)
        .replaceAll(RegExp(r'\s*\([^)]*\)'), '')
        .trim();
    // The verb "to be" itself has nothing left to strip.
    if (base == 'to be' || base == 'be' || base == 'to') return base;
    final stripped = base
        .replaceFirst(RegExp(r'^(to be|to|be)\s+'), '')
        .replaceFirst(RegExp(r'^(a|an|the)\s+'), '')
        .trim();
    return stripped.isEmpty ? base : stripped;
  }

  /// Distinct vocabularies that share a target word: the only things sent to the AI.
  static List<VocabMergeGroup> findCandidateGroups(List<VocabGroup> groups) {
    final buckets = <String, List<VocabGroup>>{};
    for (final group in groups) {
      final key = normalizeTarget(group.entry.targetWord);
      if (key.isEmpty) continue;
      buckets.putIfAbsent(key, () => []).add(group);
    }
    var number = 0;
    return [
      for (final entry in buckets.entries)
        if (entry.value.length > 1)
          VocabMergeGroup(++number, entry.key, entry.value),
    ];
  }
}

class VocabAiPrompts {
  static const int maxSimilar = 8;

  static String _oneLine(String s) =>
      s.replaceAll(RegExp(r'[|\r\n]+'), ' ').trim();

  /// How the prompts name the language of a word: its name for a language
  /// code (`ja` → `Japanese`, `zh-TW` → `Chinese (Taiwan)`), or a phrase
  /// that names none when it is unknown, never Korean by default (#296).
  static ({String learner, String language}) _languageWords(String? language) {
    final code = language?.trim() ?? '';
    if (code.isEmpty) {
      return (learner: 'a language learner', language: 'target-language');
    }
    final name = LocaleNames.of(code);
    final article = RegExp('^[AEIOU]').hasMatch(name) ? 'an' : 'a';
    return (learner: '$article $name learner', language: name);
  }

  /// The prompt for front hints on EN ➔ target cards. [language] is the
  /// word's lesson language (`ko`, `zh-TW`), or null when unknown.
  static SimilarPrompt enKoPrompt(
    VocabItem target,
    List<VocabItem> sameFront,
    List<VocabGroup> pool, {
    String? language,
  }) {
    final (:learner, language: name) = _languageWords(language);
    // The example pair is in the word's language, when it has one.
    final pair = LanguageSupport.of(language).aiSimilarMeaningExample;
    final example = pair == null ? '' : ' (for example $pair)';
    final system =
        'You help $learner avoid confusing flashcards. The card shows an '
        'English prompt and the learner recalls the $name word. You get a '
        'TARGET entry, optionally SAMEFRONT entries (cards with the same front '
        'text), and a numbered POOL of other entries with the same part of '
        'speech, one per line as number|$name|English. Pick the pool entries '
        'whose meaning is so close to the target that the learner could answer '
        'with either $name word: near-synonyms with different $name forms'
        '$example, including entries that share the '
        'English gloss. Ignore a leading "to"/"to be", articles and punctuation. '
        'Do not list entries that are only related by topic. List at most '
        '$maxSimilar, most confusable first. For the target and for each listed '
        'entry write a front hint shown with the English prompt: 1 to 3 '
        'lowercase English words naming the specific nuance that separates it '
        'from the others (for example "general size", "area or width"). Never '
        'repeat the English gloss and never reveal the $name word. If nothing '
        'is confusable, return an empty "similar" list, and give the target a '
        'hint only when SAMEFRONT is not empty, otherwise an empty hint. Reply '
        'with JSON only: {"hint":"...","similar":[{"n":<number>,"hint":"..."}]}';
    Map<String, String> describe(VocabItem v) => {
      'word': v.targetWord,
      'translation': v.translation,
      'pos': v.pos,
      'notes': v.notes,
    };
    final lines = StringBuffer();
    for (var i = 0; i < pool.length; i++) {
      final e = pool[i].entry;
      lines.writeln(
        '${i + 1}|${_oneLine(e.targetWord)}|${_oneLine(e.translation)}',
      );
    }
    return SimilarPrompt(
      [
        AiDiscussionMessage(role: 'system', content: system),
        AiDiscussionMessage(
          role: 'user',
          content: jsonEncode({
            'target': describe(target),
            'sameFront': sameFront.map(describe).toList(),
            'pool': lines.toString().trimRight(),
          }),
        ),
      ],
      [for (final g in pool) g.id],
    );
  }

  /// The prompt for front hints on target ➔ EN cards. [language] is the
  /// word's lesson language (`ko`, `zh-TW`), or null when unknown.
  static SimilarPrompt koEnPrompt(
    VocabItem target,
    List<VocabGroup> sameForm, {
    String? language,
  }) {
    final (:learner, language: name) = _languageWords(language);
    final system =
        'You help $learner avoid confusing flashcards. The card shows a '
        '$name word and the learner recalls its English meaning. You get a '
        'TARGET entry and OTHERS: entries with exactly the same $name spelling '
        'but a different meaning, one per line as number|part of speech|English. '
        'Write a front hint for the target and for every other entry: 1 to 3 '
        'lowercase English words naming the specific sense (for example "fruit" '
        'versus "body part"), so the learner knows which meaning is asked. Never '
        'repeat the English gloss. Reply with JSON only: '
        '{"hint":"...","similar":[{"n":<number>,"hint":"..."}]}';
    final lines = StringBuffer();
    for (var i = 0; i < sameForm.length; i++) {
      final e = sameForm[i].entry;
      lines.writeln('${i + 1}|${_oneLine(e.pos)}|${_oneLine(e.translation)}');
    }
    return SimilarPrompt(
      [
        AiDiscussionMessage(role: 'system', content: system),
        AiDiscussionMessage(
          role: 'user',
          content: jsonEncode({
            'target': {
              'word': target.targetWord,
              'translation': target.translation,
              'pos': target.pos,
              'notes': target.notes,
            },
            'others': lines.toString().trimRight(),
          }),
        ),
      ],
      [for (final g in sameForm) g.id],
    );
  }

  static SimilarMeaningResult parseSimilarResult(
    String reply,
    List<String> ids,
  ) {
    final json = _decodeObject(reply);
    final seen = <String>{};
    final similar = <SimilarVocabHint>[];
    final raw = json['similar'];
    if (raw is List) {
      for (final item in raw) {
        if (item is! Map) continue;
        final n = item['n'];
        if (n is! num || n.toInt() < 1 || n.toInt() > ids.length) continue;
        final id = ids[n.toInt() - 1];
        if (!seen.add(id)) continue;
        similar.add(SimilarVocabHint(id: id, hint: cleanHint(item['hint'])));
        if (similar.length == maxSimilar) break;
      }
    }
    return SimilarMeaningResult(
      hint: cleanHint(json['hint']),
      similar: similar,
    );
  }

  /// A hint as the AI wrote it, without quotes, on one line and cut to 40
  /// letters; empty for anything but text.
  static String cleanHint(Object? raw) {
    var hint = raw is String ? raw.trim() : '';
    hint = hint
        .replaceAll(RegExp('^["\'“”]+|["\'“”]+\$'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return hint.length > 40 ? hint.substring(0, 40).trim() : hint;
  }

  static const int _maxNoteChars = 60;

  static int? _asInt(Object? value) {
    if (value is int) return value;
    if (value is num && value == value.toInt()) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  static String _itemLine(int number, VocabGroup item) {
    final e = item.entry;
    var line = '$number|${_oneLine(e.pos)}|${_oneLine(e.translation)}';
    var note = _oneLine(e.notes);
    if (note.isNotEmpty) {
      if (note.length > _maxNoteChars) {
        note = '${note.substring(0, _maxNoteChars)}…';
      }
      line += '|$note';
    }
    return line;
  }

  /// Entries are numbered 1..N across the whole request, so the reply can use
  /// short numbers instead of 70-character ids.
  static List<AiDiscussionMessage> mergeMessages(List<VocabMergeGroup> groups) {
    const system =
        'You help clean up a language-learning flashcard deck. Each group has a '
        'word in the language being learned (any language) and numbered '
        'entries sharing that spelling, one per line '
        'as number|part of speech|English or number|part of speech|English|note. '
        'Decide which entries are the SAME vocabulary item with the SAME sense '
        'and should share one progress record. These are NOT differences: a '
        'leading "to", "to be" or "be", articles (a/an/the), capitalisation, '
        'punctuation, optional text in parentheses, or equivalent glosses in a '
        'different order. Do NOT merge entries with genuinely different senses '
        '(homonyms). When unsure, do not merge. Reply with JSON only: '
        '{"merges":[{"keep":<number>,"merge":[<number>],"reason":"<at most 8 '
        'words>"}]}. Use only numbers from the input, and only numbers from the '
        'same group. Omit groups with nothing to merge.';
    var number = 0;
    final payload = {
      'groups': [
        for (final group in groups)
          {
            'group': group.number,
            'word': group.items.first.entry.targetWord,
            'items': [
              for (final item in group.items) _itemLine(++number, item),
            ],
          },
      ],
    };
    return [
      const AiDiscussionMessage(role: 'system', content: system),
      AiDiscussionMessage(role: 'user', content: jsonEncode(payload)),
    ];
  }

  /// [groups] must be the same list given to [mergeMessages].
  static List<VocabMergeSuggestion> parseMergeSuggestions(
    String reply,
    List<VocabMergeGroup> groups,
  ) {
    final flat = [for (final g in groups) ...g.items];
    final groupOf = <int, int>{}; // item number -> index of its group
    var number = 0;
    for (var g = 0; g < groups.length; g++) {
      for (var i = 0; i < groups[g].items.length; i++) {
        groupOf[++number] = g;
      }
    }
    final merges = _decodeObject(reply)['merges'];
    if (merges is! List) return const [];
    final used = <int>{};
    final result = <VocabMergeSuggestion>[];
    for (final raw in merges) {
      if (raw is! Map) continue;
      final keep = _asInt(raw['keep']);
      if (keep == null || !groupOf.containsKey(keep) || used.contains(keep)) {
        continue;
      }
      final mergeNumbers = <int>[];
      for (final n in (raw['merge'] as List? ?? const [])) {
        final value = _asInt(n);
        if (value == null ||
            value == keep ||
            used.contains(value) ||
            mergeNumbers.contains(value) ||
            groupOf[value] != groupOf[keep]) {
          continue;
        }
        mergeNumbers.add(value);
      }
      if (mergeNumbers.isEmpty) continue;
      used
        ..add(keep)
        ..addAll(mergeNumbers);
      result.add(
        VocabMergeSuggestion(
          keepId: flat[keep - 1].id,
          mergeIds: [for (final n in mergeNumbers) flat[n - 1].id],
          reason: (raw['reason'] as String? ?? '').trim(),
        ),
      );
    }
    return result;
  }

  static Map<String, dynamic> _decodeObject(String reply) {
    var text = reply.trim();
    if (text.startsWith('```')) {
      text = text
          .replaceFirst(RegExp(r'^```(?:json)?\s*'), '')
          .replaceFirst(RegExp(r'\s*```$'), '');
    }
    final decoded = jsonDecode(text);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Expected a JSON object.');
    }
    return decoded;
  }
}

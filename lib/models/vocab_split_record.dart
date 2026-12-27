/// A record of one sense split off a saved word as a new word of its own
/// (#478): *Split off another sense…*, a new word an AI chat suggests from a
/// word, or *Copy as new word*. Kept per word pair, synced as a `split`
/// record (`docs/sync/records.md`), so the split can be undone and later merge
/// suggestions leave the two words apart.
library;

import 'saved_time.dart';

/// A word and meaning, with its reading and other forms when it has them:
/// what an AI suggested for the new word, or what the learner saved.
class SplitSense {
  const SplitSense({
    required this.word,
    required this.meaning,
    this.reading = '',
    this.forms = const {},
  });

  /// The names of the forms a sense keeps in [forms], as
  /// `VocabSource.formFields` names them, in the word editor's order: those
  /// a split sense can read or write differently (はし is 橋 or 箸; the
  /// kanji 行 is コウ for "go" and ギョウ for "carry out").
  static const formFields = [
    'onyomi',
    'kunyomi',
    'simplified',
    'traditional',
    'hanja',
    'kanji',
    'variants',
    'pinyin',
    'jyutping',
    'zhuyin',
  ];

  final String word;
  final String meaning;

  /// Empty when the sense has no reading of its own.
  final String reading;

  /// Its other forms by [formFields] name, those with text only.
  final Map<String, String> forms;

  /// The form [field] (a [formFields] name); empty when it has none.
  String formOf(String field) => forms[field] ?? '';

  /// Whether this sense has the same word, meaning and reading as [other],
  /// whatever their other forms.
  bool sameWordAs(SplitSense other) =>
      other.word == word &&
      other.meaning == meaning &&
      other.reading == reading;

  /// This sense without its reading.
  SplitSense withoutReading() =>
      SplitSense(word: word, meaning: meaning, forms: forms);

  Map<String, dynamic> toJson() => {
    'word': word,
    'meaning': meaning,
    if (reading.isNotEmpty) 'reading': reading,
    if (forms.isNotEmpty) 'forms': forms,
  };

  factory SplitSense.fromJson(Map<String, dynamic> json) => SplitSense(
    word: json['word'] as String? ?? '',
    meaning: json['meaning'] as String? ?? '',
    reading: json['reading'] as String? ?? '',
    forms: _textsOf(json['forms']),
  );

  @override
  bool operator ==(Object other) =>
      other is SplitSense &&
      sameWordAs(other) &&
      other.forms.length == forms.length &&
      forms.entries.every((entry) => other.forms[entry.key] == entry.value);

  @override
  int get hashCode => Object.hash(
    word,
    meaning,
    reading,
    Object.hashAllUnordered(
      forms.entries.map((entry) => Object.hash(entry.key, entry.value)),
    ),
  );
}

/// What the learner changed on the word split from, after the split
/// (`SplitUpdateDialog`): its meaning, reading, other forms and
/// text-to-speech before and after, and the examples moved to the new word, which it no longer has.
/// Undoing the split puts back the fields not edited since, and the
/// examples.
class SplitOriginalUpdate {
  const SplitOriginalUpdate({
    required this.before,
    required this.after,
    this.ttsBefore,
    this.ttsAfter,
    this.detailsBefore = const {},
    this.detailsAfter = const {},
    this.movedSentenceIds = const [],
  });

  /// The names of the other details of the original the update can change,
  /// in [detailsBefore] and [detailsAfter]: its part of speech, the
  /// front hint of both directions, and each direction's own front hint.
  static const detailFields = [
    'pos',
    'hint',
    'targetToNativeHint',
    'nativeToTargetHint',
  ];

  /// The original's word, meaning, reading and other forms before the first
  /// update and after the last.
  final SplitSense before;
  final SplitSense after;

  /// Its text-to-speech text before and after; null for none.
  final String? ttsBefore;
  final String? ttsAfter;

  /// Its other details ([detailFields]) before and after, those with text
  /// only.
  final Map<String, String> detailsBefore;
  final Map<String, String> detailsAfter;

  /// The examples removed from the original, kept on the new word.
  final List<String> movedSentenceIds;

  /// This update with [before] and [after] changed by [change].
  SplitOriginalUpdate mapSenses(SplitSense Function(SplitSense sense) change) =>
      SplitOriginalUpdate(
        before: change(before),
        after: change(after),
        ttsBefore: ttsBefore,
        ttsAfter: ttsAfter,
        detailsBefore: detailsBefore,
        detailsAfter: detailsAfter,
        movedSentenceIds: movedSentenceIds,
      );

  Map<String, dynamic> toJson() => {
    'before': before.toJson(),
    'after': after.toJson(),
    'ttsBefore': ?ttsBefore,
    'ttsAfter': ?ttsAfter,
    if (detailsBefore.isNotEmpty) 'detailsBefore': detailsBefore,
    if (detailsAfter.isNotEmpty) 'detailsAfter': detailsAfter,
    if (movedSentenceIds.isNotEmpty) 'movedSentenceIds': movedSentenceIds,
  };

  factory SplitOriginalUpdate.fromJson(Map<String, dynamic> json) =>
      SplitOriginalUpdate(
        before: SplitSense.fromJson(
          Map<String, dynamic>.from(json['before'] as Map),
        ),
        after: SplitSense.fromJson(
          Map<String, dynamic>.from(json['after'] as Map),
        ),
        ttsBefore: json['ttsBefore'] as String?,
        ttsAfter: json['ttsAfter'] as String?,
        detailsBefore: _textsOf(json['detailsBefore']),
        detailsAfter: _textsOf(json['detailsAfter']),
        movedSentenceIds: [
          for (final id in json['movedSentenceIds'] as List? ?? const [])
            id as String,
        ],
      );
}

/// The non-empty texts of [json], a map of names to texts, or none.
Map<String, String> _textsOf(Object? json) => {
  for (final MapEntry(:key, :value) in (json is Map ? json : const {}).entries)
    if (value is String && value.isNotEmpty) key as String: value,
};

/// One split: the word it was split from, the new word saved, and how.
/// Its scope is the pair of words, and through their lessons a language;
/// it syncs as one record per split.
class VocabSplitRecord {
  const VocabSplitRecord({
    required this.id,
    required this.createdAt,
    required this.source,
    required this.originalId,
    required this.original,
    required this.newId,
    required this.lessonId,
    required this.saved,
    this.suggested,
    this.addedSentenceIds = const [],
    this.originalUpdate,
  });

  /// [source] of a sense an AI suggested.
  static const sourceAi = 'ai';

  /// [source] of a word copied and typed in by hand.
  static const sourceManual = 'manual';

  final String id;
  final DateTime createdAt;

  /// [sourceAi] or [sourceManual].
  final String source;

  /// The id of the word split from, and its word, meaning and reading then.
  final String originalId;
  final SplitSense original;

  /// The id of the new word, and the lesson it was saved in.
  final String newId;
  final String lessonId;

  /// The new word as the learner saved it.
  final SplitSense saved;

  /// The sense as the AI suggested it; null when typed in by hand.
  final SplitSense? suggested;

  /// The ids of the example sentences the split added to the Sentence
  /// Pool, new there with the new word. Undo removes those no other word
  /// uses. Examples copied from the original are not listed: the original
  /// still has them.
  final List<String> addedSentenceIds;

  /// What the learner changed on the original after the split, if anything.
  final SplitOriginalUpdate? originalUpdate;

  /// This record with [update] in place of [originalUpdate].
  VocabSplitRecord withOriginalUpdate(SplitOriginalUpdate update) =>
      VocabSplitRecord(
        id: id,
        createdAt: createdAt,
        source: source,
        originalId: originalId,
        original: original,
        newId: newId,
        lessonId: lessonId,
        saved: saved,
        suggested: suggested,
        addedSentenceIds: addedSentenceIds,
        originalUpdate: update,
      );

  /// This record with every sense it keeps changed by [change].
  VocabSplitRecord mapSenses(SplitSense Function(SplitSense sense) change) =>
      VocabSplitRecord(
        id: id,
        createdAt: createdAt,
        source: source,
        originalId: originalId,
        original: change(original),
        newId: newId,
        lessonId: lessonId,
        saved: change(saved),
        suggested: suggested == null ? null : change(suggested!),
        addedSentenceIds: addedSentenceIds,
        originalUpdate: originalUpdate?.mapSenses(change),
      );

  bool get isAi => source == sourceAi;

  /// Whether this split is between the words [a] and [b], either way round.
  bool links(String a, String b) =>
      (originalId == a && newId == b) || (originalId == b && newId == a);

  /// "word (reading) — meaning → new word — meaning", for lists.
  String get label => '${_describe(original)} → ${_describe(saved)}';

  static String _describe(SplitSense sense) {
    final reading = sense.reading.isEmpty ? '' : ' (${sense.reading})';
    return '${sense.word}$reading — ${sense.meaning}';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'createdAt': savedTime(createdAt),
    'source': source,
    'originalId': originalId,
    'original': original.toJson(),
    'newId': newId,
    'lessonId': lessonId,
    'saved': saved.toJson(),
    if (suggested case final suggested?) 'suggested': suggested.toJson(),
    if (addedSentenceIds.isNotEmpty) 'addedSentenceIds': addedSentenceIds,
    if (originalUpdate case final update?) 'originalUpdate': update.toJson(),
  };

  factory VocabSplitRecord.fromJson(Map<String, dynamic> json) {
    final suggested = json['suggested'];
    final update = json['originalUpdate'];
    return VocabSplitRecord(
      id: json['id'] as String,
      createdAt: loadedTime(json['createdAt'] as String),
      source: json['source'] as String? ?? sourceManual,
      originalId: json['originalId'] as String,
      original: SplitSense.fromJson(
        Map<String, dynamic>.from(json['original'] as Map),
      ),
      newId: json['newId'] as String,
      lessonId: json['lessonId'] as String? ?? '',
      saved: SplitSense.fromJson(
        Map<String, dynamic>.from(json['saved'] as Map),
      ),
      suggested: suggested is Map
          ? SplitSense.fromJson(Map<String, dynamic>.from(suggested))
          : null,
      addedSentenceIds: [
        for (final id in json['addedSentenceIds'] as List? ?? const [])
          id as String,
      ],
      originalUpdate: update is Map
          ? SplitOriginalUpdate.fromJson(Map<String, dynamic>.from(update))
          : null,
    );
  }
}

/// What undoing a split would do, for its confirm dialog
/// ([AppProvider.splitUndoPreview]).
class VocabSplitUndoPreview {
  const VocabSplitUndoPreview({
    required this.found,
    required this.reviews,
    required this.edited,
    required this.examplesRemoved,
    required this.examplesKept,
    this.examplesReturned = 0,
  });

  /// Whether the new word is still saved; when not (deleted, or merged into
  /// another word), there is nothing to undo.
  final bool found;

  /// The new word's reviews, both directions, lost with it.
  final int reviews;

  /// Whether its word, meaning or reading changed since the split.
  final bool edited;

  /// Examples the split added that no other word uses: removed from the
  /// Sentence Pool.
  final int examplesRemoved;

  /// Examples the new word has that the split didn't add (linked or made
  /// since) and no other word uses: kept in the Sentence Pool.
  final int examplesKept;

  /// Examples moved off the original after the split, given back to it.
  final int examplesReturned;
}

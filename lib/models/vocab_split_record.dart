/// A record of one sense split off a saved word as a new word of its own
/// (#478): *Split off another sense…*, a new word an AI chat suggests from a
/// word, or *Copy as new word*. Kept per word pair, synced as a `split`
/// record (`docs/sync.md`), so the split can be undone and later merge
/// suggestions leave the two words apart.
library;

import 'saved_time.dart';

/// A word and meaning, with its reading when it has one: what an AI
/// suggested for the new word, or what the learner saved.
class SplitSense {
  const SplitSense({
    required this.word,
    required this.meaning,
    this.reading = '',
  });

  final String word;
  final String meaning;

  /// Empty when the sense has no reading of its own.
  final String reading;

  Map<String, dynamic> toJson() => {
    'word': word,
    'meaning': meaning,
    if (reading.isNotEmpty) 'reading': reading,
  };

  factory SplitSense.fromJson(Map<String, dynamic> json) => SplitSense(
    word: json['word'] as String? ?? '',
    meaning: json['meaning'] as String? ?? '',
    reading: json['reading'] as String? ?? '',
  );

  @override
  bool operator ==(Object other) =>
      other is SplitSense &&
      other.word == word &&
      other.meaning == meaning &&
      other.reading == reading;

  @override
  int get hashCode => Object.hash(word, meaning, reading);
}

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
  };

  factory VocabSplitRecord.fromJson(Map<String, dynamic> json) {
    final suggested = json['suggested'];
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
}

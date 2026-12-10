part of '../app_provider.dart';

/// Senses split off a word as new words (#478): recording each split,
/// undoing one, and telling merge suggestions which words were split apart.
mixin _SplitArea on _AppProviderState {
  /// Every split, newest first.
  List<VocabSplitRecord> get splitHistory => List.unmodifiable(_splitHistory);

  /// Records that [word], just saved in the lesson [lessonId], was split off
  /// [original]: from [suggestion] when an AI suggested it, else typed in by
  /// hand. [addedSentenceIds] are the examples the save added to the
  /// Sentence Pool, new there.
  Future<VocabSplitRecord> recordSplit({
    required VocabItem original,
    required VocabItem word,
    required String lessonId,
    NewWordSuggestion? suggestion,
    List<String> addedSentenceIds = const [],
  }) async {
    final record = VocabSplitRecord(
      id: const Uuid().v4(),
      createdAt: DateTime.now(),
      source: suggestion == null
          ? VocabSplitRecord.sourceManual
          : VocabSplitRecord.sourceAi,
      originalId: original.id,
      original: _senseOf(original),
      newId: word.id,
      lessonId: lessonId,
      saved: _senseOf(word),
      suggested: suggestion == null
          ? null
          : SplitSense(
              word: suggestion.word.trim(),
              meaning: suggestion.meaning.trim(),
              reading: suggestion.reading?.trim() ?? '',
            ),
      addedSentenceIds: List.unmodifiable(addedSentenceIds),
    );
    _splitHistory = [record, ..._splitHistory];
    notifyListeners();
    await StorageService.saveSplitHistory(_splitHistory);
    return record;
  }

  static SplitSense _senseOf(VocabItem vocab) => SplitSense(
    word: vocab.targetWord,
    meaning: vocab.translation,
    reading: vocab.reading,
  );

  /// Whether a split is between the words [a] and [b], either way round:
  /// merge suggestions leave such a pair apart.
  @override
  bool isSplitPair(String a, String b) =>
      a != b && _splitHistory.any((record) => record.links(a, b));

  /// [suggestion] without the words split apart from the one it keeps or
  /// from another it merges: null when nothing is left to merge.
  @override
  VocabMergeSuggestion? withoutSplitPairs(VocabMergeSuggestion suggestion) {
    final kept = <String>[];
    for (final id in suggestion.mergeIds) {
      if (isSplitPair(id, suggestion.keepId)) continue;
      if (kept.any((other) => isSplitPair(id, other))) continue;
      kept.add(id);
    }
    if (kept.isEmpty) return null;
    if (kept.length == suggestion.mergeIds.length) return suggestion;
    return VocabMergeSuggestion(
      keepId: suggestion.keepId,
      mergeIds: kept,
      reason: suggestion.reason,
    );
  }

  /// The splits of the word [vocabId], from it or into it, whose new word
  /// is still saved, newest first: those Undo can take back.
  List<VocabSplitRecord> undoableSplitsOf(String vocabId) {
    final saved = {
      for (final lesson in _lessons)
        for (final vocab in lesson.vocabularies) vocab.id,
    };
    return [
      for (final record in _splitHistory)
        if ((record.originalId == vocabId || record.newId == vocabId) &&
            saved.contains(record.newId))
          record,
    ];
  }

  /// The split that made the word [newId], if one did.
  VocabSplitRecord? splitInto(String newId) =>
      _splitHistory.where((record) => record.newId == newId).firstOrNull;

  /// What undoing [record] would do, for its confirm dialog.
  VocabSplitUndoPreview splitUndoPreview(VocabSplitRecord record) {
    final words = [
      for (final lesson in _lessons)
        for (final vocab in lesson.vocabularies)
          if (vocab.id == record.newId) vocab,
    ];
    if (words.isEmpty) {
      return const VocabSplitUndoPreview(
        found: false,
        reviews: 0,
        edited: false,
        examplesRemoved: 0,
        examplesKept: 0,
      );
    }
    final word = words.first;
    final examples = {for (final vocab in words) ...vocab.sentenceIds};
    final usedElsewhere = _sentencesUsedOutside(record.newId);
    final added = record.addedSentenceIds.toSet();
    var removed = 0;
    var kept = 0;
    for (final id in {...examples, ...added}) {
      if (usedElsewhere.contains(id) || getSentenceById(id) == null) continue;
      if (added.contains(id)) {
        removed++;
      } else {
        kept++;
      }
    }
    return VocabSplitUndoPreview(
      found: true,
      reviews:
          word.cardTargetToNative.repetitions +
          word.cardNativeToTarget.repetitions,
      edited: _senseOf(word) != record.saved,
      examplesRemoved: removed,
      examplesKept: kept,
    );
  }

  /// The ids of the sentences words other than [vocabId] use as examples.
  Set<String> _sentencesUsedOutside(String vocabId) => {
    for (final lesson in _lessons)
      for (final vocab in lesson.vocabularies)
        if (vocab.id != vocabId) ...vocab.sentenceIds,
  };

  /// Undoes the split [recordId]: the new word is removed from every lesson
  /// that has it, with its progress, and the examples the split added to
  /// the Sentence Pool go too unless another word uses them. The word split
  /// from is left as it is: it kept the examples copied to the new word.
  /// Examples the new word got since the split stay in the pool. The record
  /// is deleted, and is gone on other devices once they sync.
  ///
  /// Returns what was done, [VocabSplitUndoPreview.found] false when the new
  /// word was no longer saved (the record is deleted all the same).
  Future<VocabSplitUndoPreview> undoSplit(String recordId) async {
    final record = _splitHistory.where((r) => r.id == recordId).firstOrNull;
    if (record == null) {
      return const VocabSplitUndoPreview(
        found: false,
        reviews: 0,
        edited: false,
        examplesRemoved: 0,
        examplesKept: 0,
      );
    }
    final preview = splitUndoPreview(record);
    for (final lesson in _lessons) {
      lesson.vocabularies.removeWhere((vocab) => vocab.id == record.newId);
    }
    final usedElsewhere = _sentencesUsedOutside(record.newId);
    final orphaned = {
      for (final id in record.addedSentenceIds)
        if (!usedElsewhere.contains(id)) id,
    };
    if (orphaned.isNotEmpty) {
      _sentences.removeWhere((sentence) => orphaned.contains(sentence.id));
      await StorageService.saveSentences(_sentences);
    }
    _splitHistory = [
      for (final r in _splitHistory)
        if (r.id != recordId) r,
    ];
    await StorageService.saveSplitHistory(_splitHistory);
    await saveState();
    return preview;
  }
}

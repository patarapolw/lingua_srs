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
    forms: {
      for (final field in SplitSense.formFields)
        if (vocab.formOf(field) case final form when form.isNotEmpty)
          field: form,
    },
  );

  /// The detail [field] of [vocab] ([SplitOriginalUpdate.detailFields]).
  static String _detailOf(VocabItem vocab, String field) => switch (field) {
    'pos' => vocab.pos,
    'hint' => vocab.disambiguation,
    'targetToNativeHint' => vocab.cardTargetToNative.frontHint,
    'nativeToTargetHint' => vocab.cardNativeToTarget.frontHint,
    _ => throw ArgumentError.value(field, 'field'),
  };

  static void _setDetail(VocabItem vocab, String field, String value) {
    switch (field) {
      case 'pos':
        vocab.pos = value;
      case 'hint':
        vocab.disambiguation = value;
      case 'targetToNativeHint':
        vocab.cardTargetToNative.frontHint = value;
      case 'nativeToTargetHint':
        vocab.cardNativeToTarget.frontHint = value;
      default:
        throw ArgumentError.value(field, 'field');
    }
  }

  /// The details of [vocab] with text, by [SplitOriginalUpdate.detailFields].
  static Map<String, String> _detailsOf(VocabItem vocab) => {
    for (final field in SplitOriginalUpdate.detailFields)
      if (_detailOf(vocab, field) case final text when text.isNotEmpty)
        field: text,
  };

  /// Whether a split is between the words [a] and [b], either way round:
  /// merge suggestions leave such a pair apart.
  @override
  bool isSplitPair(String a, String b) =>
      a != b && _splitHistory.any((record) => record.links(a, b));

  /// The splits that [vocabId] is part of, through others too: a word split
  /// off the word that [vocabId] was split off counts.
  List<VocabSplitRecord> _splitFamilyOf(String vocabId) {
    final ids = {vocabId};
    final family = <VocabSplitRecord>{};
    var grew = true;
    while (grew) {
      grew = false;
      for (final record in _splitHistory) {
        if (!ids.contains(record.originalId) && !ids.contains(record.newId)) {
          continue;
        }
        if (!family.add(record)) continue;
        ids.addAll([record.originalId, record.newId]);
        grew = true;
      }
    }
    return family.toList();
  }

  /// The words split apart from [vocabId], as they are saved now: what the
  /// AI is told not to suggest as a new word again (#478). Those deleted
  /// since are left out.
  @override
  List<SplitSense> splitSensesOf(String vocabId) {
    final ids = {
      for (final record in _splitFamilyOf(vocabId)) ...[
        record.originalId,
        record.newId,
      ],
    }..remove(vocabId);
    if (ids.isEmpty) return const [];
    return [
      for (final lesson in _lessons)
        for (final vocab in lesson.vocabularies)
          if (ids.remove(vocab.id)) _senseOf(vocab),
    ];
  }

  /// Whether [suggestion], made for the word [vocabId], is one of the words
  /// split apart from it that is still saved: with its word and meaning now,
  /// or those the AI suggested it with.
  @override
  bool isSplitOff(String vocabId, NewWordSuggestion suggestion) {
    String key(String word, String meaning) =>
        '${word.trim()}\n${meaning.trim().toLowerCase()}';
    final wanted = key(suggestion.word, suggestion.meaning);
    if (splitSensesOf(vocabId).any((s) => key(s.word, s.meaning) == wanted)) {
      return true;
    }
    return _splitFamilyOf(vocabId).any(
      (record) =>
          record.newId != vocabId &&
          record.suggested != null &&
          key(record.suggested!.word, record.suggested!.meaning) == wanted &&
          _lessons.any(
            (lesson) => lesson.vocabularies.any((v) => v.id == record.newId),
          ),
    );
  }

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
    final returned = _examplesToReturn(record);
    var removed = 0;
    var kept = 0;
    for (final id in {...examples, ...added}) {
      if (usedElsewhere.contains(id) || getSentenceById(id) == null) continue;
      if (returned.contains(id)) continue;
      if (added.contains(id)) {
        removed++;
      } else {
        kept++;
      }
    }
    return VocabSplitUndoPreview(
      found: true,
      reviews: word.repetitions,
      edited: !_senseOf(word).sameWordAs(record.saved),
      examplesRemoved: removed,
      examplesKept: kept,
      examplesReturned: returned.length,
    );
  }

  /// The entries of the word split from in [record], in every lesson.
  List<VocabItem> _originalsOf(VocabSplitRecord record) => [
    for (final lesson in _lessons)
      for (final vocab in lesson.vocabularies)
        if (vocab.id == record.originalId) vocab,
  ];

  /// The word split from in [record] and its lesson, with the new word as
  /// it is now, when both are still saved: what [SplitUpdateDialog]
  /// changes, and what it shows of the new word.
  @override
  ({VocabItem vocab, Lesson lesson, VocabItem newWord})? splitOriginal(
    VocabSplitRecord record,
  ) {
    if (splitInto(record.newId) == null) return null;
    VocabItem? original;
    Lesson? lessonOf;
    VocabItem? newWord;
    for (final lesson in _lessons) {
      for (final vocab in lesson.vocabularies) {
        if (vocab.id == record.originalId && original == null) {
          original = vocab;
          lessonOf = lesson;
        }
        if (vocab.id == record.newId) newWord ??= vocab;
      }
    }
    if (original == null || newWord == null) return null;
    return (vocab: original, lesson: lessonOf!, newWord: newWord);
  }

  /// The examples moved off the original after [record]'s split that undo
  /// gives back: still in the pool, and the original still saved.
  Set<String> _examplesToReturn(VocabSplitRecord record) {
    final moved = record.originalUpdate?.movedSentenceIds ?? const [];
    if (moved.isEmpty || _originalsOf(record).isEmpty) return const {};
    return {
      for (final id in moved)
        if (getSentenceById(id) != null) id,
    };
  }

  /// The examples [SplitUpdateDialog] offers to move from the original of
  /// [record] to its new word: those both have, in the original's order.
  @override
  List<Sentence> examplesSharedBy(VocabSplitRecord record) {
    final originals = _originalsOf(record);
    final newWords = [
      for (final lesson in _lessons)
        for (final vocab in lesson.vocabularies)
          if (vocab.id == record.newId) vocab,
    ];
    if (originals.isEmpty || newWords.isEmpty) return const [];
    final onNew = {for (final vocab in newWords) ...vocab.sentenceIds};
    return [
      for (final id in {for (final vocab in originals) ...vocab.sentenceIds})
        if (onNew.contains(id)) ?getSentenceById(id),
    ];
  }

  /// The splits whose original is [vocabId] and whose new word is still
  /// saved, newest first: those *Update after split…* offers.
  List<VocabSplitRecord> updatableSplitsOf(String vocabId) => [
    for (final record in undoableSplitsOf(vocabId))
      if (record.originalId == vocabId) record,
  ];

  /// Changes the word split from in [record] after the split, as the
  /// learner chose in [SplitUpdateDialog] (#478): its [meaning], [reading]
  /// and other [forms] (by [SplitSense.formFields] name; a form left out
  /// stays), its other [details] (by [SplitOriginalUpdate.detailFields]
  /// name, the same way), in each entry that still has the ones shown, its
  /// text-to-speech text [ttsText], and the examples [move] removed from it
  /// (the new word keeps them). The record keeps what changed, for undo.
  /// [newWordDetails] are set on the new word, as its hint; undo needs no
  /// record of them, since it removes the word.
  Future<void> updateOriginalAfterSplit(
    String recordId, {
    required String meaning,
    required String reading,
    Map<String, String> forms = const {},
    Map<String, String> details = const {},
    String? ttsText,
    List<String> move = const [],
    Map<String, String> newWordDetails = const {},
  }) async {
    final index = _splitHistory.indexWhere((r) => r.id == recordId);
    if (index < 0) return;
    final record = _splitHistory[index];
    final originals = _originalsOf(record);
    if (originals.isEmpty) return;
    final shown = originals.first;
    final before = _senseOf(shown);
    final ttsBefore = shown.ttsText;
    final detailsBefore = _detailsOf(shown);
    final moving = move.toSet();
    _changeEntries(
      originals,
      meaning: meaning,
      reading: reading,
      forms: forms,
      details: details,
      ttsText: ttsText,
      move: moving,
    );
    if (newWordDetails.isNotEmpty) {
      final newWord = splitOriginal(record)?.newWord;
      for (final MapEntry(key: field, :value) in newWordDetails.entries) {
        if (newWord != null && _detailOf(newWord, field) != value) {
          _setDetail(newWord, field, value);
        }
      }
    }
    final previous = record.originalUpdate;
    final update = SplitOriginalUpdate(
      before: previous?.before ?? before,
      after: _senseOf(shown),
      ttsBefore: previous == null ? ttsBefore : previous.ttsBefore,
      ttsAfter: shown.ttsText,
      detailsBefore: previous == null ? detailsBefore : previous.detailsBefore,
      detailsAfter: _detailsOf(shown),
      movedSentenceIds: {...?previous?.movedSentenceIds, ...moving}.toList(),
    );
    _splitHistory = [..._splitHistory]
      ..[index] = record.withOriginalUpdate(update);
    await StorageService.saveSplitHistory(_splitHistory);
    await saveState();
  }

  /// Changes the saved word [vocab] as the learner chose in
  /// [SplitUpdateDialog], opened from its AI chat (#702), as
  /// [updateOriginalAfterSplit] changes a word split from: in each lesson
  /// that has it, where it is as it was here.
  Future<void> updateWord(
    VocabItem vocab, {
    required String meaning,
    required String reading,
    Map<String, String> forms = const {},
    Map<String, String> details = const {},
    String? ttsText,
  }) async {
    _changeEntries(
      [
        vocab,
        for (final lesson in _lessons)
          for (final entry in lesson.vocabularies)
            if (entry.id == vocab.id && !identical(entry, vocab)) entry,
      ],
      meaning: meaning,
      reading: reading,
      forms: forms,
      details: details,
      ttsText: ttsText,
    );
    await saveState();
  }

  /// Changes [originals], the entries of one word, the one shown to the
  /// learner first: each where it has the text that one had. The examples
  /// [move] are removed from them.
  void _changeEntries(
    List<VocabItem> originals, {
    required String meaning,
    required String reading,
    required Map<String, String> forms,
    required Map<String, String> details,
    required String? ttsText,
    Set<String> move = const {},
  }) {
    final shown = originals.first;
    final before = _senseOf(shown);
    final detailsBefore = _detailsOf(shown);
    for (final vocab in originals) {
      if (vocab.translation == before.meaning) vocab.translation = meaning;
      if (vocab.reading == before.reading) vocab.reading = reading;
      for (final MapEntry(key: field, :value) in forms.entries) {
        if (vocab.formOf(field) == before.formOf(field)) {
          vocab.setForm(field, value);
        }
      }
      // Its marking of them stays, unused, for undo to find.
      vocab.sentenceIds = [
        for (final id in vocab.sentenceIds)
          if (!move.contains(id)) id,
      ];
    }
    for (final MapEntry(key: field, :value) in details.entries) {
      if (field == 'pos') {
        // Each entry has its own.
        for (final vocab in originals) {
          if (vocab.pos == (detailsBefore[field] ?? '')) vocab.pos = value;
        }
      } else if (_detailOf(shown, field) != value) {
        // Shared by every entry of the word.
        _setDetail(shown, field, value);
      }
    }
    // Shared by every entry of the word.
    if (shown.ttsText != ttsText) shown.ttsText = ttsText;
  }

  /// Puts back on the original what [record]'s update changed: the examples
  /// moved off it, and its meaning, reading, other forms, text-to-speech and
  /// other details where they
  /// are still as the update left them.
  void _revertOriginalUpdate(VocabSplitRecord record) {
    final update = record.originalUpdate;
    if (update == null) return;
    final returned = _examplesToReturn(record);
    final originals = _originalsOf(record);
    for (final vocab in originals) {
      if (vocab.translation == update.after.meaning) {
        vocab.translation = update.before.meaning;
      }
      if (vocab.reading == update.after.reading) {
        vocab.reading = update.before.reading;
      }
      for (final field in SplitSense.formFields) {
        final after = update.after.formOf(field);
        final before = update.before.formOf(field);
        if (after != before && vocab.formOf(field) == after) {
          vocab.setForm(field, before);
        }
      }
      for (final id in update.movedSentenceIds) {
        if (returned.contains(id) && !vocab.sentenceIds.contains(id)) {
          vocab.sentenceIds = [...vocab.sentenceIds, id];
        }
      }
    }
    final shown = originals.firstOrNull;
    if (shown != null && shown.ttsText == update.ttsAfter) {
      shown.ttsText = update.ttsBefore;
    }
    for (final field in SplitOriginalUpdate.detailFields) {
      final after = update.detailsAfter[field] ?? '';
      final before = update.detailsBefore[field] ?? '';
      if (after == before) continue;
      for (final vocab in field == 'pos' ? originals : [?shown]) {
        if (_detailOf(vocab, field) == after) {
          _setDetail(vocab, field, before);
        }
      }
    }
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
  /// from kept the examples copied to the new word; those moved off it since
  /// ([updateOriginalAfterSplit]) come back, as do its meaning, reading and
  /// text-to-speech where they are as that update left them.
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
    _revertOriginalUpdate(record);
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

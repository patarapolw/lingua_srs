part of '../app_provider.dart';

/// Words grouped across lessons, merging them and undoing a merge.
mixin _MergeArea on _AppProviderState {
  /// The language of [record]: that of the lessons its merged words came
  /// from, or of the lessons its surviving word is in. Null when none of
  /// them is left.
  String? mergeLanguage(VocabMergeRecord record) {
    final byId = {for (final lesson in _lessons) lesson.id: lesson};
    for (final entry in record.entries) {
      final lesson = byId[entry.lessonId];
      if (lesson != null) return lesson.languageKey;
    }
    for (final lesson in _lessons) {
      if (lesson.vocabularies.any((v) => v.id == record.survivorId)) {
        return lesson.languageKey;
      }
    }
    return null;
  }

  /// The newest merge of [activeLanguage], which Undo takes back: merges
  /// in other languages are theirs to undo. Null when there is none.
  VocabMergeRecord? get lastMerge {
    final language = activeLanguage;
    if (language == null) return null;
    for (final record in _mergeHistory) {
      if (mergeLanguage(record) == language) return record;
    }
    return null;
  }

  // ---------------------------------------------------------------- merging

  /// Every distinct word, with the lessons it is in. Only the words of
  /// [activeLanguage]: the same characters can be another word in another
  /// language, so words are never listed, compared or merged across
  /// languages.
  @override
  List<VocabGroup> get vocabGroups => vocabGroupsOf();

  /// [vocabGroups], only of the words whose id is in [ids] when given.
  @override
  List<VocabGroup> vocabGroupsOf([Set<String>? ids]) =>
      _vocabGroupsIn(activeLessons, ids);

  /// Every distinct word of [lessons], with the lessons it is in; only the
  /// words whose id is in [ids] when not null.
  @override
  List<VocabGroup> _vocabGroupsIn(Iterable<Lesson> lessons, Set<String>? ids) {
    final byId = <String, VocabGroup>{};
    for (final lesson in lessons) {
      for (final vocab in lesson.vocabularies) {
        if (ids != null && !ids.contains(vocab.id)) continue;
        final group = byId.putIfAbsent(
          vocab.id,
          () => VocabGroup(
            id: vocab.id,
            entry: vocab,
            reviews:
                vocab.cardTargetToNative.repetitions +
                vocab.cardNativeToTarget.repetitions,
            language: lesson.targetLanguage,
          ),
        );
        if (!group.lessonTitles.contains(lesson.displayTitle)) {
          group.lessonTitles.add(lesson.displayTitle);
        }
      }
    }
    return byId.values.toList();
  }

  /// Makes every vocab in [absorbedIds] part of [survivorId]. Returns null when
  /// there was nothing to merge.
  @override
  Future<VocabMergeRecord?> mergeVocab({
    required String survivorId,
    required Iterable<String> absorbedIds,
    String source = 'manual',
    String reason = '',
  }) async {
    final absorbed = absorbedIds.where((id) => id != survivorId).toSet();
    if (absorbed.isEmpty) return null;
    final entries = [
      for (final lesson in _lessons)
        for (final vocab in lesson.vocabularies) MapEntry(lesson, vocab),
    ];
    final survivor = entries
        .map((e) => e.value)
        .where((v) => v.id == survivorId)
        .firstOrNull;
    if (survivor == null) {
      throw ArgumentError.value(
        survivorId,
        'survivorId',
        'Unknown vocabulary.',
      );
    }

    final snapshots = [
      for (final e in entries)
        if (absorbed.contains(e.value.id))
          MergedEntrySnapshot(
            lessonId: e.key.id,
            targetWord: e.value.targetWord,
            translation: e.value.translation,
            sectionPath: List.of(e.value.effectiveSectionPath),
            previousId: e.value.id,
            previousIdIsExplicit: e.value.idIsExplicit,
            previousShared: e.value.shared.toJson(),
          ),
    ];
    if (snapshots.isEmpty) return null;

    final shared = survivor.shared;
    final survivorBefore = shared.toJson();
    final folded = <SharedVocab>{};
    final labels = <String>{};
    for (final e in entries) {
      final entry = e.value;
      if (!absorbed.contains(entry.id)) continue;
      labels.add('${entry.targetWord} — ${entry.translation}');
      if (folded.add(entry.shared)) {
        for (final field in SharedVocab.detailFields) {
          shared.mergeImport(field, entry.shared.valueOf(field));
        }
      }
      if (!entry.mergedFromIds.contains(entry.id)) {
        entry.mergedFromIds.add(entry.id);
      }
      entry
        ..id = survivor.id
        ..idIsExplicit = true
        ..shared = shared;
    }

    if (_moveAiDiscussions(absorbed, survivor.id)) {
      await StorageService.saveAiDiscussions(_aiDiscussions);
    }

    final record = VocabMergeRecord(
      id: const Uuid().v4(),
      createdAt: DateTime.now(),
      survivorId: survivor.id,
      label:
          '${labels.join('; ')} → ${survivor.targetWord} — ${survivor.translation}',
      source: source,
      reason: reason,
      survivorBefore: survivorBefore,
      survivorAfter: shared.toJson(),
      entries: snapshots,
    );
    _mergeHistory = [record, ..._mergeHistory].take(_maxMergeHistory).toList();
    await StorageService.saveMergeHistory(_mergeHistory);
    await saveState();
    return record;
  }

  /// Undo is last-in-first-out: only the newest record can be undone.
  Future<VocabMergeUndoResult> undoMerge(String recordId) async {
    final index = _mergeHistory.indexWhere((r) => r.id == recordId);
    if (index < 0) return const VocabMergeUndoResult(restored: 0, missing: 0);
    final record = _mergeHistory[index];
    // Merges are undone newest first within a language; a newer merge in
    // another language touches other words.
    final language = mergeLanguage(record);
    final newerHere = _mergeHistory
        .take(index)
        .any((newer) => language == null || mergeLanguage(newer) == language);
    if (newerHere) throw StateError('Undo the newer merges first.');

    final restoredShared = <String, SharedVocab>{};
    final unmatched = [...record.entries];
    var restored = 0;
    for (final lesson in _lessons) {
      for (final entry in lesson.vocabularies) {
        if (entry.id != record.survivorId) continue;
        final i = unmatched.indexWhere((s) => s.matches(lesson.id, entry));
        if (i < 0) continue;
        final snapshot = unmatched.removeAt(i);
        entry.mergedFromIds.remove(snapshot.previousId);
        entry
          ..id = snapshot.previousId
          ..idIsExplicit = snapshot.previousIdIsExplicit
          ..shared = restoredShared.putIfAbsent(
            snapshot.previousId,
            () => SharedVocab.fromJson(snapshot.previousShared),
          );
        restored++;
      }
    }

    // Put the survivor's details back, but only fields nobody edited since.
    final survivor = _lessons
        .expand((l) => l.vocabularies)
        .where((v) => v.id == record.survivorId)
        .firstOrNull;
    if (survivor != null) {
      final before = SharedVocab.fromJson(record.survivorBefore);
      final after = SharedVocab.fromJson(record.survivorAfter);
      for (final field in SharedVocab.detailFields) {
        if (survivor.shared.valueOf(field) == after.valueOf(field)) {
          survivor.shared.restoreField(field, before);
        }
      }
    }

    _mergeHistory = [..._mergeHistory]..removeAt(index);
    await StorageService.saveMergeHistory(_mergeHistory);
    await saveState();
    return VocabMergeUndoResult(restored: restored, missing: unmatched.length);
  }
}

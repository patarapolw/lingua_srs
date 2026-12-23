part of '../app_provider.dart';

/// What deleting lessons and words leaves behind: offering it for removal
/// when deleting, finding it later (Settings → Storage) with the other
/// sentences no word uses, and keeping the language of the sentences that
/// stay.
mixin _CleanupArea on _AppProviderState {
  /// Clears the romanized readings saved on words that should have none
  /// (들다 "deulda", which an AI gave before #586), in every lesson: a word
  /// with one is missed as a duplicate of the same word without it. Only the
  /// reading goes; progress, notes and the word's chats stay. The splits
  /// that keep such a reading lose it too, or undoing one would call its
  /// word edited, or bring the reading back.
  ///
  /// Once, for the library from before the fix: a romanization the learner
  /// writes later is theirs.
  Future<void> _clearRomanizedReadingsOnce() async {
    if (await StorageService.loadRomanizedReadingsCleared()) return;
    final languageOf = <String, LanguageSupport>{};
    var cleared = false;
    for (final lesson in _lessons) {
      final support = LanguageSupport.of(lesson.targetLanguage);
      for (final vocab in lesson.vocabularies) {
        languageOf[vocab.id] = support;
        if (!support.isRomanized(vocab.reading)) continue;
        vocab.reading = '';
        cleared = true;
      }
    }
    if (cleared) await StorageService.saveLessons(_lessons);

    var splitsCleared = false;
    final splits = [
      for (final record in _splitHistory)
        record.mapSenses((sense) {
          final support =
              languageOf[record.newId] ?? languageOf[record.originalId];
          if (support == null || !support.isRomanized(sense.reading)) {
            return sense;
          }
          splitsCleared = true;
          return sense.withoutReading();
        }),
    ];
    if (splitsCleared) {
      _splitHistory = splits;
      await StorageService.saveSplitHistory(_splitHistory);
    }
    await StorageService.saveRomanizedReadingsCleared();
  }

  /// The sentences and AI chats that deleting the lessons [lessonIds] would
  /// leave behind. See [LeftoverData.ofDeletion].
  Leftovers leftoversOfLessons(Set<String> lessonIds) =>
      _leftoversOf(deletedLessonIds: lessonIds);

  /// [leftoversOfLessons] for the lessons the list shows in [folderPath].
  Leftovers leftoversOfLessonGroup(List<String> folderPath) =>
      leftoversOfLessons(_lessonIdsInGroup(folderPath));

  /// What deleting the section [sectionPath] of the lesson [lessonId] would
  /// leave behind.
  Leftovers leftoversOfSection(String lessonId, List<String> sectionPath) {
    final lesson = _lessons.firstWhere((l) => l.id == lessonId);
    return _leftoversOf(deletedVocab: _vocabInSection(lesson, sectionPath));
  }

  /// What deleting the entry [vocab] from its lesson would leave behind.
  Leftovers leftoversOfVocab(VocabItem vocab) =>
      _leftoversOf(deletedVocab: [vocab]);

  /// [leftoversOfVocab] for deleting [vocab] from every lesson that has it.
  Leftovers leftoversOfVocabEverywhere(VocabItem vocab) =>
      _leftoversOf(deletedVocab: _copiesOf(vocab));

  /// What is already left behind: sentences of lessons that are gone and
  /// that no word uses, and chats about words or lessons that are gone. See
  /// [LeftoverData.orphaned].
  Leftovers get orphanedData => LeftoverData.orphaned(
    lessons: _lessons,
    sentences: _sentences,
    aiDiscussions: _aiDiscussions,
  );

  /// The sentences no word uses that [orphanedData] leaves out: of lessons
  /// that are still there, and added by hand. See [LeftoverData.unlinked].
  UnlinkedSentences get unlinkedSentences =>
      LeftoverData.unlinked(lessons: _lessons, sentences: _sentences);

  /// Removes what [orphanedData] finds now: its sentences when [sentences],
  /// its chats when [chats]. Also removes what [unlinkedSentences] finds now:
  /// its sentences of lessons when [unlinkedOfLessons], and those added by
  /// hand when [unlinkedByHand]; both are kept by default.
  Future<void> removeOrphanedData({
    bool sentences = true,
    bool chats = true,
    bool unlinkedOfLessons = false,
    bool unlinkedByHand = false,
  }) async {
    final orphaned = orphanedData;
    final unlinked = unlinkedOfLessons || unlinkedByHand
        ? unlinkedSentences
        : UnlinkedSentences.none;
    final removed = await _removeLeftovers(
      Leftovers(
        sentenceIds: {
          if (sentences) ...orphaned.sentenceIds,
          if (unlinkedOfLessons) ...unlinked.ofLessons.sentenceIds,
          if (unlinkedByHand) ...unlinked.byHand.sentenceIds,
        },
        discussionIds: orphaned.discussionIds,
      ),
      sentences: true,
      chats: chats,
    );
    if (removed) await saveState();
  }

  @override
  Leftovers _leftoversOf({
    Set<String> deletedLessonIds = const {},
    Iterable<VocabItem> deletedVocab = const [],
  }) => LeftoverData.ofDeletion(
    lessons: _lessons,
    sentences: _sentences,
    aiDiscussions: _aiDiscussions,
    deletedLessonIds: deletedLessonIds,
    deletedVocab: deletedVocab,
  );

  /// Takes the sentences of [leftovers] out of the pool when [sentences], and
  /// deletes its chats when [chats]. Saves the chats; the caller saves the
  /// sentences with [saveState]. Returns whether any sentence was removed.
  @override
  Future<bool> _removeLeftovers(
    Leftovers leftovers, {
    required bool sentences,
    required bool chats,
  }) async {
    var removedSentences = false;
    if (sentences && leftovers.sentenceIds.isNotEmpty) {
      final before = _sentences.length;
      _sentences.removeWhere(
        (sentence) => leftovers.sentenceIds.contains(sentence.id),
      );
      removedSentences = _sentences.length != before;
    }
    if (chats && leftovers.discussionIds.isNotEmpty) {
      var removedChats = false;
      for (final id in leftovers.discussionIds) {
        if (_aiDiscussions.remove(id) != null) removedChats = true;
      }
      if (removedChats) {
        await StorageService.saveAiDiscussions(_aiDiscussions);
        if (!removedSentences) notifyListeners();
      }
    }
    return removedSentences;
  }

  /// Before the lessons [deletedLessonIds] are deleted, saves the language of
  /// the sentences they leave with no lesson to tell it: those no word that
  /// stays uses, and that came with no lesson that stays. Without it such a
  /// sentence would fall back to the language its script suggests, or to the
  /// first lesson's, and could show in another language's pool. The sentence
  /// keeps its [Sentence.lessonId]; re-importing the lesson finds it by its
  /// text, as any duplicate.
  @override
  void _keepLanguageOfSentences(Set<String> deletedLessonIds) {
    final byUse = <String, String>{};
    final byLesson = <String, String>{};
    final usedAfter = <String>{};
    final lessonsAfter = <String>{};
    for (final lesson in _lessons) {
      final deleted = deletedLessonIds.contains(lesson.id);
      // From the key, as the pools are split ([_sentenceLanguages]).
      final code = Lesson.languageCodeOf(lesson.languageKey);
      if (deleted) {
        byLesson[lesson.id] = code;
      } else {
        lessonsAfter.add(lesson.id);
      }
      for (final vocab in lesson.vocabularies) {
        for (final id in vocab.sentenceIds) {
          if (deleted) {
            byUse.putIfAbsent(id, () => code);
          } else {
            usedAfter.add(id);
          }
        }
      }
    }
    for (final sentence in _sentences) {
      if (sentence.language != null ||
          usedAfter.contains(sentence.id) ||
          lessonsAfter.contains(sentence.lessonId)) {
        continue;
      }
      final code = byUse[sentence.id] ?? byLesson[sentence.lessonId];
      if (code != null) sentence.language = code;
    }
  }
}

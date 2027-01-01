part of '../app_provider.dart';

/// Editing, deleting and resetting words and cards.
mixin _VocabArea on _AppProviderState {
  /// The words of lessons in [languageKey] (as the language switch keeps
  /// them apart, [Lesson.languageKey]), each once.
  Iterable<VocabItem> _wordsIn(String languageKey) {
    final seen = <String>{};
    return [
      for (final lesson in _lessons)
        if (lesson.languageKey == languageKey)
          for (final vocab in lesson.vocabularies)
            if (seen.add(vocab.id)) vocab,
    ];
  }

  /// The words in lessons of [languageKey] written with the character of
  /// [entry], in the word itself or in another form of it (食べる, and すし
  /// for 寿 when its kanji is 寿司), for the back of the character's card.
  /// Entries of characters are left out.
  @override
  List<VocabItem> wordsUsingCharacter(VocabItem entry, String languageKey) {
    final character = entry.targetWord.trim();
    if (character.isEmpty) return const [];
    final support = LanguageSupport.of(languageKey);
    return [
      for (final vocab in _wordsIn(languageKey))
        if (!vocab.isCharacterEntryIn(support) &&
            [
              vocab.targetWord,
              vocab.kanji,
              vocab.hanja,
              vocab.simplified,
              vocab.traditional,
              vocab.variants,
            ].any((form) => form.contains(character)))
          vocab,
    ];
  }

  /// [character] with every reading the words in lessons of [languageKey]
  /// give it, after the ones it has: 行 of 银行 (háng) also has xíng when
  /// 行人 is in a lesson. Lessons of other languages never count.
  WordCharacter withReadingsInLessons(
    WordCharacter character,
    String languageKey,
  ) {
    final support = LanguageSupport.of(languageKey);
    final same = [
      for (final vocab in _wordsIn(languageKey))
        if ([
          vocab.targetWord,
          vocab.kanji,
          vocab.hanja,
        ].any((form) => form.contains(character.character)))
          for (final other in vocab.charactersIn(support))
            if (other.character == character.character) other,
    ];
    return character.withOthers(
      readings: [
        for (final other in same)
          if (other.reading.isNotEmpty) other.reading,
      ],
      kunyomi: [
        for (final other in same)
          if (other.kunyomi.isNotEmpty) other.kunyomi,
      ],
    );
  }

  /// The entry that already studies [character] in lessons of [languageKey],
  /// or null. In a language whose characters are words
  /// ([LanguageSupport.charactersAreWords]), one in any section counts.
  VocabItem? characterEntry(String character, String languageKey) {
    final support = LanguageSupport.of(languageKey);
    final anySection = support.charactersAreWords;
    return _wordsIn(languageKey)
        .where(
          (vocab) =>
              vocab.targetWord.trim() == character &&
              (anySection || vocab.isCharacterEntryIn(support)),
        )
        .firstOrNull;
  }

  @override
  List<VocabItem> getDuplicateFrontVocabularies(
    VocabItem vocab,
    CardDirection direction, {
    String? language,
  }) {
    // Reviews are per language, so only cards of lessons the language switch
    // shows as the same language ([Lesson.languageKey]) can be mixed up
    // (#466). Without a language, nor a lesson holding [vocab], every
    // lesson counts.
    final targetLanguage = language ?? _lessonOfVocab(vocab)?.targetLanguage;
    final languageKey = targetLanguage == null
        ? null
        : Lesson.languageKeyOf(targetLanguage);
    // Cards with the same kind of front ([CardDirection.front]) are mixed
    // up, whatever they ask for: a reading card's front is the word, or its
    // meaning, as the other cards' are (#470).
    String frontOf(VocabItem word) => switch (direction.front) {
      CardFront.word => word.targetWord,
      CardFront.meaning => word.translation,
    };
    final prompt = frontOf(vocab);
    final normalizedPrompt = _normalizeVocabWord(prompt);
    if (normalizedPrompt.isEmpty) return [];

    return _lessons
        .where(
          (lesson) => languageKey == null || lesson.languageKey == languageKey,
        )
        .expand((lesson) => lesson.vocabularies)
        .where((candidate) {
          if (identical(candidate, vocab) ||
              candidate.id == vocab.id ||
              _normalizeVocabWord(frontOf(candidate)) != normalizedPrompt) {
            return false;
          }
          return candidate.cards.any(
            (card) => card.isActive && card.direction.front == direction.front,
          );
        })
        .toList();
  }

  /// The lesson [vocab] is in, or null.
  @override
  Lesson? _lessonOfVocab(VocabItem vocab) => _lessons
      .where(
        (lesson) => lesson.vocabularies.any(
          (word) => identical(word, vocab) || word.id == vocab.id,
        ),
      )
      .firstOrNull;

  /// Suspends [card], taking it out of reviews with its progress kept, or
  /// unsuspends it.
  Future<void> setCardSuspended(SrsCard card, bool suspended) =>
      setCardState(card, enabled: card.isEnabled, suspended: suspended);

  /// Sets whether [card]'s direction is studied ([SrsCard.isEnabled]) and
  /// whether it is suspended, keeping its progress either way. A card being
  /// suspended notes when, for the Vocab Pool's list of suspended cards.
  Future<void> setCardState(
    SrsCard card, {
    required bool enabled,
    required bool suspended,
  }) async {
    if (card.isEnabled == enabled && card.isSuspended == suspended) return;
    card.setStudyState(enabled: enabled, suspended: suspended);
    notifyListeners(); // Screens update before the save finishes.
    await saveCards([card]);
  }

  // Toggle card directions
  Future<void> toggleCardDirection(
    VocabItem vocab,
    CardDirection direction,
  ) async {
    final card = vocab.shared.ensureCard(direction);
    card.isEnabled = !card.isEnabled;
    await saveState();
  }

  /// Re-points [vocab] after its id was edited. Call BEFORE writing detail or
  /// card edits, so they land on the right SharedVocab.
  void rebindVocabId(VocabItem vocab, String? previousId) {
    if (previousId == null || previousId == vocab.id) return;
    VocabItem? sibling;
    for (final c in _lessons.expand((l) => l.vocabularies)) {
      if (c.id == vocab.id && !identical(c, vocab)) {
        sibling = c;
        break;
      }
    }
    vocab.shared = sibling?.shared ?? vocab.shared.detachedCopy();
  }

  // Update vocabulary fields
  Future<void> updateVocab(VocabItem vocab, {String? previousId}) async {
    final idsBefore = _currentVocabIds();
    if (previousId != null) idsBefore[vocab] = previousId;
    final existing = _findExistingVocab(
      vocab,
      _lessons
          .expand((lesson) => lesson.vocabularies)
          .where((candidate) => !identical(candidate, vocab)),
    );
    if (existing != null) {
      String? lessonId;
      for (final l in _lessons) {
        if (l.vocabularies.contains(vocab)) {
          lessonId = l.id;
          break;
        }
      }
      _reuseProgress(vocab, existing, lessonId: lessonId);
    } else {
      _linkSharedVocabProgress();
    }
    await _followVocabIdChanges(idsBefore);
    await saveState();
  }

  // Add vocabulary to a lesson
  Future<void> addVocabToLesson(String lessonId, VocabItem vocab) async {
    final lesson = _lessons.firstWhere((l) => l.id == lessonId);
    final existing = _findExistingVocab(
      vocab,
      _lessons.expand((candidate) => candidate.vocabularies),
    );
    if (existing != null) _reuseProgress(vocab, existing, lessonId: lessonId);
    lesson.vocabularies.add(vocab);
    await saveState();
  }

  /// Deletes the entry [vocab] from the lesson [lessonId]. The sentences and
  /// AI chats it leaves behind ([leftoversOfVocab]) stay unless
  /// [removeSentences] or [removeChats] says otherwise.
  Future<void> deleteVocab(
    String lessonId,
    VocabItem vocab, {
    bool removeSentences = false,
    bool removeChats = false,
  }) async {
    final lesson = _lessons.firstWhere((l) => l.id == lessonId);
    if (!lesson.vocabularies.contains(vocab)) return;
    final leftovers = removeSentences || removeChats
        ? _leftoversOf(deletedVocab: [vocab])
        : Leftovers.none;
    // Another copy of the word, in this lesson or another, keeps the
    // progress they share.
    lesson.vocabularies.remove(vocab);
    await _removeLeftovers(
      leftovers,
      sentences: removeSentences,
      chats: removeChats,
    );
    await saveState();
  }

  /// Removes [vocab] from every lesson that has it. Returns how many lessons
  /// it was removed from. The sentences and AI chats it leaves
  /// behind ([leftoversOfVocabEverywhere]) stay unless [removeSentences] or
  /// [removeChats] says otherwise.
  Future<int> deleteVocabEverywhere(
    VocabItem vocab, {
    bool removeSentences = false,
    bool removeChats = false,
  }) async {
    final leftovers = removeSentences || removeChats
        ? _leftoversOf(deletedVocab: _copiesOf(vocab))
        : Leftovers.none;
    var removed = 0;
    for (final lesson in _lessons) {
      final before = lesson.vocabularies.length;
      lesson.vocabularies.removeWhere((item) => item.id == vocab.id);
      if (lesson.vocabularies.length != before) removed++;
    }
    if (removed > 0) {
      await _removeLeftovers(
        leftovers,
        sentences: removeSentences,
        chats: removeChats,
      );
      await saveState();
    }
    return removed;
  }

  /// Every entry of [vocab], in any lesson: those with its id.
  @override
  List<VocabItem> _copiesOf(VocabItem vocab) => [
    for (final lesson in _lessons)
      for (final item in lesson.vocabularies)
        if (item.id == vocab.id) item,
  ];

  /// Deletes the section [sectionPath] of the lesson [lessonId] and its
  /// words, nested sections included. As with [deleteLesson], the sentences
  /// and AI chats it leaves behind ([leftoversOfSection]) stay unless
  /// [removeSentences] or [removeChats] says otherwise.
  Future<void> deleteSection(
    String lessonId,
    List<String> sectionPath, {
    bool removeSentences = false,
    bool removeChats = false,
  }) async {
    final lesson = _lessons.firstWhere((l) => l.id == lessonId);
    final deleted = HashSet<VocabItem>.identity()
      ..addAll(_vocabInSection(lesson, sectionPath));
    final leftovers = removeSentences || removeChats
        ? _leftoversOf(deletedVocab: deleted)
        : Leftovers.none;

    // As in [deleteVocab], words that stay keep their progress.
    lesson.vocabularies.removeWhere(deleted.contains);
    await _removeLeftovers(
      leftovers,
      sentences: removeSentences,
      chats: removeChats,
    );
    await saveState();
  }

  /// The words of [lesson] in the section [sectionPath] or one nested in it.
  @override
  List<VocabItem> _vocabInSection(Lesson lesson, List<String> sectionPath) {
    bool isInSection(VocabItem vocab) {
      final path = vocab.effectiveSectionPath;
      if (path.length < sectionPath.length) return false;
      for (var index = 0; index < sectionPath.length; index++) {
        if (path[index].toLowerCase() != sectionPath[index].toLowerCase()) {
          return false;
        }
      }
      return true;
    }

    return lesson.vocabularies.where(isInSection).toList();
  }

  void _resetSharedProgress(Iterable<VocabItem> vocabularies) {
    final ids = vocabularies.map((vocab) => vocab.id).toSet();
    for (final vocab in _lessons.expand((lesson) => lesson.vocabularies)) {
      if (!ids.contains(vocab.id)) continue;
      for (final card in vocab.cards) {
        card.resetProgress();
      }
    }
  }

  // Reset SRS learning state for an individual vocabulary item
  Future<void> resetVocabSrs(VocabItem vocab) async {
    for (final card in vocab.cards) {
      card.resetProgress();
    }
    _resetSharedProgress([vocab]);
    await saveState();
  }

  // Reset SRS learning state for a single card (one direction of a vocabulary
  // item); the other direction keeps its progress.
  Future<void> resetCardSrs(SrsCard card) async {
    card.resetProgress();
    await saveCards([card]);
  }

  // Reset SRS learning state for all vocabulary items in a lesson
  Future<void> resetLessonSrs(String lessonId) async {
    final lesson = _lessons.firstWhere((l) => l.id == lessonId);
    _resetLessonSrsProgress(lesson);
    await saveState();
  }

  Future<void> resetLessonGroupSrs(List<String> folderPath) async {
    final lessons = activeLessons.where(
      (lesson) => isHierarchyPathWithin(lesson.folderPath, folderPath),
    );
    for (final lesson in lessons) {
      _resetLessonSrsProgress(lesson);
    }
    await saveState();
  }

  void _resetLessonSrsProgress(Lesson lesson) {
    for (final vocab in lesson.vocabularies) {
      for (final card in vocab.cards) {
        card.resetProgress();
      }
    }
  }
}

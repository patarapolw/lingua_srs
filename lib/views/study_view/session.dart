part of '../study_view.dart';

/// The session: its queue and counts, loading, starting, reopening and preloading.
mixin _SessionArea on _StudyViewStateBase {
  // Keyboard hints are noise on touch platforms; the handlers still work for
  // attached keyboards.
  @override
  bool get _showKeyHints => switch (defaultTargetPlatform) {
    TargetPlatform.android ||
    TargetPlatform.iOS ||
    TargetPlatform.fuchsia => false,
    _ => true,
  };

  // Study review judges a card by its first pass (Again/Hard = wrong).
  // Mistakes practice judges it by its latest answer, so a mistake that is
  // answered correctly on retry counts as complete.
  @override
  int get rightCount => _isMistakesMode
      ? lastAnswerRightCount(_history)
      : firstPassRightCount(_history);

  @override
  int get wrongCount => _isMistakesMode
      ? lastAnswerWrongCount(_history)
      : firstPassWrongCount(_history);

  @override
  Set<String> get _leftOutCardIds =>
      leftOutCardIds(_undoStack, _history, _queue);

  @override
  bool get _isReviewingPast => _currentIndex < _answeredCount;

  @override
  ReviewHistoryRecord? _recordAt(int index) {
    final i = _history.lastIndexWhere((r) => r.queueIndex == index);
    return i == -1 ? null : _history[i];
  }

  /// The suspend or reset to New that left the card at [index] behind.
  @override
  SkipRecord? _skipAt(int index) {
    for (final entry in _undoStack.reversed) {
      if (entry is SkipRecord && entry.index == index) return entry;
    }
    return null;
  }

  /// Whether Undo would take back what was done to the card on screen, gone
  /// back to: its rating, suspend or skip is the newest undoable action.
  @override
  bool get _canUndoCardOnScreen =>
      _isReviewingPast &&
      _undoStack.isNotEmpty &&
      undoEntryIndex(_undoStack.last) == _currentIndex;

  /// Whether the card on screen was suspended or skipped, not rated: going
  /// back shows it, but it has no rating to change.
  @override
  bool get _isOnSkippedCard =>
      _isReviewingPast && _skipAt(_currentIndex) != null;

  @override
  String _nextIn(SrsRating rating) {
    var card = _queue[_currentIndex].card;
    final record = _isReviewingPast ? _recordAt(_currentIndex) : null;
    if (record != null) {
      card = SrsCard(
        direction: card.direction,
        interval: record.oldInterval,
        repetitions: record.oldRepetitions,
        easeFactor: record.oldEaseFactor,
        dueDate: record.oldDueDate,
        status: record.oldStatus,
      );
    }
    return SrsService.formatDuration(SrsService.previewInterval(card, rating));
  }

  @override
  bool get _isMistakesMode => widget.recentMistakesOnly;

  @override
  bool get _isPreview => widget.previewCards != null;

  // Mistakes practice and practice-only cram never change a card's
  // schedule; Learn New Words changes only its new cards'.
  @override
  bool _isPracticeCard(SrsCard card) {
    if (_isMistakesMode || _isPreview) return true;
    return switch (_cramMode) {
      CramMode.practice => true,
      CramMode.learnNew => !_learnNewCardIds.contains(card.id),
      CramMode.reschedule || null => false,
    };
  }

  // Whether the card on screen is only practised.
  bool get _isPracticeOnly =>
      _currentIndex < _queue.length &&
      _isPracticeCard(_queue[_currentIndex].card);

  // Cards already rated this session (Again interleaving), and all cards in
  // practice, only offer Again/Good.
  @override
  bool get _isRepeatCard {
    if (_isPracticeOnly) return true;
    if (_currentIndex >= _queue.length) return false;
    if (_isReviewingPast) {
      final r = _recordAt(_currentIndex);
      return r != null && !r.wasFirstSessionRating;
    }
    return _sessionRatedCardIds.contains(_queue[_currentIndex].card.id);
  }

  // The very first review of a never-seen card has nothing to judge Hard or
  // Easy against, so it only offers Again/Good (still with their next-review
  // hints, unlike repeat cards).
  @override
  bool get _isFreshCard {
    if (_isPracticeOnly || _currentIndex >= _queue.length) return false;
    if (_isReviewingPast) {
      final r = _recordAt(_currentIndex);
      return r != null &&
          r.wasFirstSessionRating &&
          r.oldStatus == SrsStatus.isNew;
    }
    return _queue[_currentIndex].card.isNewCard;
  }

  @override
  bool get _offersOnlyAgainAndGood => _isRepeatCard || _isFreshCard;

  // The chip on a card whose rating doesn't change its schedule: practice,
  // or a repeat of a card already rated this session.
  @override
  ({String label, String tooltip})? get _unscheduledChip {
    if (_isPreview) return previewCardChip;
    if (!_isRepeatCard) return null;
    return unscheduledCardChip(practice: _isPracticeOnly);
  }

  /// Picks up [session] where its review was left.
  void _reopen(LeftStudySession session) {
    _queueReady = true;
    _cramMode = session.cramMode;
    _queue = session.queue;
    _currentIndex = session.currentIndex;
    _answeredCount = session.answeredCount;
    _isAnswerRevealed = session.isAnswerRevealed;
    _revealedItem = session.revealedItem;
    _history.addAll(session.history);
    _undoStack.addAll(session.undoStack);
    _againCardIds.addAll(session.againCardIds);
    _learnNewCardIds.addAll(session.learnNewCardIds);
    _wrapUpRecord = session.wrapUpRecord;
    _sessionRatedCardIds.addAll(session.sessionRatedCardIds);
    _newCardLeadIn = session.newCardLeadIn;
  }

  /// The session as it is now, kept when the review is left so that Undo on
  /// the lesson list can reopen it. Null when nothing was done in it, so
  /// there is nothing to go back to.
  LeftStudySession? _leftSession() {
    if (_undoStack.isEmpty || _queue.isEmpty) return null;
    return LeftStudySession(
      leftAt: DateTime.now(),
      lessonId: widget.lessonId,
      recentMistakesOnly: widget.recentMistakesOnly,
      previewCards: widget.previewCards,
      previewLabel: widget.previewLabel,
      cramMode: _cramMode,
      queue: _queue,
      currentIndex: _currentIndex,
      answeredCount: _answeredCount,
      isAnswerRevealed: _isAnswerRevealed,
      revealedItem: _revealedItem,
      history: [..._history],
      undoStack: [..._undoStack],
      againCardIds: {..._againCardIds},
      learnNewCardIds: {..._learnNewCardIds},
      wrapUpRecord: _wrapUpRecord,
      sessionRatedCardIds: {..._sessionRatedCardIds},
      newCardLeadIn: _newCardLeadIn,
    );
  }

  /// The language of the lesson [card] is studied from, which its reviews
  /// are counted under.
  @override
  String? _languageOf(SrsCard card) {
    for (final item in _queue) {
      if (item.card.id == card.id) return item.lesson.languageKey;
    }
    return null;
  }

  void _loadQueue() {
    final provider = context.read<AppProvider>();
    final cramMode = _cramMode;
    final preview = widget.previewCards;
    if (preview == null && cramMode == null && !widget.recentMistakesOnly) {
      unawaited(_loadQueueInSteps(provider));
      return;
    }
    final queue = preview != null
        ? previewQueue(preview, Random())
        : cramMode != null
        ? _cramQueue(provider, cramMode)
        : provider.getStudyQueue(
            lessonId: widget.lessonId,
            dueOnly: !widget.recentMistakesOnly,
            mistakesOnly: widget.recentMistakesOnly,
          );
    setState(() => _startSession(queue));

    _triggerPreload(0);
  }

  /// Loads a review of due and new cards, made a few milliseconds at a time
  /// so that the screen opens without holding a frame (#403).
  Future<void> _loadQueueInSteps(AppProvider provider) async {
    final queue = await provider.getStudyQueueInSteps(
      lessonId: widget.lessonId,
    );
    if (!mounted) return;
    final leadIn = provider.newCardLeadInFor(lessonId: widget.lessonId);
    setState(() {
      _startSession(queue);
      _newCardLeadIn = leadIn;
    });
    _triggerPreload(0);
  }

  /// Starts a cram session in [mode] over the same lesson, or all lessons.
  @override
  void _startCram(CramMode mode) {
    final queue = _cramQueue(context.read<AppProvider>(), mode);
    setState(() {
      _cramMode = mode;
      _startSession(queue);
    });
    _triggerPreload(0);
  }

  List<StudyCardItem> _cramQueue(AppProvider provider, CramMode mode) {
    final lessonId = widget.lessonId;
    if (mode == CramMode.learnNew && lessonId != null) {
      return provider.getLearnNewQueue(lessonId);
    }
    return provider.getCramQueue(lessonId: lessonId);
  }

  /// Starts a fresh session over [queue]. Call inside setState.
  @override
  void _startSession(List<StudyCardItem> queue) {
    _queueReady = true;
    _queue = queue;
    _currentIndex = 0;
    _answeredCount = 0;
    _isAnswerRevealed = false;
    _revealedItem = null;
    _history.clear();
    _undoStack.clear();
    _againCardIds.clear();
    _sessionRatedCardIds.clear();
    _wrapUpRecord = null;
    _newCardLeadIn = 0;
    _learnNewCardIds.clear();
    _mergeDuplicates.clear();
    _followedItems.clear();
    _notedSentences.clear();
    if (_cramMode == CramMode.learnNew) {
      _learnNewCardIds.addAll([
        for (final item in queue)
          if (item.card.isNewCard) item.card.id,
      ]);
    }
  }

  /// Whether the session moves its new cards by how its answers go: a
  /// review of due and new cards, or Learn New Words. Cram, mistakes
  /// practice and previews keep their order.
  bool get _pacesNewCards =>
      !_isMistakesMode &&
      !_isPreview &&
      (_cramMode == null || _cramMode == CramMode.learnNew);

  /// Brings the card on screen, when it is shown for the first time, in line
  /// with [nextCardIsNew]: a new card or a review, by what is left of the
  /// queue and how the session's answers went (see [paceNextCard]). Call
  /// inside setState after moving on to an unanswered card.
  @override
  void _paceNewCards() {
    if (!_pacesNewCards || _isReviewingPast) return;
    final index = _currentIndex;
    if (index >= _queue.length) return;
    bool isFresh(StudyCardItem item) =>
        !_sessionRatedCardIds.contains(item.card.id);
    var reviewsLeft = 0;
    var newCardsLeft = 0;
    for (final item in _queue.skip(index)) {
      if (!isFresh(item)) continue;
      if (item.card.isNewCard) {
        newCardsLeft++;
      } else {
        reviewsLeft++;
      }
    }
    final shown = newCardPacingCounts(_history);
    final moved = paceNextCard(
      _queue,
      index,
      NewCardPacing(
        reviewsLeft: reviewsLeft,
        newCardsLeft: newCardsLeft,
        reviewsShown: shown.reviewsShown,
        reviewsSinceNewCard: shown.reviewsSinceNewCard,
        newCardsInARow: shown.newCardsInARow,
        leadIn: _newCardLeadIn,
        rightCount: rightCount,
        wrongCount: wrongCount,
      ),
      isFresh: isFresh,
      isNew: (item) => item.card.isNewCard,
    );
    if (moved) _triggerPreload(index);
  }

  /// Pre-buffers audio in background for the next few cards
  @override
  void _triggerPreload(int startIndex) {
    if (_queue.isEmpty) return;
    final audioService = context.read<AudioService>();
    final List<String?> urlsToPreload = [];

    for (int i = startIndex; i < startIndex + 3 && i < _queue.length; i++) {
      final item = _queue[i];
      if (item.vocab.playableAudioUrl != null) {
        urlsToPreload.add(item.vocab.playableAudioUrl);
      } else if (!audioService.usesOfflineTts) {
        urlsToPreload.add(
          audioService.getTtsUrl(
            item.vocab.speechText,
            language: item.lesson.targetLanguage,
          ),
        );
      }
      if (item.sentence?.playableAudioUrl != null) {
        urlsToPreload.add(item.sentence!.playableAudioUrl);
      } else if (item.sentence != null && !audioService.usesOfflineTts) {
        urlsToPreload.add(
          audioService.getTtsUrl(
            item.sentence!.speechText,
            language: item.lesson.targetLanguage,
          ),
        );
      }
    }

    audioService.prefetchAudios(urlsToPreload);
  }
}

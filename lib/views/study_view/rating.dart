part of '../study_view.dart';

/// Revealing and rating cards, re-rating past ones, undo, skipping and sending to the back.
mixin _RatingArea on _StudyViewStateBase {
  @override
  void _toggleFlip() {
    if (_isAnswerRevealed) {
      // Flip back to front
      context.read<AudioService>().stop();
      setState(() => _isAnswerRevealed = false);
    } else {
      _revealAnswer();
    }
  }

  /// Notes when a card first comes on screen, for the review log's answer
  /// times. Called on every build; only a different card restarts the clock.
  void _noteCardOnScreen() {
    final item = _currentIndex < _queue.length ? _queue[_currentIndex] : null;
    if (identical(item, _timedItem)) return;
    _timedItem = item;
    _frontShownAt = DateTime.now();
    _answerShownAt = null;
  }

  /// Records the sentence on screen as seen (#584), once its card shows the
  /// answer, and so the whole sentence. Called on every build, so it covers
  /// each way a sentence gets there: the answer shown, the sentence changed,
  /// or swapped by an edit. A preview is not a review, so it records none.
  void _noteSentenceOnScreen() {
    if (_isPreview || !_isAnswerRevealed || _currentIndex >= _queue.length) {
      return;
    }
    final item = _queue[_currentIndex];
    final sentence = item.sentence;
    if (sentence == null) return;
    if (!_notedSentences.putIfAbsent(item, () => {}).add(sentence.id)) return;
    unawaited(
      _provider.recordSentenceShown(
        sentence,
        language: item.lesson.languageKey,
      ),
    );
  }

  /// What the review log needs from this screen about rating [item] now.
  /// The times are null when the answer was never shown, as after Undo.
  ReviewLogContext _reviewLogContext(StudyCardItem item) {
    final now = DateTime.now();
    final timed = identical(item, _timedItem);
    final front = timed ? _frontShownAt : null;
    final answer = timed ? _answerShownAt : null;
    return ReviewLogContext(
      session: switch (_cramMode) {
        CramMode.reschedule => ReviewSessionKind.cram,
        CramMode.learnNew => ReviewSessionKind.learnNew,
        CramMode.practice || null => ReviewSessionKind.review,
      },
      wordId: item.vocab.id,
      thinkMs: front == null || answer == null
          ? null
          : answer.difference(front).inMilliseconds,
      answerMs: answer == null ? null : now.difference(answer).inMilliseconds,
      help: ReviewHelp.of(item.vocab, item.card),
    );
  }

  @override
  void _revealAnswer() {
    // Letters still waiting to turn into kana are turned (`hon` is `ほん`).
    if (_currentIndex < _queue.length) {
      _finishTypedAnswer(_queue[_currentIndex]);
    }
    setState(() {
      _isAnswerRevealed = true;
      if (_currentIndex < _queue.length) _revealedItem = _queue[_currentIndex];
    });
    _answerShownAt ??= DateTime.now();

    final provider = context.read<AppProvider>();
    if (provider.autoplayAudio && _currentIndex < _queue.length) {
      final item = _queue[_currentIndex];
      final audioService = context.read<AudioService>();
      audioService.playAnswerSequence(
        vocabAudio: item.vocab.playableAudioUrl,
        vocabText: item.vocab.speechText,
        sentenceAudio: item.sentence?.playableAudioUrl,
        sentenceText: item.sentence?.speechText,
        targetLanguage: item.lesson.targetLanguage,
      );
    }
  }

  @override
  void _submitAnswerWorkspace() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (_isAnswerRevealed) {
      _rateCard(_enterRating);
    } else {
      _revealAnswer();
    }
  }

  @override
  void _rateCard(SrsRating rating) {
    if (_currentIndex >= _queue.length) return;
    if (_isReviewingPast) {
      _reRatePast(rating);
      return;
    }
    if (_offersOnlyAgainAndGood &&
        (rating == SrsRating.hard || rating == SrsRating.easy)) {
      return;
    }
    context.read<AudioService>().stop();
    final item = _queue[_currentIndex];
    final card = item.card;
    final cardId = card.id;
    final provider = context.read<AppProvider>();
    final wasInAgainSet = _againCardIds.contains(cardId);

    StudyCardItem? requeuedItem;

    final isFirstSessionRating = !_sessionRatedCardIds.contains(cardId);
    _sessionRatedCardIds.add(cardId);

    // Snapshot BEFORE the review mutates the card.
    final record = ReviewHistoryRecord.capture(
      queueIndex: _currentIndex,
      card: card,
      rating: rating,
      wasInAgainSet: wasInAgainSet,
      wasFirstSessionRating: isFirstSessionRating,
    );

    if (rating == SrsRating.again) {
      _againCardIds.add(cardId);
      if (_isMistakesMode) {
        // Already a recent mistake; mistakes practice never touches SRS.
      } else if (_isPracticeCard(card)) {
        // Practice leaves the schedule alone but still records the mistake.
        markPracticeMistake(card);
        provider.saveCards([card]);
      } else if (isFirstSessionRating) {
        final countedAt = record.countedAt = DateTime.now();
        provider.recordCardReview(
          card,
          SrsRating.again,
          at: countedAt,
          language: _languageOf(card),
          log: _reviewLogContext(item),
          fromLessonId: widget.lessonId,
        );
      } else {
        _logRepeat(record, item);
      }

      // Interleaved re-queuing:
      // Do not end the session unless there is only 1 Again'd card left.
      final remainingAhead = _queue.length - (_currentIndex + 1);
      final newItem = StudyCardItem(
        vocab: item.vocab,
        card: item.card,
        lesson: item.lesson,
        sentence: provider.getRandomSentenceForVocab(item.vocab),
      );

      if (remainingAhead >= 3) {
        final targetIndex = min(_queue.length, _currentIndex + 4);
        _queue.insert(targetIndex, newItem);
        requeuedItem = newItem;
      } else if (remainingAhead > 0) {
        _queue.add(newItem);
        requeuedItem = newItem;
      } else {
        // At the very end of the queue:
        // If more than 1 Again'd card remains, keep re-queuing interleaved!
        // If only 1 Again'd card remains, do not re-queue so the session can conclude.
        if (_againCardIds.length > 1) {
          _queue.add(newItem);
          requeuedItem = newItem;
        }
      }
    } else {
      _againCardIds.remove(cardId);
      if (_isMistakesMode) {
        // Good in mistakes practice dismisses the mistake without touching SRS.
        card.mistakesClearedAt = DateTime.now();
        provider.saveCards([card]);
      } else if (_isPracticeCard(card)) {
        // Practice-only cram never touches the card.
      } else if (isFirstSessionRating) {
        final countedAt = record.countedAt = DateTime.now();
        provider.recordCardReview(
          card,
          rating,
          at: countedAt,
          language: _languageOf(card),
          log: _reviewLogContext(item),
          fromLessonId: widget.lessonId,
        );
      } else {
        _logRepeat(record, item);
      }
    }

    record.requeuedItem = requeuedItem;

    // Save snapshot in history for Undo (values captured before the review)
    _history.add(record);
    _undoStack.add(record);

    setState(() {
      if (_currentIndex == _answeredCount) {
        _answeredCount++;
      }
      _currentIndex++;
      _isAnswerRevealed = false;
      _paceNewCards();
    });

    _triggerPreload(_currentIndex);
  }

  /// Logs a repeat of a card the session already rated, as after Again: it
  /// changes no schedule, so only the review log keeps it (#339).
  void _logRepeat(ReviewHistoryRecord record, StudyCardItem item) {
    if (!ReviewLog.enabled) return;
    final loggedAt = record.repeatLoggedAt = DateTime.now();
    context.read<AppProvider>().recordRepeatReview(
      record.card,
      record.ratingGiven,
      at: loggedAt,
      language: _languageOf(record.card),
      log: _reviewLogContext(item),
    );
  }

  void _reRatePast(SrsRating rating) {
    final record = _recordAt(_currentIndex);
    if (record == null) {
      // A suspended or skipped card: rating keys just move on, as
      // repeating the same rating does.
      if (_isOnSkippedCard) _navigateForward();
      return;
    }
    if (record.ratingGiven == rating) {
      _navigateForward();
      return;
    }
    if (_offersOnlyAgainAndGood &&
        (rating == SrsRating.hard || rating == SrsRating.easy)) {
      return;
    }
    context.read<AudioService>().stop();
    final provider = context.read<AppProvider>();
    final previousRating = record.ratingGiven;
    final changedCard = reRateRecord(
      record: record,
      rating: rating,
      practiceOnly: _isPracticeCard(record.card),
      clearsMistakes: _isMistakesMode,
      history: _history,
      queue: _queue,
      answeredCount: _answeredCount,
      againCardIds: _againCardIds,
      makeDuplicate: (source) => StudyCardItem(
        vocab: source.vocab,
        card: source.card,
        lesson: source.lesson,
        sentence: provider.getRandomSentenceForVocab(source.vocab),
      ),
    );
    // Still one review, now under the new rating. recountCardReview saves
    // the card too; a repeat review changed nothing to save.
    final countedAt = record.countedAt;
    if (countedAt != null) {
      provider.recountCardReview(
        countedAt,
        previousRating,
        rating,
        language: _languageOf(record.card),
        card: record.card,
      );
    } else if (changedCard) {
      provider.saveCards([record.card]);
    }
    final repeatLoggedAt = record.repeatLoggedAt;
    if (repeatLoggedAt != null) {
      provider.rerateRepeatReview(repeatLoggedAt, rating);
    }
    _navigateForward();
  }

  @override
  void _undo() {
    if (_undoStack.isEmpty) return;
    context.read<AudioService>().stop();
    switch (_undoStack.removeLast()) {
      case final ReviewHistoryRecord record:
        _undoRating(record);
      case final SendToBackRecord record:
        _undoSendToBack(record);
      case final SuspendRecord record:
        _undoSuspend(record);
      case final ResetRecord record:
        _undoReset(record);
      case final TurnOffRecord record:
        _undoTurnOff(record);
    }
  }

  /// Leaves the unanswered card on screen behind in place, as rating it
  /// would, and moves on to the next card. Returns what Undo needs to put
  /// back. Call inside setState.
  @override
  ({int index, List<RemovedQueueItem> removed, bool wasInAgainSet})
  _skipCurrentCard() {
    final index = _currentIndex;
    final wasInAgainSet = _againCardIds.contains(_queue[index].card.id);
    final removed = skipCardInPlace(
      queue: _queue,
      index: index,
      againCardIds: _againCardIds,
    );
    if (_currentIndex == _answeredCount) _answeredCount++;
    _currentIndex++;
    _isAnswerRevealed = false;
    _paceNewCards();
    return (index: index, removed: removed, wasInAgainSet: wasInAgainSet);
  }

  /// Takes back [_skipCurrentCard]: the card's later copies come back and it
  /// is on screen again, unanswered. Call inside setState.
  @override
  void _unskip(SkipRecord record) {
    // The copy brought back by turning the card back on goes first, so the
    // removed copies go back where they were.
    if (record case OutOfReviewsRecord(:final requeued?)) {
      _queue.remove(requeued); // StudyCardItem has no ==, so identity
      record.requeued = null;
    }
    restoreRemovedItems(_queue, record.removed);
    if (record.wasInAgainSet) _againCardIds.add(record.item.card.id);
    _currentIndex = min(record.index, _queue.length);
    _answeredCount = min(_answeredCount, _currentIndex);
    _isAnswerRevealed = false;
  }

  @override
  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(milliseconds: 1400),
      ),
    );
  }

  void _undoRating(ReviewHistoryRecord record) {
    final provider = context.read<AppProvider>();
    _history.remove(record);

    // Remove the re-queued duplicate if one was inserted
    final dup = record.requeuedItem;
    if (dup != null) _queue.remove(dup); // StudyCardItem has no ==, so identity

    if (record.wasFirstSessionRating) {
      _sessionRatedCardIds.remove(record.card.id);
    }

    if (record.wasInAgainSet) {
      _againCardIds.add(record.card.id);
    } else {
      _againCardIds.remove(record.card.id);
    }

    // Restore previous SRS state
    record.restore();
    // And take back the review it counted, or rating the card again would
    // count it twice. undoCardReview saves the restored card too.
    final countedAt = record.countedAt;
    if (countedAt != null) {
      provider.undoCardReview(
        countedAt,
        record.ratingGiven,
        startedNewCard: record.oldStatus == SrsStatus.isNew,
        language: _languageOf(record.card),
        card: record.card,
      );
    } else {
      provider.saveCards([record.card]);
    }
    final repeatLoggedAt = record.repeatLoggedAt;
    if (repeatLoggedAt != null) provider.undoRepeatReview(repeatLoggedAt);

    setState(() {
      _currentIndex = record.queueIndex;
      if (_answeredCount > _currentIndex) {
        _answeredCount = _currentIndex;
      }
      _isAnswerRevealed = true; // Show back of undone card ready to re-rate
    });

    _showSnack(
      'Undid rating (${record.ratingGiven.name.toUpperCase()}) for '
      '${_queue[_currentIndex].vocab.targetWord}',
    );
  }

  // Send to back, suspend and wrap up act on the card being answered, never
  // on one navigated back to: that card has history (undo, re-rate) tied to
  // its queue position.
  @override
  bool get _isOnUnansweredCard =>
      _currentIndex < _queue.length && !_isReviewingPast;

  @override
  bool get _canSendCurrentCardToBack =>
      _isOnUnansweredCard && _currentIndex < _queue.length - 1;

  @override
  void _sendCurrentCardToBack() {
    if (!_canSendCurrentCardToBack) return;
    context.read<AudioService>().stop();
    final record = sendCardToBack(_queue, _currentIndex);
    if (record == null) return;
    _undoStack.add(record);
    setState(() => _isAnswerRevealed = false);
    _triggerPreload(_currentIndex);
    _showSnack('Sent "${record.item.vocab.targetWord}" to the back.');
  }

  void _undoSendToBack(SendToBackRecord record) {
    setState(() {
      undoSendCardToBack(_queue, record);
      _currentIndex = record.fromIndex;
      _answeredCount = min(_answeredCount, _currentIndex);
      _isAnswerRevealed = false;
    });
    _showSnack('Put "${record.item.vocab.targetWord}" back where it was.');
  }
}

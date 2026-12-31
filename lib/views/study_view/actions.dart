part of '../study_view.dart';

/// Card actions: suspend, reset, edit, AI chat; wrapping up, moving between cards, leaving.
mixin _ActionsArea on _StudyViewStateBase {
  String _directionLabel(StudyCardItem item) =>
      item.lesson.cardLabel(item.card.direction);

  @override
  Future<void> _confirmSuspendCurrentCard() async {
    if (!_isOnUnansweredCard) return;
    final item = _queue[_currentIndex];
    final direction = _directionLabel(item);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Suspend this card for "${item.vocab.targetWord}"?'),
        content: Text(
          'The $direction card is left out of reviews, with its progress '
          'kept, until you unsuspend it from its chip in the lesson\'s '
          'vocabulary list or the Vocab Pool. The other direction is not '
          'affected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Suspend'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    // The card may have moved on while the dialog was open.
    if (!_isOnUnansweredCard || _queue[_currentIndex] != item) return;

    context.read<AudioService>().stop();
    final provider = context.read<AppProvider>();
    final saved = provider.setCardSuspended(item.card, true);
    setState(() {
      final skipped = _skipCurrentCard();
      _undoStack.add(
        SuspendRecord(
          item: item,
          index: skipped.index,
          removed: skipped.removed,
          wasInAgainSet: skipped.wasInAgainSet,
        ),
      );
    });
    _triggerPreload(_currentIndex);
    await saved;
    if (!mounted) return;
    _showSnack('Suspended "${item.vocab.targetWord}" ($direction).');
  }

  @override
  void _undoSuspend(SuspendRecord record) {
    context.read<AppProvider>().setCardSuspended(record.item.card, false);
    setState(() => _unskip(record));
    _showSnack('Unsuspended "${record.item.vocab.targetWord}".');
  }

  void _wrapUp() {
    if (_wrappedUp || _queue.isEmpty) return;
    context.read<AudioService>().stop();
    final provider = context.read<AppProvider>();
    final from = _answeredCount;
    final onScreen = _currentIndex < _queue.length
        ? _queue[_currentIndex]
        : null;
    setState(() {
      final lengthBefore = _queue.length;
      final removed = wrapUpQueue(
        queue: _queue,
        fromIndex: from,
        againCardIds: _againCardIds,
        keep: _isAnswerRevealed || identical(onScreen, _revealedItem)
            ? onScreen
            : null,
        makeDuplicate: (cardId) {
          final source = _queue.lastWhere((i) => i.card.id == cardId);
          return StudyCardItem(
            vocab: source.vocab,
            card: source.card,
            lesson: source.lesson,
            sentence: provider.getRandomSentenceForVocab(source.vocab),
          );
        },
      );
      final added = _queue.sublist(lengthBefore - removed.length);
      _wrapUpRecord = WrapUpRecord(
        fromIndex: from,
        removed: removed,
        added: added,
      );
      if (_currentIndex >= _queue.length || _queue[_currentIndex] != onScreen) {
        _isAnswerRevealed = false;
      }
    });
    _triggerPreload(_currentIndex);
    final mistakes = _againCardIds.length;
    final reviews = distinctCardCount(_queue.sublist(from)) - mistakes;
    final parts = [
      if (mistakes > 0) '$mistakes ${mistakes == 1 ? 'mistake' : 'mistakes'}',
      if (reviews > 0) '$reviews ${reviews == 1 ? 'review' : 'reviews'}',
    ];
    if (parts.isNotEmpty) {
      _showSnack('Wrapping up: ${parts.join(' and ')} left.');
    }
  }

  /// Wrap up is a toggle: on, it drops unseen cards; off, they come back.
  @override
  void _toggleWrapUp() => _wrappedUp ? _resumeSession() : _wrapUp();

  @override
  void _resumeSession() {
    final record = _wrapUpRecord;
    if (record == null) return;
    context.read<AudioService>().stop();
    final onScreen = _currentIndex < _queue.length
        ? _queue[_currentIndex]
        : null;
    setState(() {
      resumeWrappedUpQueue(_queue, record, answeredCount: _answeredCount);
      _wrapUpRecord = null;
      if (_currentIndex >= _queue.length || _queue[_currentIndex] != onScreen) {
        _isAnswerRevealed = false;
      }
    });
    _triggerPreload(_currentIndex);
    final back = distinctCardCount([for (final r in record.removed) r.item]);
    _showSnack(
      back == 0
          ? 'Wrap up cancelled.'
          : 'Wrap up cancelled: $back ${back == 1 ? 'card' : 'cards'} back.',
    );
  }

  @override
  void _navigateBack() {
    if (_currentIndex > 0) {
      context.read<AudioService>().stop();
      setState(() {
        _currentIndex--;
        _isAnswerRevealed =
            true; // Already answered card, show answer by default
      });
    }
  }

  @override
  void _navigateForward() {
    // Cannot go forward beyond unanswered cards
    if (_currentIndex < _answeredCount) {
      context.read<AudioService>().stop();
      setState(() {
        _currentIndex++;
        // If arrived at the unanswered card, show front, otherwise back
        _isAnswerRevealed = _currentIndex < _answeredCount;
      });
    }
  }

  @override
  void _openEditCurrentCard() {
    if (_currentIndex >= _queue.length) return;
    final edited = _queue[_currentIndex];
    VocabEditDialog.show(
      context,
      edited.vocab,
      lessonId: edited.lesson.id,
      inStudySession: true,
    ).then((_) {
      if (!mounted) return;
      _followEditOf(edited);
    });
  }

  /// Brings the session in step with the word of [edited] after the word
  /// editor may have changed it.
  void _followEditOf(StudyCardItem edited) {
    _followMergedCards();
    final item = _followedItemOf(edited);
    _skipIfTurnedOff(item);
    _leaveOutInactiveCards(item.vocab);
    _requeueActiveAgain(item.vocab);
    // The edit may have deselected the sentence on screen, or linked the
    // first one to a word that had none.
    _refreshSentencesOf(item.vocab);
  }

  /// The card [item]'s word studies in [item]'s direction now: the card it
  /// shares since a merge, or its own again after the merge is undone.
  SrsCard _liveCardOf(StudyCardItem item) =>
      item.vocab.cardOf(item.card.direction) ?? item.card;

  /// The item that took [item]'s place in the queue through
  /// [_followMergedCards], or [item] when none did.
  StudyCardItem _followedItemOf(StudyCardItem item) {
    var current = item;
    for (var next = _followedItems[current]; next != null;) {
      current = next;
      next = _followedItems[current];
    }
    return current;
  }

  /// Runs [_followMergedCards] after a change in the provider, such as a
  /// merge or its Undo from the snack bar, once no frame is being built.
  void _followMergedCardsLater() {
    if (_followScheduled) return;
    _followScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _followScheduled = false;
      if (mounted) _followMergedCards();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// A merge gives the merged words the cards of the word kept, so the
  /// cards still to come that hold a merged word's old card are given the
  /// one it shares now: a new word merged into a reviewed one is studied as
  /// the reviewed card, not as new. When that card is then ahead twice,
  /// only its first copy stays. Undo of the merge gives each word its own
  /// card back, and brings back at the end of the session the copies
  /// dropped as duplicates. Cards already answered keep the card they were
  /// rated on, for their undo.
  void _followMergedCards() {
    final from = _isReviewingPast ? _answeredCount : _currentIndex;
    final replaced = Map<StudyCardItem, StudyCardItem>.identity();
    final followed = <String>{};
    for (var i = from; i < _queue.length; i++) {
      final item = _queue[i];
      final card = _liveCardOf(item);
      if (identical(card, item.card)) continue;
      final copy = StudyCardItem(
        vocab: item.vocab,
        card: card,
        lesson: item.lesson,
        sentence: item.sentence,
      );
      _queue[i] = copy;
      replaced[item] = copy;
      followed.add(card.id);
      // A mistake of this session still to be answered again stays one.
      if (_againCardIds.remove(item.card.id)) _againCardIds.add(card.id);
    }

    // Copies dropped as duplicates come back once their card is no longer
    // ahead: the merge that made them duplicates was undone.
    var restored = false;
    for (final dropped in [..._mergeDuplicates]) {
      final card = _liveCardOf(dropped);
      if (_queue.skip(from).any((i) => i.card.id == card.id)) continue;
      _mergeDuplicates.remove(dropped);
      if (!card.isActive || _wrappedUp) continue;
      _queue.add(
        StudyCardItem(
          vocab: dropped.vocab,
          card: card,
          lesson: dropped.lesson,
          sentence: dropped.sentence,
        ),
      );
      restored = true;
    }
    if (replaced.isEmpty && !restored) return;

    final seen = <String>{};
    for (var i = from; i < _queue.length;) {
      final id = _queue[i].card.id;
      if (followed.contains(id) && !seen.add(id)) {
        _mergeDuplicates.add(_queue.removeAt(i));
      } else {
        i++;
      }
    }
    _followedItems.addAll(replaced);
    if (_timedItem != null) _timedItem = replaced[_timedItem] ?? _timedItem;
    if (_revealedItem != null) {
      _revealedItem = replaced[_revealedItem] ?? _revealedItem;
    }
    setState(() {});
    _triggerPreload(_currentIndex);
  }

  /// When an edit turned off the direction of [item], the card being
  /// answered, moves on to the next card as Suspend does: [item] keeps its
  /// place, marked *Turned off* when gone back to, and Undo turns it back
  /// on.
  void _skipIfTurnedOff(StudyCardItem item) {
    if (item.card.isEnabled || !_isOnUnansweredCard) return;
    if (_queue[_currentIndex] != item) return;
    context.read<AudioService>().stop();
    setState(() {
      final skipped = _skipCurrentCard();
      _undoStack.add(
        TurnOffRecord(
          item: item,
          index: skipped.index,
          removed: skipped.removed,
          wasInAgainSet: skipped.wasInAgainSet,
        ),
      );
    });
    _triggerPreload(_currentIndex);
    _showSnack(
      'Turned off "${item.vocab.targetWord}" (${_directionLabel(item)}).',
    );
  }

  @override
  void _undoTurnOff(TurnOffRecord record) {
    final card = record.item.card;
    context.read<AppProvider>().setCardState(
      card,
      enabled: true,
      suspended: card.isSuspended,
    );
    setState(() => _unskip(record));
    _showSnack('Turned "${record.item.vocab.targetWord}" back on.');
  }

  /// Takes the unanswered copies of [vocab]'s cards that an edit turned off
  /// out of the rest of the session. The card on screen stays to be
  /// answered. A card turned back on is studied from the next session.
  void _leaveOutInactiveCards(VocabItem vocab) {
    final from = _isReviewingPast ? _answeredCount : _currentIndex + 1;
    var removed = false;
    for (final card in vocab.cards) {
      if (card.isActive) continue;
      removed |= removeCardFromSession(
        card: card,
        queue: _queue,
        fromIndex: from,
        againCardIds: _againCardIds,
      ).isNotEmpty;
    }
    if (removed) setState(() {});
  }

  /// Brings back, at the end of the session, the cards of [vocab] suspended
  /// or turned off this session that an edit made active again, so they are
  /// answered and count in the session again (#390). Undo of the suspend or
  /// turn-off takes the copy back out.
  void _requeueActiveAgain(VocabItem vocab) {
    final provider = context.read<AppProvider>();
    var added = false;
    for (final entry in _undoStack) {
      if (entry is! OutOfReviewsRecord) continue;
      final item = entry.item;
      if (item.vocab.id != vocab.id || !item.card.isActive) continue;
      final requeued = entry.requeued;
      if (requeued != null && _queue.any((i) => identical(i, requeued))) {
        continue;
      }
      final ahead = _queue.skip(_answeredCount);
      if (ahead.any((i) => i.card.id == item.card.id)) continue;
      final copy = StudyCardItem(
        vocab: item.vocab,
        card: item.card,
        lesson: item.lesson,
        sentence: provider.getRandomSentenceForVocab(item.vocab),
      );
      _queue.add(copy);
      entry.requeued = copy;
      if (entry.wasInAgainSet) _againCardIds.add(item.card.id);
      added = true;
    }
    if (added) setState(() {});
  }

  /// Re-picks the sentences of the cards still to come that show [vocab],
  /// after its sentences changed: one deselected is swapped out, and a card
  /// that had none shows one just added.
  void _refreshSentencesOf(VocabItem vocab) {
    final changed = refreshStaleSentences(
      provider: context.read<AppProvider>(),
      queue: _queue,
      fromIndex: _currentIndex,
      vocab: vocab,
    );
    setState(() {});
    if (changed) _triggerPreload(_currentIndex);
  }

  // Only the card being answered can be reset: a card already rated this
  // position has history (undo, re-rate) that a reset would leave stale. A
  // card that is still New has nothing to reset.
  @override
  bool get _canResetCurrentCard =>
      _isAnswerRevealed &&
      _currentIndex < _queue.length &&
      !_isReviewingPast &&
      _queue[_currentIndex].card.status != SrsStatus.isNew;

  @override
  Future<void> _confirmResetCurrentCard() async {
    if (!_canResetCurrentCard) return;
    final item = _queue[_currentIndex];
    final direction = _directionLabel(item);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Reset this card for "${item.vocab.targetWord}"?'),
        content: Text(
          'This resets the $direction card\'s repetitions, interval, and '
          'review dates back to New, and leaves it out of the rest of this '
          'session, like a suspend. The other direction is not affected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reset to New'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    // The card may have moved on while the dialog was open.
    if (_currentIndex >= _queue.length || _queue[_currentIndex] != item) return;
    await _resetCurrentCard(item, direction);
  }

  /// Resets the card on screen to New and leaves it out of the rest of the
  /// session unrated, like a suspend: it keeps its place, as a rated card
  /// does, and the next card comes up. Undo restores its progress and puts
  /// it back on screen.
  Future<void> _resetCurrentCard(StudyCardItem item, String direction) async {
    context.read<AudioService>().stop();
    final provider = context.read<AppProvider>();
    final index = _currentIndex;
    final before = ReviewHistoryRecord.capture(
      queueIndex: index,
      card: item.card,
      rating: SrsRating.again,
    );
    final saved = provider.resetCardSrs(item.card);
    setState(() {
      final skipped = _skipCurrentCard();
      _undoStack.add(
        ResetRecord(
          item: item,
          index: skipped.index,
          removed: skipped.removed,
          wasInAgainSet: skipped.wasInAgainSet,
          before: before,
        ),
      );
    });
    _triggerPreload(_currentIndex);
    await saved;
    if (!mounted) return;
    _showSnack('Reset "${item.vocab.targetWord}" ($direction) to New.');
  }

  @override
  void _undoReset(ResetRecord record) {
    record.before.restore();
    context.read<AppProvider>().saveCards([record.item.card]);
    setState(() => _unskip(record));
    _showSnack('Undid reset of "${record.item.vocab.targetWord}".');
  }

  @override
  void _openAiDiscussion(StudyCardItem item) {
    final sentence = item.sentence;
    showDialog<void>(
      context: context,
      builder: (_) => AiDiscussionDialog(
        discussionId: AiDiscussionIds.forVocab(item.vocab.id),
        targetWord: item.vocab.targetWord,
        translation: item.vocab.translation,
        targetLanguage: item.lesson.targetLanguage,
        meaningLanguage: item.lesson.aiMeaningLanguage,
        categories: item.vocab.categoryLabels,
        vocab: item.vocab,
        sentenceTarget: sentence == null
            ? null
            : item.vocab.targetTextFor(sentence),
        sentenceTranslation: sentence == null
            ? null
            : item.vocab.translationTextFor(sentence),
      ),
    ).then((_) {
      // The chat may have added example sentences to the word, or opened it
      // in the word editor.
      if (mounted) _followEditOf(item);
    });
  }

  /// Whether going back would leave cards of a started session unanswered:
  /// an answer was shown, or something was rated or skipped, and cards are
  /// still to come. Leaving a session not yet started, or a finished one,
  /// needs no warning.
  bool get _leavingDropsCards =>
      (_isAnswerRevealed || _undoStack.isNotEmpty) &&
      _currentIndex < _queue.length;

  /// Asked when back is pressed in a started session: stay, leave, or wrap
  /// up instead, which keeps the mistakes and a few reviews.
  Future<void> _confirmLeave() async {
    if (_confirmingLeave) return;
    _confirmingLeave = true;
    final left = distinctCardCount(_queue.sublist(_answeredCount));
    final mistakes = _againCardIds.length;
    final canWrapUp = !_wrappedUp;
    final choice = await showDialog<LeaveReviewChoice>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Leave this review?'),
        content: Text(
          [
            'Your answers so far are saved. '
                '$left ${left == 1 ? 'card is' : 'cards are'} left in this '
                'session.',
            if (mistakes > 0)
              '$mistakes ${mistakes == 1 ? 'card' : 'cards'} you got wrong '
                  '${mistakes == 1 ? 'has' : 'have'} not been answered again '
                  'yet.',
            if (canWrapUp)
              'Wrap up instead to finish with your mistakes and at most '
                  '$wrapUpReviewCount more reviews.',
          ].join('\n\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, LeaveReviewChoice.stay),
            child: const Text('Stay'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, LeaveReviewChoice.leave),
            child: const Text('Leave'),
          ),
          if (canWrapUp)
            FilledButton(
              onPressed: () => Navigator.pop(ctx, LeaveReviewChoice.wrapUp),
              child: const Text('Wrap up'),
            ),
        ],
      ),
    );
    _confirmingLeave = false;
    if (!mounted) return;
    switch (choice) {
      case LeaveReviewChoice.leave:
        // Navigator.pop ignores canPop, so this leaves without asking again.
        Navigator.of(context).pop();
      case LeaveReviewChoice.wrapUp:
        _wrapUp();
      case LeaveReviewChoice.stay || null:
        break;
    }
  }
}

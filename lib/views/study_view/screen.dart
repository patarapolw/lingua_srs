part of '../study_view.dart';

/// Building the study screen.
mixin _ScreenArea on _StudyViewStateBase {
  Widget _notePanel(BuildContext context, String title, String content) {
    if (content.trim().isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.labelMedium),
          const SizedBox(height: 6),
          MarkdownContent(content: content),
        ],
      ),
    );
  }

  Widget _disambiguationCue(BuildContext context, String cue) {
    if (cue.trim().isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colorScheme.tertiaryContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: MarkdownContent(
            content: cue,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onTertiaryContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildScreen(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<AppProvider>();

    if (_queue.isEmpty || _currentIndex >= _queue.length) {
      final isMistakesMode = widget.recentMistakesOnly;
      // A preview postpones nothing: its cards are still new.
      final hasPostponedCard = !_isPreview && _againCardIds.length == 1;

      return Scaffold(
        appBar: AppBar(
          title: Text(
            isMistakesMode
                ? 'Recent Mistakes Complete'
                : _isPreview
                ? 'Preview Complete'
                : 'Study Complete',
          ),
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                hasPostponedCard
                    ? Icons.pending_actions_rounded
                    : Icons.check_circle_outline_rounded,
                size: 72,
                color: hasPostponedCard
                    ? Colors.amber.shade700
                    : Colors.green.shade600,
              ),
              const SizedBox(height: 16),
              Text(
                isMistakesMode
                    ? (hasPostponedCard
                          ? 'Mistakes Review Finished'
                          : 'All Recent Mistakes Cleared!')
                    : 'Session Complete!',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                hasPostponedCard
                    ? '1 difficult card was postponed for your next review session.'
                    : (_queue.isEmpty && !_wrappedUp
                          ? 'No cards found matching this queue.'
                          : 'You have completed all cards in this review queue.'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('Back to Lessons'),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 16),
                  if (_undoStack.isNotEmpty) ...[
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.undo),
                      label: Text(
                        _showKeyHints ? 'Undo Last Card (Z)' : 'Undo Last Card',
                      ),
                      onPressed: _undo,
                    ),
                    const SizedBox(width: 16),
                  ],
                  if (_wrapUpRecord?.removed.isNotEmpty ?? false) ...[
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.redo),
                      label: Text(
                        _showKeyHints ? 'Cancel Wrap Up (W)' : 'Cancel Wrap Up',
                      ),
                      onPressed: _resumeSession,
                    ),
                    const SizedBox(width: 16),
                  ],
                  if (hasPostponedCard) ...[
                    FilledButton.icon(
                      icon: const Icon(Icons.replay),
                      label: const Text('Retry Remaining Card'),
                      onPressed: () {
                        final remainingCardId = _againCardIds.first;
                        final retryQueue = provider
                            .getStudyQueue(dueOnly: false)
                            .where((item) => item.card.id == remainingCardId)
                            .toList();
                        setState(() => _startSession(retryQueue));
                      },
                    ),
                  ] else if (_isPreview) ...[
                    FilledButton.icon(
                      icon: const Icon(Icons.preview_outlined),
                      label: const Text('Preview Again'),
                      onPressed: () => setState(
                        () => _startSession(
                          previewQueue(widget.previewCards!, Random()),
                        ),
                      ),
                    ),
                  ] else if (isMistakesMode) ...[
                    FilledButton.icon(
                      icon: const Icon(Icons.refresh),
                      label: const Text('Review Mistakes Again'),
                      onPressed: () {
                        final reloadQueue = provider.getStudyQueue(
                          lessonId: widget.lessonId,
                          dueOnly: false,
                          mistakesOnly: true,
                        );
                        setState(() => _startSession(reloadQueue));
                      },
                    ),
                  ] else
                    for (final (index, mode) in cramChoicesAfterSession(
                      lessonCram: widget.lessonId != null,
                      canLearnNew:
                          widget.lessonId != null &&
                          provider.learnableNewCardCount(widget.lessonId!) > 0,
                    ).indexed) ...[
                      if (index > 0) const SizedBox(width: 16),
                      FilledButton.icon(
                        icon: Icon(cramModeIcon(mode)),
                        label: Text(cramButtonLabel(mode)),
                        onPressed: () => _startCram(mode),
                      ),
                    ],
                ],
              ),
            ],
          ),
        ),
      );
    }

    final item = _queue[_currentIndex];
    final isTargetToNative = item.isTargetToNative;
    final total = distinctCardCount(_queue);
    final currentNumber = distinctProgress(_queue, _currentIndex);
    final canGoBack = _currentIndex > 0;
    final canGoForward = _currentIndex < _answeredCount;
    final canUndo = _undoStack.isNotEmpty;
    final canChangeSentence = _canChangeSentence;

    const overflowWidthCutoff = 700;
    final isNarrow = MediaQuery.sizeOf(context).width < overflowWidthCutoff;

    PopupMenuItem<String> moreItem(
      String value,
      IconData icon,
      String title, {
      bool enabled = true,
    }) => PopupMenuItem<String>(
      value: value,
      enabled: enabled,
      child: ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon),
        title: Text(title),
      ),
    );

    _focusShortcutsOnNewCard();
    return Focus(
      focusNode: _keyboardFocusNode,
      autofocus: true,
      onFocusChange: _reclaimKeyboardFocus,
      onKeyEvent: (_, event) => _handleKeyEvent(event),
      child: Scaffold(
        appBar: AppBar(
          title: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Same progress text in Study and Mistakes review. Wide
                    // screens add a small line above (mistakes label or unit
                    // title); narrow screens have no room for it.
                    if (!isNarrow && widget.recentMistakesOnly)
                      Text(
                        'Recent Mistakes Review',
                        style: Theme.of(context).textTheme.labelSmall,
                      )
                    else if (!isNarrow && _isPreview)
                      Text(
                        widget.previewLabel == null
                            ? 'Preview: not added to reviews'
                            : 'Preview · ${widget.previewLabel}: '
                                  'not added to reviews',
                        style: Theme.of(context).textTheme.labelSmall,
                      )
                    else if (!isNarrow && _cramMode != null)
                      Text(
                        cramModeTitle(_cramMode!),
                        style: Theme.of(context).textTheme.labelSmall,
                      )
                    else if (!isNarrow &&
                        item.lesson.effectiveUnitTitle != null)
                      Text(
                        item.lesson.effectiveUnitTitle!,
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    if (isNarrow)
                      Text(
                        '$currentNumber / $total',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.fade,
                      )
                    else
                      Text(
                        '${item.lesson.displayTitle} ($currentNumber/$total)',
                      ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '✓ $rightCount',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.green.shade800,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '✗ $wrongCount',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.red.shade800,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            // Back button (without undoing)
            IconButton(
              icon: const Icon(Icons.chevron_left),
              tooltip: _showKeyHints
                  ? 'Previous Card (Left Arrow)'
                  : 'Previous Card',
              onPressed: canGoBack ? _navigateBack : null,
            ),
            // Forward button (no forward beyond unanswered cards)
            IconButton(
              icon: const Icon(Icons.chevron_right),
              tooltip: canGoForward
                  ? (_showKeyHints ? 'Next Card (Right Arrow)' : 'Next Card')
                  : 'Cannot go forward beyond unanswered cards',
              onPressed: canGoForward ? _navigateForward : null,
            ),
            if (MediaQuery.sizeOf(context).width >= overflowWidthCutoff) ...[
              IconButton(
                icon: const Icon(Icons.undo),
                tooltip: canUndo
                    ? (_showKeyHints ? 'Undo (Z / Ctrl+Z)' : 'Undo')
                    : 'Nothing to undo',
                onPressed: canUndo ? _undo : null,
              ),
              IconButton(
                tooltip: 'Autoplay audio',
                isSelected: provider.autoplayAudio,
                icon: const Icon(Icons.volume_off),
                selectedIcon: const Icon(Icons.volume_up),
                onPressed: provider.toggleAutoplay,
              ),
              IconButton(
                icon: const Icon(Icons.edit_outlined),
                tooltip: _showKeyHints ? 'Edit card (E)' : 'Edit card',
                onPressed: _isAnswerRevealed ? _openEditCurrentCard : null,
              ),
            ],
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (value) {
                switch (value) {
                  case 'undo':
                    _undo();
                  case 'autoplay':
                    provider.toggleAutoplay();
                  case 'edit':
                    _openEditCurrentCard();
                  case 'ai':
                    _openAiDiscussion(item);
                  case 'reset':
                    _confirmResetCurrentCard();
                  case 'back':
                    _sendCurrentCardToBack();
                  case 'suspend':
                    _confirmSuspendCurrentCard();
                  case 'wrapup':
                    _toggleWrapUp();
                  case 'sentence':
                    _changeSentence();
                }
              },
              itemBuilder: (context) => [
                if (MediaQuery.sizeOf(context).width < overflowWidthCutoff) ...[
                  moreItem(
                    'undo',
                    Icons.undo,
                    _showKeyHints ? 'Undo (Z / Ctrl+Z)' : 'Undo',
                    enabled: canUndo,
                  ),
                  // The icon shows the current state; the title says what
                  // tapping does.
                  moreItem(
                    'autoplay',
                    provider.autoplayAudio ? Icons.volume_up : Icons.volume_off,
                    provider.autoplayAudio
                        ? 'Turn autoplay off'
                        : 'Turn autoplay on',
                  ),
                  moreItem(
                    'edit',
                    Icons.edit_outlined,
                    _showKeyHints ? 'Edit card (E)' : 'Edit card',
                    enabled: _isAnswerRevealed,
                  ),
                ],
                if (provider.showAi)
                  moreItem(
                    'ai',
                    Icons.forum_outlined,
                    'Ask AI',
                    enabled: _isAnswerRevealed,
                  ),
                moreItem(
                  'sentence',
                  Icons.swap_horiz,
                  _showKeyHints ? 'Change sentence (N)' : 'Change sentence',
                  enabled: _canChangeSentence,
                ),
                const PopupMenuDivider(),
                moreItem(
                  'back',
                  Icons.low_priority,
                  _showKeyHints ? 'Send to back (B)' : 'Send to back',
                  enabled: _canSendCurrentCardToBack,
                ),
                moreItem(
                  'suspend',
                  Icons.pause_circle_outline,
                  _showKeyHints ? 'Suspend (P)' : 'Suspend',
                  enabled: _isOnUnansweredCard,
                ),
                moreItem(
                  'reset',
                  Icons.restart_alt,
                  'Reset to New',
                  enabled: _canResetCurrentCard,
                ),
                // Unlike autoplay, the icon shows the action, like the
                // other items: finish up, or carry on with the full session.
                moreItem(
                  'wrapup',
                  _wrappedUp ? Icons.redo : Icons.sports_score,
                  switch ((_wrappedUp, _showKeyHints)) {
                    (true, true) => 'Cancel wrap up (W)',
                    (true, false) => 'Cancel wrap up',
                    (false, true) => 'Wrap up session (W)',
                    (false, false) => 'Wrap up session',
                  },
                ),
                if (LanguageSupport.of(item.lesson.targetLanguage)
                    .hasPronunciationLine) ...[
                  const PopupMenuDivider(),
                  PronunciationToggleMenuEntry(enabled: _isAnswerRevealed),
                ],
              ],
            ),
            const SizedBox(width: 8),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(6),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final totalWidth = constraints.maxWidth;
                final totalCards = _queue.isEmpty
                    ? 1
                    : distinctCardCount(_queue);
                final rightWidth =
                    (rightCount / totalCards).clamp(0.0, 1.0) * totalWidth;
                final wrongWidth =
                    (wrongCount / totalCards).clamp(0.0, 1.0) * totalWidth;
                final remainingWidth = max(
                  0.0,
                  totalWidth - rightWidth - wrongWidth,
                );

                return SizedBox(
                  height: 6,
                  child: Row(
                    children: [
                      if (rightWidth > 0)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: rightWidth,
                          color: Colors.green.shade600,
                        ),
                      if (wrongWidth > 0)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: wrongWidth,
                          color: Colors.red.shade600,
                        ),
                      if (remainingWidth > 0)
                        Expanded(
                          child: Container(
                            color: theme.colorScheme.surfaceContainerHighest,
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
        body: SafeArea(
          child: Column(
            children: [
              // Flashcard Canvas
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: InkWell(
                        onTap: _isAnswerRevealed ? null : _toggleFlip,
                        borderRadius: BorderRadius.circular(20),
                        child: Card(
                          elevation: 4,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Stack(
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(28),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    // Top Badges Row
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        // Same colour as the New badge in the
                                        // lesson list; explains the two buttons.
                                        if (_unscheduledChip case (
                                          :final label,
                                          :final tooltip,
                                        ))
                                          Tooltip(
                                            message: tooltip,
                                            child: Chip(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              side: BorderSide.none,
                                              avatar: Icon(
                                                Icons.event_busy_outlined,
                                                size: 16,
                                                color: theme
                                                    .colorScheme
                                                    .onSecondaryContainer,
                                              ),
                                              label: Text(label),
                                              backgroundColor: theme
                                                  .colorScheme
                                                  .secondaryContainer,
                                              labelStyle: TextStyle(
                                                color: theme
                                                    .colorScheme
                                                    .onSecondaryContainer,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        if (_isFreshCard)
                                          Chip(
                                            visualDensity:
                                                VisualDensity.compact,
                                            side: BorderSide.none,
                                            label: const Text('NEW'),
                                            backgroundColor:
                                                theme.colorScheme.tertiary,
                                            labelStyle: TextStyle(
                                              color:
                                                  theme.colorScheme.onTertiary,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        Chip(
                                          visualDensity: VisualDensity.compact,
                                          avatar: Icon(
                                            isTargetToNative
                                                ? Icons.translate
                                                : Icons.format_paint,
                                            size: 16,
                                          ),
                                          label: Text(
                                            isTargetToNative
                                                ? item.lesson.directionLabel(
                                                    toNative: true,
                                                  )
                                                : item.lesson.directionLabel(
                                                    toNative: false,
                                                  ),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          backgroundColor: theme
                                              .colorScheme
                                              .primaryContainer,
                                          labelStyle: TextStyle(
                                            color: theme
                                                .colorScheme
                                                .onPrimaryContainer,
                                          ),
                                        ),
                                        Chip(
                                          visualDensity: VisualDensity.compact,
                                          label: Text(
                                            item.vocab.pos
                                                .replaceAll('_', ' ')
                                                .toUpperCase(),
                                          ),
                                          backgroundColor: theme
                                              .colorScheme
                                              .surfaceContainerHighest,
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: _isAnswerRevealed
                                                ? Colors.green.withValues(
                                                    alpha: 0.15,
                                                  )
                                                : Colors.blue.withValues(
                                                    alpha: 0.15,
                                                  ),
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: Text(
                                            _isAnswerRevealed
                                                ? 'BACK'
                                                : 'FRONT',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: _isAnswerRevealed
                                                  ? Colors.green.shade800
                                                  : Colors.blue.shade800,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 24),

                                    // ---------------- FRONT VIEW ----------------
                                    if (!_isAnswerRevealed) ...[
                                      if (isTargetToNative) ...[
                                        // KO -> EN: Target Word on Front
                                        Center(
                                          child: Text(
                                            item.vocab.targetWord,
                                            style: theme.textTheme.displaySmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.bold,
                                                  color:
                                                      theme.colorScheme.primary,
                                                ),
                                          ),
                                        ),
                                        _disambiguationCue(
                                          context,
                                          item.vocab.frontHintFor(
                                            CardDirection.targetToNative,
                                          ),
                                        ),
                                        const SizedBox(height: 20),
                                        // One Random Sentence always on front
                                        if (item.sentence != null)
                                          _withChangeSentenceButton(
                                            Container(
                                              padding: const EdgeInsets.all(16),
                                              decoration: BoxDecoration(
                                                color: theme
                                                    .colorScheme
                                                    .surfaceContainerHighest
                                                    .withValues(alpha: 0.4),
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                border: Border.all(
                                                  color: theme
                                                      .colorScheme
                                                      .outlineVariant,
                                                ),
                                              ),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.center,
                                                children: [
                                                  EmphasisText(
                                                    item.vocab.targetTextFor(
                                                      item.sentence!,
                                                    ),
                                                    style: theme
                                                        .textTheme
                                                        .titleMedium
                                                        ?.copyWith(height: 1.4),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                      ] else ...[
                                        // EN -> KO: Native prompt + One Random Sentence with CLOZE DELETION on Front
                                        Center(
                                          child: Text(
                                            item.vocab.translation,
                                            style: theme
                                                .textTheme
                                                .headlineMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.bold,
                                                  color:
                                                      theme.colorScheme.primary,
                                                ),
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                        _disambiguationCue(
                                          context,
                                          item.vocab.frontHintFor(
                                            CardDirection.nativeToTarget,
                                          ),
                                        ),
                                        const SizedBox(height: 20),
                                        // One Random Sentence with Cloze Deletion
                                        if (item.sentence != null)
                                          _withChangeSentenceButton(
                                            Container(
                                              padding: const EdgeInsets.all(16),
                                              decoration: BoxDecoration(
                                                color: theme
                                                    .colorScheme
                                                    .surfaceContainerHighest
                                                    .withValues(alpha: 0.5),
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                border: Border.all(
                                                  color: theme
                                                      .colorScheme
                                                      .primary
                                                      .withValues(alpha: 0.35),
                                                  width: 1.5,
                                                ),
                                              ),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.center,
                                                children: [
                                                  const SizedBox(height: 10),
                                                  EmphasisText(
                                                    item.vocab.clozeFor(
                                                      item.sentence!,
                                                    ),
                                                    style: theme
                                                        .textTheme
                                                        .titleLarge
                                                        ?.copyWith(
                                                          height: 1.4,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                      ],

                                      const SizedBox(height: 12),
                                      AnswerWorkspace(
                                        key: ValueKey(
                                          'answer-$_currentIndex-${item.card.id}',
                                        ),
                                        onSubmit: _submitAnswerWorkspace,
                                      ),
                                    ]
                                    // ---------------- BACK VIEW ----------------
                                    else ...[
                                      // Back Header: Target Word & Translation
                                      Center(
                                        child: Column(
                                          children: [
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Flexible(
                                                  child: CharacterZoom.tappable(
                                                    context: context,
                                                    vocab: item.vocab,
                                                    child: Text(
                                                      item.vocab.targetWord,
                                                      style: theme
                                                          .textTheme
                                                          .headlineMedium
                                                          ?.copyWith(
                                                            fontWeight:
                                                                FontWeight.bold,
                                                            color: theme
                                                                .colorScheme
                                                                .primary,
                                                          ),
                                                      textAlign:
                                                          TextAlign.center,
                                                    ),
                                                  ),
                                                ),
                                                AudioButton(
                                                  audioUrl: item
                                                      .vocab
                                                      .playableAudioUrl,
                                                  fallbackText:
                                                      item.vocab.speechText,
                                                  language: item
                                                      .lesson
                                                      .targetLanguage,
                                                  compact: true,
                                                ),
                                              ],
                                            ),
                                            VocabForms(vocab: item.vocab),
                                            PronunciationLine(
                                              text: item.vocab.targetWord,
                                              languageCode:
                                                  item.lesson.targetLanguage,
                                              target: PronunciationTarget
                                                  .vocabulary,
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              item.vocab.translation,
                                              style: theme.textTheme.titleLarge,
                                              textAlign: TextAlign.center,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 20),

                                      // Full Example Sentence
                                      if (item.sentence != null) ...[
                                        _withChangeSentenceButton(
                                          Container(
                                            padding: const EdgeInsets.all(16),
                                            decoration: BoxDecoration(
                                              color: theme
                                                  .colorScheme
                                                  .surfaceContainerHighest
                                                  .withValues(alpha: 0.3),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              border: Border.all(
                                                color: theme
                                                    .colorScheme
                                                    .outlineVariant,
                                              ),
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment
                                                          .spaceBetween,
                                                  children: [
                                                    Expanded(
                                                      child: EmphasisText(
                                                        item.vocab
                                                            .targetTextFor(
                                                              item.sentence!,
                                                            ),
                                                        style: theme
                                                            .textTheme
                                                            .titleMedium
                                                            ?.copyWith(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                            ),
                                                      ),
                                                    ),
                                                    AudioButton(
                                                      audioUrl: item
                                                          .sentence!
                                                          .playableAudioUrl,
                                                      fallbackText: item
                                                          .sentence!
                                                          .speechText,
                                                      language: item
                                                          .lesson
                                                          .targetLanguage,
                                                      compact: true,
                                                    ),
                                                  ],
                                                ),
                                                PronunciationLine(
                                                  text:
                                                      item.sentence!.targetText,
                                                  languageCode: item
                                                      .lesson
                                                      .targetLanguage,
                                                  centered: false,
                                                  target: PronunciationTarget
                                                      .sentence,
                                                ),
                                                const SizedBox(height: 6),
                                                SpoilerBlock(
                                                  key: ValueKey(
                                                    '$_currentIndex-${item.sentence!.id}',
                                                  ),
                                                  child: EmphasisText(
                                                    item.vocab
                                                        .translationTextFor(
                                                          item.sentence!,
                                                        ),
                                                    style: theme
                                                        .textTheme
                                                        .bodyMedium
                                                        ?.copyWith(
                                                          color: theme
                                                              .colorScheme
                                                              .onSurfaceVariant,
                                                        ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 16),
                                      ],
                                      AnswerWorkspace(
                                        key: ValueKey(
                                          'answer-$_currentIndex-${item.card.id}',
                                        ),
                                        onSubmit: _submitAnswerWorkspace,
                                      ),

                                      ReviewNotesEditor(
                                        key: ValueKey(
                                          'review-notes-$_currentIndex-${item.card.id}',
                                        ),
                                        card: item.card,
                                        lesson: item.lesson,
                                        onSave: (text) {
                                          item.card.backNotes = text;
                                          context
                                              .read<AppProvider>()
                                              .saveState();
                                          setState(() {});
                                        },
                                      ),
                                      if (item.sentence != null)
                                        _notePanel(
                                          context,
                                          'Sentence notes',
                                          item.sentence!.notes,
                                        ),

                                      // Notes (Markdown)
                                      if (item.vocab.notes.isNotEmpty) ...[
                                        Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.all(14),
                                          decoration: BoxDecoration(
                                            color: theme
                                                .colorScheme
                                                .secondaryContainer
                                                .withValues(alpha: 0.3),
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  const Icon(
                                                    Icons.info_outline,
                                                    size: 16,
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Text(
                                                    'Notes & Nuances:',
                                                    style: theme
                                                        .textTheme
                                                        .labelMedium,
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 6),
                                              MarkdownContent(
                                                content: item.vocab.notes,
                                                selectable: true,
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 16),
                                      ],

                                      // Flip back button
                                      Center(
                                        child: OutlinedButton.icon(
                                          icon: const Icon(Icons.flip_to_front),
                                          label: Text(
                                            _showKeyHints
                                                ? 'Flip back to Front (Space)'
                                                : 'Flip back to Front',
                                          ),
                                          onPressed: _toggleFlip,
                                        ),
                                      ),
                                    ],
                                    if (!_isAnswerRevealed) ...[
                                      const SizedBox(height: 16),
                                      Center(
                                        child: FilledButton.icon(
                                          style: FilledButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 36,
                                              vertical: 16,
                                            ),
                                            textStyle: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          icon: const Icon(Icons.touch_app),
                                          label: Text(
                                            _showKeyHints
                                                ? 'Show Answer (Space / Enter)'
                                                : 'Show Answer',
                                          ),
                                          onPressed: _revealAnswer,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              if (canChangeSentence && item.sentence != null)
                                _changeSentenceOverlay(item, theme),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // What was done to a card gone back to, and an Undo button
              // when that is the newest action, so Undo takes back this card.
              if (_isReviewingPast)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      Text(
                        pastCardStatus(
                          rating: _recordAt(_currentIndex)?.ratingGiven,
                          skip: _skipAt(_currentIndex),
                        ),
                        style: theme.textTheme.labelLarge,
                      ),
                      if (_canUndoCardOnScreen)
                        FilledButton.tonalIcon(
                          onPressed: _undo,
                          icon: const Icon(Icons.undo),
                          label: Text(_showKeyHints ? 'Undo (Z)' : 'Undo'),
                        ),
                    ],
                  ),
                ),

              // Bottom SRS Rating Bar (Accessible when answer revealed). A
              // suspended or skipped card has no rating to change.
              if (_isAnswerRevealed && !_isOnSkippedCard)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 8,
                        offset: const Offset(0, -3),
                      ),
                    ],
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.tonal(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Colors.red.shade100,
                                    foregroundColor: Colors.red.shade900,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                  ),
                                  onPressed: () => _rateCard(SrsRating.again),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        _showKeyHints ? 'Again [⌫]' : 'Again',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      if (!_isRepeatCard)
                                        Text(
                                          _nextIn(SrsRating.again),
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              if (!_offersOnlyAgainAndGood) ...[
                                const SizedBox(width: 10),
                                Expanded(
                                  child: FilledButton.tonal(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: Colors.orange.shade100,
                                      foregroundColor: Colors.orange.shade900,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 14,
                                      ),
                                    ),
                                    onPressed: () => _rateCard(SrsRating.hard),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                          'Hard',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          _nextIn(SrsRating.hard),
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 2,
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Colors.green.shade700,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                  ),
                                  onPressed: () => _rateCard(SrsRating.good),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        _showKeyHints
                                            ? 'Good [Enter ↵]'
                                            : 'Good',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                      ),
                                      if (!_isRepeatCard)
                                        Text(
                                          _nextIn(SrsRating.good),
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              if (!_offersOnlyAgainAndGood) ...[
                                const SizedBox(width: 10),
                                Expanded(
                                  child: FilledButton.tonal(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: Colors.blue.shade100,
                                      foregroundColor: Colors.blue.shade900,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 14,
                                      ),
                                    ),
                                    onPressed: () => _rateCard(SrsRating.easy),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                          'Easy',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          _nextIn(SrsRating.easy),
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (_showKeyHints) ...[
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  _offersOnlyAgainAndGood
                                      ? 'Shortcuts: [Space] Flip • [1 / ⌫] Again • [3 / Enter] Good • [← / →] Back/Fwd • [N] Sentence • [Z] Undo'
                                      : 'Shortcuts: [Space] Flip • [1] Again • [2] Hard • [3 / Enter] Good • [4] Easy • [⌫] Again • [← / →] Back/Fwd • [N] Sentence • [Z] Undo',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.outline,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

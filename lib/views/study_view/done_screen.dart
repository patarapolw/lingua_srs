part of '../study_view.dart';

/// The screen shown when no card is left: the session is done, or its queue
/// was empty from the start.
mixin _DoneScreenArea on _StudyViewStateBase {
  @override
  Widget _doneScreen(BuildContext context, AppProvider provider) {
    final theme = Theme.of(context);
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
}

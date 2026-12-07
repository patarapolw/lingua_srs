part of '../study_view.dart';

/// The study screen's app bar: the title with its progress and counts, the
/// navigation buttons, the ⋮ menu, and the progress bar below.
mixin _AppBarArea on _StudyViewStateBase {
  @override
  PreferredSizeWidget _studyAppBar(
    BuildContext context,
    _CardOnScreen card,
    AppProvider provider,
  ) {
    final canGoBack = card.canGoBack;
    final canGoForward = card.canGoForward;
    final canUndo = card.canUndo;
    return AppBar(
      title: _appBarTitle(context, card),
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
        if (MediaQuery.sizeOf(context).width >= _overflowWidthCutoff) ...[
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
        _moreMenu(card, provider),
        const SizedBox(width: 8),
      ],
      bottom: _progressBar(Theme.of(context)),
    );
  }

  /// The lesson (or session kind) and the card's place in the session, with
  /// the right and wrong counts, except on the narrowest phones.
  Widget _appBarTitle(BuildContext context, _CardOnScreen card) {
    final item = card.item;
    final isNarrow = card.isNarrow;
    final currentNumber = card.currentNumber;
    final total = card.total;
    return Row(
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
              else if (!isNarrow && item.lesson.effectiveUnitTitle != null)
                Text(
                  item.lesson.effectiveUnitTitle!,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              // The counter shrinks rather than being cut when its room is
              // too small for it: beside the ✓/✗ chips with a long total, or
              // with very large text (#448).
              if (isNarrow)
                FittedBox(
                  key: const ValueKey('study-counter'),
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    '$currentNumber / $total',
                    maxLines: 1,
                    softWrap: false,
                  ),
                )
              else
                Text('${item.lesson.displayTitle} ($currentNumber/$total)'),
            ],
          ),
        ),
        // The right and wrong counts. Below _countChipsWidthCutoff the
        // counter needs their room, and they move to the top of the ⋮ menu.
        if (MediaQuery.sizeOf(context).width >= _countChipsWidthCutoff)
          ..._countChips(),
      ],
    );
  }

  /// The right (✓) and wrong (✗) counts, as two small chips.
  List<Widget> _countChips() => [
    _countChip('✓ $rightCount', Colors.green),
    const SizedBox(width: 6),
    _countChip('✗ $wrongCount', Colors.red),
  ];

  /// The ⋮ menu: the actions that have no button, and on narrow screens the
  /// app bar's Undo, Autoplay and Edit buttons. On the narrowest phones it
  /// starts with the right and wrong counts, which the app bar has no room
  /// for.
  Widget _moreMenu(_CardOnScreen card, AppProvider provider) {
    final item = card.item;
    final canUndo = card.canUndo;
    return PopupMenuButton<String>(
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
        if (MediaQuery.sizeOf(context).width < _countChipsWidthCutoff) ...[
          PopupMenuItem<String>(
            key: const ValueKey('more-menu-counts'),
            enabled: false,
            child: Row(children: _countChips()),
          ),
          const PopupMenuDivider(),
        ],
        if (MediaQuery.sizeOf(context).width < _overflowWidthCutoff) ...[
          _moreItem(
            'undo',
            Icons.undo,
            _showKeyHints ? 'Undo (Z / Ctrl+Z)' : 'Undo',
            enabled: canUndo,
          ),
          // The icon shows the current state; the title says what
          // tapping does.
          _moreItem(
            'autoplay',
            provider.autoplayAudio ? Icons.volume_up : Icons.volume_off,
            provider.autoplayAudio ? 'Turn autoplay off' : 'Turn autoplay on',
          ),
          _moreItem(
            'edit',
            Icons.edit_outlined,
            _showKeyHints ? 'Edit card (E)' : 'Edit card',
            enabled: _isAnswerRevealed,
          ),
        ],
        if (provider.showAi)
          _moreItem(
            'ai',
            Icons.forum_outlined,
            'Ask AI',
            enabled: _isAnswerRevealed,
          ),
        _moreItem(
          'sentence',
          Icons.swap_horiz,
          _showKeyHints ? 'Change sentence (N)' : 'Change sentence',
          enabled: _canChangeSentence,
        ),
        const PopupMenuDivider(),
        _moreItem(
          'back',
          Icons.low_priority,
          _showKeyHints ? 'Send to back (B)' : 'Send to back',
          enabled: _canSendCurrentCardToBack,
        ),
        _moreItem(
          'suspend',
          Icons.pause_circle_outline,
          _showKeyHints ? 'Suspend (P)' : 'Suspend',
          enabled: _isOnUnansweredCard,
        ),
        _moreItem(
          'reset',
          Icons.restart_alt,
          'Reset to New',
          enabled: _canResetCurrentCard,
        ),
        // Unlike autoplay, the icon shows the action, like the
        // other items: finish up, or carry on with the full session.
        _moreItem(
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
    );
  }

  /// The right, wrong and remaining parts of the session, under the app bar.
  /// See [sessionBarCounts].
  PreferredSizeWidget _progressBar(ThemeData theme) {
    final counts = sessionBarCounts(
      queue: _queue,
      history: _history,
      undoStack: _undoStack,
      judgeByLatest: _isMistakesMode,
    );
    final totalCards = max(1, counts.total);
    const duration = Duration(milliseconds: 200);
    // The parts' shares of the bar are animated, not their widths, and the
    // red part never takes more than the green leaves: a red card turning
    // green, or the total changing, never overflows the bar.
    return PreferredSize(
      preferredSize: const Size.fromHeight(6),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: (counts.right / totalCards).clamp(0.0, 1.0)),
        duration: duration,
        builder: (context, right, _) => TweenAnimationBuilder<double>(
          tween: Tween(end: (counts.wrong / totalCards).clamp(0.0, 1.0)),
          duration: duration,
          builder: (context, wrong, _) => LayoutBuilder(
            builder: (context, constraints) {
              final totalWidth = constraints.maxWidth;
              final rightWidth = right * totalWidth;
              final wrongWidth = min(wrong, 1 - right) * totalWidth;
              return SizedBox(
                key: const ValueKey('session-progress-bar'),
                height: 6,
                child: Row(
                  // A ColoredBox without a child takes the least height it
                  // may: stretch the parts to the bar's.
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      key: const ValueKey('session-progress-right'),
                      width: rightWidth,
                      child: ColoredBox(color: Colors.green.shade600),
                    ),
                    SizedBox(
                      key: const ValueKey('session-progress-wrong'),
                      width: wrongWidth,
                      child: ColoredBox(color: Colors.red.shade600),
                    ),
                    Expanded(
                      child: ColoredBox(
                        key: const ValueKey('session-progress-remaining'),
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
    );
  }
}

PopupMenuItem<String> _moreItem(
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

/// One of the app bar's count chips: [text] in bold [color] on a pale tint
/// of it.
Widget _countChip(String text, MaterialColor color) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
  decoration: BoxDecoration(
    color: color.withValues(alpha: 0.15),
    borderRadius: BorderRadius.circular(6),
  ),
  child: Text(
    text,
    style: TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.bold,
      color: color.shade800,
    ),
  ),
);

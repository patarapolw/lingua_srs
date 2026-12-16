part of '../study_view.dart';

/// Below this width the app bar's Undo, Autoplay and Edit buttons move into
/// the ⋮ menu, and the title drops its small line and the lesson title.
const _overflowWidthCutoff = 700;

/// Below this width the app bar's previous, next and ⋮ buttons take less
/// room, to leave more for the counter beside the ✓/✗ chips (#448). The
/// person's foldable, folded (about 411 dp), keeps the usual sizes.
const _compactAppBarWidthCutoff = 400;

/// The least the counter may shrink to beside the ✓/✗ chips on a narrow
/// screen, as a share of its size. Where it would have to shrink more, the
/// chips move to the ⋮ menu (#448).
const _minCounterScale = 0.7;

/// What the study screen shows for the card on screen, worked out once per
/// build and passed to each part of the screen.
typedef _CardOnScreen = ({
  StudyCardItem item,
  int currentNumber,
  int total,
  bool canGoBack,
  bool canGoForward,
  bool canUndo,
  bool canChangeSentence,
  bool isNarrow,
});

/// Building the study screen: the done screen when no card is left, or else
/// the app bar, the card, and the bars below it, each built by its own part.
mixin _ScreenArea on _StudyViewStateBase {
  Widget _buildScreen(BuildContext context) {
    final provider = context.watch<AppProvider>();

    if (!_queueReady) return Scaffold(appBar: AppBar());
    _focusShortcutsOnNewCard();
    if (_isOnDoneScreen) return _withShortcuts(_doneScreen(context, provider));

    final leftOut = _leftOutCardIds;
    final currentNumber = distinctProgress(
      _queue,
      _currentIndex,
      leftOut: leftOut,
    );
    final _CardOnScreen card = (
      item: _queue[_currentIndex],
      currentNumber: currentNumber,
      // At least the card on screen, when it is one left out.
      total: max(currentNumber, distinctCardCount(_queue, leftOut: leftOut)),
      canGoBack: _currentIndex > 0,
      canGoForward: _currentIndex < _answeredCount,
      canUndo: _undoStack.isNotEmpty,
      canChangeSentence: _canChangeSentence,
      isNarrow: MediaQuery.sizeOf(context).width < _overflowWidthCutoff,
    );

    return _withShortcuts(
      Scaffold(
        appBar: _studyAppBar(context, card, provider),
        body: SafeArea(
          child: Column(
            children: [
              // Flashcard Canvas
              Expanded(child: _flashcard(context, card)),

              // What was done to a card gone back to, and an Undo button
              // when that is the newest action, so Undo takes back this card.
              if (_isReviewingPast) _pastCardBar(context),

              // Bottom SRS Rating Bar (Accessible when answer revealed). A
              // suspended or skipped card has no rating to change.
              if (_isAnswerRevealed && !_isOnSkippedCard) _ratingBar(context),
            ],
          ),
        ),
      ),
    );
  }

  /// Sends the keys pressed on [screen] to [_handleKeyEvent]. The card and
  /// the done screen both go through it, at the same place in the tree, so
  /// the done screen keeps its shortcuts too (#548).
  Widget _withShortcuts(Widget screen) => Focus(
    focusNode: _keyboardFocusNode,
    autofocus: true,
    onFocusChange: _reclaimKeyboardFocus,
    onKeyEvent: (_, event) => _handleKeyEvent(event),
    child: screen,
  );
}

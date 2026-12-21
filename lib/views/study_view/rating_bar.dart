part of '../study_view.dart';

/// The bars under the card: what was done to a card gone back to, and the
/// rating buttons.
mixin _RatingBarArea on _StudyViewStateBase {
  @override
  Widget _pastCardBar(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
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
    );
  }

  @override
  Widget _ratingBar(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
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
              _ratingButtons(),
              if (_showKeyHints) ...[
                const SizedBox(height: 6),
                // Wraps: the whole list is wider than the 720 column in
                // the Windows font.
                Text(
                  _shortcutHints,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.outline,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// The shortcuts under the rating buttons. After a typed reading checked
  /// wrong, Enter is Again's.
  String get _shortcutHints {
    final again = _suggestsAgain ? '[1 / ⌫ / Enter] Again' : '[1 / ⌫] Again';
    final good = _suggestsAgain ? '[3] Good' : '[3 / Enter] Good';
    return _offersOnlyAgainAndGood
        ? 'Shortcuts: [Space] Flip • $again • $good • [← / →] Back/Fwd • [N] Sentence • [Z] Undo'
        : 'Shortcuts: [Space] Flip • $again • [2] Hard • $good • [4] Easy • [← / →] Back/Fwd • [N] Sentence • [Z] Undo';
  }

  /// Again, Hard, Good and Easy, or only Again and Good.
  ///
  /// Good is the wide, filled one, which Enter presses; after a typed
  /// reading checked wrong, Again is, and Enter presses Again instead.
  Widget _ratingButtons() {
    final again = _suggestsAgain;
    return Row(
      children: [
        Expanded(
          flex: again ? 2 : 1,
          child: FilledButton(
            key: const ValueKey('rate-again'),
            style: FilledButton.styleFrom(
              backgroundColor: again
                  ? Colors.red.shade700
                  : Colors.red.shade100,
              foregroundColor: again ? Colors.white : Colors.red.shade900,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: () => _rateCard(SrsRating.again),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  !_showKeyHints
                      ? 'Again'
                      : again
                      ? 'Again [Enter ↵]'
                      : 'Again [⌫]',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: again ? 16 : null,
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
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: () => _rateCard(SrsRating.hard),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Hard',
                    style: TextStyle(fontWeight: FontWeight.bold),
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
          flex: again ? 1 : 2,
          child: FilledButton(
            key: const ValueKey('rate-good'),
            style: FilledButton.styleFrom(
              backgroundColor: again
                  ? Colors.green.shade100
                  : Colors.green.shade700,
              foregroundColor: again ? Colors.green.shade900 : Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: () => _rateCard(SrsRating.good),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  !_showKeyHints
                      ? 'Good'
                      : again
                      ? 'Good [3]'
                      : 'Good [Enter ↵]',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: again ? null : 16,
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
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: () => _rateCard(SrsRating.easy),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Easy',
                    style: TextStyle(fontWeight: FontWeight.bold),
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
    );
  }
}

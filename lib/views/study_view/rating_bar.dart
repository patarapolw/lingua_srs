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
    );
  }

  /// Again, Hard, Good and Easy, or only Again and Good.
  Widget _ratingButtons() {
    return Row(
      children: [
        Expanded(
          child: FilledButton.tonal(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade100,
              foregroundColor: Colors.red.shade900,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: () => _rateCard(SrsRating.again),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _showKeyHints ? 'Again [⌫]' : 'Again',
                  style: const TextStyle(fontWeight: FontWeight.bold),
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
          flex: 2,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.green.shade700,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: () => _rateCard(SrsRating.good),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _showKeyHints ? 'Good [Enter ↵]' : 'Good',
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

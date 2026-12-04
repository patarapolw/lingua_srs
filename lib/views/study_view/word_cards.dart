part of '../study_view.dart';

/// The word on screen and its cards: turning the other direction on or off,
/// suspending or unsuspending it, and copying the word into a new one.
mixin _WordCardsArea on _StudyViewStateBase {
  @override
  Future<void> _showCardsOfWord() async {
    if (_currentIndex >= _queue.length) return;
    final item = _queue[_currentIndex];
    await showDialog<void>(
      context: context,
      builder: (_) =>
          _WordCardsDialog(item: item, onLeftOut: _leaveOutOfSession),
    );
  }

  /// Takes the unanswered copies of [card], turned off or suspended from the
  /// word's cards, out of the rest of the session. Turning it back on does
  /// not bring them back: it is studied again from the next session.
  void _leaveOutOfSession(SrsCard card) {
    if (!mounted) return;
    setState(() {
      removeCardFromSession(
        card: card,
        queue: _queue,
        fromIndex: _answeredCount,
        againCardIds: _againCardIds,
      );
    });
    _triggerPreload(_currentIndex);
  }

  @override
  Future<void> _copyCurrentWord() async {
    if (_currentIndex >= _queue.length) return;
    final item = _queue[_currentIndex];
    final copy = item.vocab.copyAsNewWord();
    final saved = await VocabEditDialog.show(
      context,
      copy,
      lessonId: item.lesson.id,
      copyOf: item.vocab,
    );
    if (saved != true || !mounted) return;
    _showSnack(
      'Added "${copy.targetWord}" to ${item.lesson.displayTitle} '
      'as a new word.',
    );
  }
}

/// What a direction of a word is set to in [_WordCardsDialog].
enum _CardSetting { off, on, suspended }

/// Both directions of the word on screen, with what each is set to. The
/// card on screen is only shown: Suspend in the ⋮ menu sets it aside. The
/// other one can be turned on or off, or suspended.
class _WordCardsDialog extends StatelessWidget {
  const _WordCardsDialog({required this.item, required this.onLeftOut});

  final StudyCardItem item;

  /// Called when a card is turned off or suspended.
  final void Function(SrsCard card) onLeftOut;

  static _CardSetting _settingOf(SrsCard card) => !card.isEnabled
      ? _CardSetting.off
      : card.isSuspended
      ? _CardSetting.suspended
      : _CardSetting.on;

  void _set(BuildContext context, SrsCard card, _CardSetting setting) {
    unawaited(
      context.read<AppProvider>().setCardState(
        card,
        enabled: setting != _CardSetting.off,
        // Turned off, a card keeps its suspension, as the lesson's chips do.
        suspended: switch (setting) {
          _CardSetting.off => card.isSuspended,
          _CardSetting.on => false,
          _CardSetting.suspended => true,
        },
      ),
    );
    if (setting != _CardSetting.on) onLeftOut(card);
  }

  @override
  Widget build(BuildContext context) {
    // Rebuilds when a card changes.
    context.watch<AppProvider>();
    final theme = Theme.of(context);
    final vocab = item.vocab;
    final lesson = item.lesson;
    return AlertDialog(
      title: Text('Cards of "${vocab.targetWord}"'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final card in [
              vocab.cardTargetToNative,
              vocab.cardNativeToTarget,
            ]) ...[
              Text(
                lesson.directionLabel(
                  toNative: card.direction == CardDirection.targetToNative,
                ),
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 6),
              if (card.id == item.card.id)
                Text(
                  'On screen (${cardStatusLabel(card)}). '
                  'Suspend it from the ⋮ menu.',
                  style: theme.textTheme.bodySmall,
                )
              else ...[
                SegmentedButton<_CardSetting>(
                  key: ValueKey('word-card-${card.direction.name}'),
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: _CardSetting.off, label: Text('Off')),
                    ButtonSegment(value: _CardSetting.on, label: Text('On')),
                    ButtonSegment(
                      value: _CardSetting.suspended,
                      label: Text('Suspended'),
                    ),
                  ],
                  selected: {_settingOf(card)},
                  onSelectionChanged: (selected) =>
                      _set(context, card, selected.single),
                ),
                if (card.isActive) ...[
                  const SizedBox(height: 4),
                  Text(cardStatusLabel(card), style: theme.textTheme.bodySmall),
                ],
              ],
              const SizedBox(height: 16),
            ],
            Text(
              'Off: not studied. Suspended: set aside with its progress '
              'kept. Either leaves the card out of the rest of this session.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

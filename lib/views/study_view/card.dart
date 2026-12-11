part of '../study_view.dart';

/// The card in the middle of the study screen: its badges, its front with the
/// Show Answer button, or its back.
mixin _CardArea on _StudyViewStateBase {
  @override
  Widget _flashcard(BuildContext context, _CardOnScreen card) {
    final theme = Theme.of(context);
    final item = card.item;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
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
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _cardBadges(theme, item),
                        const SizedBox(height: 24),
                        if (!_isAnswerRevealed)
                          ..._cardFront(context, item)
                        else
                          ..._cardBack(context, item),
                        if (!_isAnswerRevealed) ...[
                          const SizedBox(height: 16),
                          _showAnswerButton(),
                        ],
                      ],
                    ),
                  ),
                  if (card.canChangeSentence && item.sentence != null)
                    _changeSentenceOverlay(item, theme),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The chips above the card: unscheduled, new, direction, part of speech,
  /// and which side is showing.
  Widget _cardBadges(ThemeData theme, StudyCardItem item) {
    final isTargetToNative = item.isTargetToNative;
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // Same colour as the New badge in the
        // lesson list; explains the two buttons.
        if (_unscheduledChip case (:final label, :final tooltip))
          Tooltip(
            message: tooltip,
            child: Chip(
              visualDensity: VisualDensity.compact,
              side: BorderSide.none,
              avatar: Icon(
                Icons.event_busy_outlined,
                size: 16,
                color: theme.colorScheme.onSecondaryContainer,
              ),
              label: Text(label),
              backgroundColor: theme.colorScheme.secondaryContainer,
              labelStyle: TextStyle(
                color: theme.colorScheme.onSecondaryContainer,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        if (_isFreshCard)
          Chip(
            visualDensity: VisualDensity.compact,
            side: BorderSide.none,
            label: const Text('NEW'),
            backgroundColor: theme.colorScheme.tertiary,
            labelStyle: TextStyle(
              color: theme.colorScheme.onTertiary,
              fontWeight: FontWeight.bold,
            ),
          ),
        Chip(
          visualDensity: VisualDensity.compact,
          avatar: Icon(
            isTargetToNative ? Icons.translate : Icons.format_paint,
            size: 16,
          ),
          label: Text(
            isTargetToNative
                ? item.lesson.directionLabel(toNative: true)
                : item.lesson.directionLabel(toNative: false),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: theme.colorScheme.primaryContainer,
          labelStyle: TextStyle(color: theme.colorScheme.onPrimaryContainer),
        ),
        Chip(
          visualDensity: VisualDensity.compact,
          label: Text(item.vocab.pos.replaceAll('_', ' ').toUpperCase()),
          backgroundColor: theme.colorScheme.surfaceContainerHighest,
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: _isAnswerRevealed
                ? Colors.green.withValues(alpha: 0.15)
                : Colors.blue.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            _isAnswerRevealed ? 'BACK' : 'FRONT',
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
    );
  }

  /// The front of the card: the prompt, its sentence, and the answer
  /// workspace.
  List<Widget> _cardFront(BuildContext context, StudyCardItem item) {
    final theme = Theme.of(context);
    final isTargetToNative = item.isTargetToNative;
    return [
      if (isTargetToNative) ...[
        // KO -> EN: Target Word on Front
        Center(
          child: Text(
            item.vocab.targetWord,
            style: theme.textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.primary,
            ),
          ),
        ),
        _disambiguationCue(
          context,
          item.vocab.frontHintFor(CardDirection.targetToNative),
        ),
        const SizedBox(height: 20),
        // One Random Sentence always on front
        if (item.sentence != null)
          _withChangeSentenceButton(
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.4,
                ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  EmphasisText(
                    item.vocab.targetTextFor(item.sentence!),
                    style: theme.textTheme.titleMedium?.copyWith(height: 1.4),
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
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.primary,
            ),
            textAlign: TextAlign.center,
          ),
        ),
        _disambiguationCue(
          context,
          item.vocab.frontHintFor(CardDirection.nativeToTarget),
        ),
        const SizedBox(height: 20),
        // One Random Sentence with Cloze Deletion
        if (item.sentence != null)
          _withChangeSentenceButton(
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.5,
                ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: theme.colorScheme.primary.withValues(alpha: 0.35),
                  width: 1.5,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const SizedBox(height: 10),
                  EmphasisText(
                    item.vocab.clozeFor(
                      item.sentence!,
                      target: LanguageSupport.of(item.lesson.targetLanguage),
                    ),
                    style: theme.textTheme.titleLarge?.copyWith(
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],

      const SizedBox(height: 12),
      AnswerWorkspace(
        key: ValueKey('answer-$_currentIndex-${item.card.id}'),
        onSubmit: _submitAnswerWorkspace,
      ),
    ];
  }

  Widget _showAnswerButton() {
    return Center(
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 16),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        icon: const Icon(Icons.touch_app),
        label: Text(
          _showKeyHints ? 'Show Answer (Space / Enter)' : 'Show Answer',
        ),
        onPressed: _revealAnswer,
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
            // A tap on the front flips the card; selectable text would take
            // it.
            selectable: false,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onTertiaryContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

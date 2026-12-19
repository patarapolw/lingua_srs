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
    final direction = item.card.direction;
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
          avatar: Icon(switch (direction.answer) {
            CardAnswer.meaning => Icons.translate,
            CardAnswer.word => Icons.format_paint,
            _ => Icons.record_voice_over_outlined,
          }, size: 16),
          label: Text(
            item.lesson.cardLabel(direction),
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
    final direction = item.card.direction;
    if (direction.isReading) return _readingFront(context, item);
    final isTargetToNative = direction.front == CardFront.word;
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
      ] else
        ..._meaningFront(context, item),

      const SizedBox(height: 12),
      _answerWorkspace(item),
    ];
  }

  /// The front of a card with the meaning on it: the meaning, its cue, and
  /// a sentence the word is blanked out of. A reading card asking for the
  /// reading from the meaning shows the same.
  List<Widget> _meaningFront(BuildContext context, StudyCardItem item) {
    final theme = Theme.of(context);
    return [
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
      _disambiguationCue(context, item.vocab.frontHintFor(item.card.direction)),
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
    ];
  }

  /// The answer box of [item], the same on its front and back. A reading
  /// card opens it to type in, with a keyboard's focus on desktop and web.
  @override
  Widget _answerWorkspace(StudyCardItem item) {
    final key = _answerKeyOf(item);
    final reading = item.card.direction.isReading;
    return AnswerWorkspace(
      key: ValueKey('answer-$key'),
      onSubmit: _submitAnswerWorkspace,
      typeFirst: reading && !_isAnswerRevealed,
      autofocus: _hasKeyboardAtHand,
      initialText: _typedAnswers[key] ?? '',
      onTextChanged: (text) => _typedAnswers[key] = text,
      hintText: reading ? 'Type the ${_answerName(item).toLowerCase()}…' : null,
    );
  }

  /// Desktop and web: a reading card's answer box takes focus. On a phone
  /// it would raise the keyboard over the card before it is read.
  bool get _hasKeyboardAtHand =>
      kIsWeb ||
      switch (defaultTargetPlatform) {
        TargetPlatform.windows ||
        TargetPlatform.macOS ||
        TargetPlatform.linux => true,
        _ => false,
      };

  /// What a reading card asks for, as its front names it: `Reading`,
  /// `Pinyin`, `On'yomi` or `Kun'yomi`.
  String _answerName(StudyCardItem item) =>
      switch (item.card.direction.answer) {
        CardAnswer.onyomi => "On'yomi",
        CardAnswer.kunyomi => "Kun'yomi",
        _ => LanguageSupport.of(item.lesson.targetLanguage).readingLabel,
      };

  /// The front of a reading card (#470): the word as written, or its
  /// meaning with the cloze sentence, as the other cards with that front
  /// show it, and what it asks for. Nothing on it gives the reading away:
  /// no reading, no audio, and on a word's front no sentence, which can
  /// have the word in it as it is read (a Korean sentence has the Hangul
  /// of a word asked from its Hanja).
  List<Widget> _readingFront(BuildContext context, StudyCardItem item) {
    final theme = Theme.of(context);
    final direction = item.card.direction;
    final prompt = item.vocab.readingPrompts(
      LanguageSupport.of(item.lesson.targetLanguage),
    )[direction];
    final ask = Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(
        '${_answerName(item)}?',
        key: const ValueKey('reading-ask'),
        style: theme.textTheme.titleMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
        textAlign: TextAlign.center,
      ),
    );
    if (direction.front == CardFront.meaning) {
      return [
        ..._meaningFront(context, item),
        ask,
        const SizedBox(height: 12),
        _answerWorkspace(item),
      ];
    }
    return [
      Center(
        child: Text(
          prompt?.front ?? item.vocab.targetWord,
          key: const ValueKey('reading-front'),
          style: theme.textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: theme.colorScheme.primary,
          ),
          textAlign: TextAlign.center,
        ),
      ),
      _disambiguationCue(context, item.vocab.frontHintFor(direction)),
      ask,
      const SizedBox(height: 12),
      _answerWorkspace(item),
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

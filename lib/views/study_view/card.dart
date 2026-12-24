part of '../study_view.dart';

/// The card in the middle of the study screen: its badges, its front with the
/// Show Answer button, or its back.
mixin _CardArea on _StudyViewStateBase {
  @override
  Widget _flashcard(BuildContext context, _CardOnScreen card) {
    final theme = Theme.of(context);
    final item = card.item;
    final reading = item.card.direction.isReading;
    final colors = _readingColors(theme);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 720),
          child: InkWell(
            onTap: _tapFlips(item) ? _toggleFlip : null,
            borderRadius: BorderRadius.circular(20),
            child: Card(
              key: reading ? const ValueKey('reading-card') : null,
              elevation: 4,
              clipBehavior: Clip.antiAlias,
              // A reading card is tinted and outlined in a colour of its
              // own, front and back, so it is told from the other cards at
              // a glance (#470).
              color: reading
                  ? Color.alphaBlend(
                      colors.primaryContainer.withValues(alpha: 0.35),
                      theme.colorScheme.surfaceContainerLow,
                    )
                  : null,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: reading
                    ? BorderSide(color: colors.primary, width: 2)
                    : BorderSide.none,
              ),
              child: Stack(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (reading) _readingBand(theme, item),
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
                    ],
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

  /// Whether a tap on the card shows the answer. Not where the answer is
  /// being written, so that a tap that misses the answer box doesn't give it
  /// away: on a reading card, and on a meaning card while its box is open.
  /// Show Answer and the keys still do.
  bool _tapFlips(StudyCardItem item) {
    final direction = item.card.direction;
    if (_isAnswerRevealed || direction.isReading) return false;
    return !(direction.front == CardFront.meaning && _answerBoxOpen);
  }

  /// The colours of reading cards (#470): a teal scheme of the theme's
  /// brightness, apart from the primary colour of the other cards and the
  /// tertiary of the NEW badge.
  static ColorScheme _readingColors(ThemeData theme) =>
      theme.brightness == Brightness.dark ? _readingDark : _readingLight;

  static final _readingLight = ColorScheme.fromSeed(seedColor: Colors.teal);
  static final _readingDark = ColorScheme.fromSeed(
    seedColor: Colors.teal,
    brightness: Brightness.dark,
  );

  /// The band across the top of a reading card, front and back: what it
  /// asks for, in capitals (READING, PINYIN, ON'YOMI), never the answer.
  Widget _readingBand(ThemeData theme, StudyCardItem item) {
    final colors = _readingColors(theme);
    return Container(
      key: const ValueKey('reading-band'),
      color: colors.primary,
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 10),
      child: Row(
        children: [
          Icon(
            Icons.record_voice_over_outlined,
            size: 20,
            color: colors.onPrimary,
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              _answerName(item).toUpperCase(),
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelLarge?.copyWith(
                color: colors.onPrimary,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.5,
              ),
            ),
          ),
        ],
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
          backgroundColor: direction.isReading
              ? _readingColors(theme).primaryContainer
              : theme.colorScheme.primaryContainer,
          labelStyle: TextStyle(
            color: direction.isReading
                ? _readingColors(theme).onPrimaryContainer
                : theme.colorScheme.onPrimaryContainer,
          ),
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
  List<Widget> _meaningFront(
    BuildContext context,
    StudyCardItem item, {
    bool sentence = true,
  }) {
    final theme = Theme.of(context);
    return [
      // EN -> KO: Native prompt + One Random Sentence with CLOZE DELETION on Front
      Center(
        child: Text(
          item.vocab.translation,
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: item.card.direction.isReading
                ? _readingColors(theme).primary
                : theme.colorScheme.primary,
          ),
          textAlign: TextAlign.center,
        ),
      ),
      _disambiguationCue(context, item.vocab.frontHintFor(item.card.direction)),
      if (sentence) ...[
        const SizedBox(height: 20),
        // One Random Sentence with Cloze Deletion
        ?_clozeSentence(context, item),
      ],
    ];
  }

  /// [item]'s sentence with the word blanked out, or null without one: on
  /// the front of a card asking for the word, or for its reading (#470),
  /// whose answer it would otherwise give away.
  Widget? _clozeSentence(BuildContext context, StudyCardItem item) {
    if (item.sentence == null) return null;
    // A kanji's reading cards ask for the character's readings, which a
    // sentence's one word doesn't help with.
    if (item.card.direction.isReading && item.vocab.isKanjiEntry) return null;
    final theme = Theme.of(context);
    return _withChangeSentenceButton(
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
    );
  }

  /// Romaji typed in a Japanese reading card's answer turned into kana as
  /// it is typed (`LanguageSupport.readingInput`), in katakana on an
  /// on'yomi card, with the answer box's button to turn it off on this
  /// device; null for a card whose answer is typed as it is.
  TypedConversion? _conversionOf(StudyCardItem item) {
    final input = _readingInputOf(item);
    if (input == null) return null;
    final katakana = item.card.direction.answer == CardAnswer.onyomi;
    final provider = context.read<AppProvider>();
    return TypedConversion(
      label: input.label(katakana: katakana),
      name: input.name,
      on: provider.kanaInput,
      onChanged: (on) async {
        await provider.setKanaInput(on);
        if (mounted) setState(() {});
      },
      convert: (value) => input.convert(value, katakana: katakana),
      finish: (text) => input.finish(text, katakana: katakana),
    );
  }

  /// The answer box of [item], the same on its front and back. A reading
  /// card opens it to type in, with a keyboard's focus on desktop and web.
  @override
  Widget _answerWorkspace(StudyCardItem item) {
    final key = _answerKeyOf(item);
    final reading = item.card.direction.isReading;
    final check = _isAnswerRevealed ? _readingCheckOf(item) : null;
    final theme = Theme.of(context);
    final colors = check == null ? null : _checkColors(theme);
    final resultColor = check == null
        ? null
        : (check.isRight ? colors!.right : colors!.wrong);
    return AnswerWorkspace(
      key: ValueKey('answer-$key'),
      onSubmit: _submitAnswerWorkspace,
      typeFirst: reading && !_isAnswerRevealed,
      typed: reading,
      autofocus: _hasKeyboardAtHand,
      initialText: _typedAnswers[key] ?? '',
      conversion: _conversionOf(item),
      // A reading is typed in romaji, pinyin, Jyutping or the language's
      // script: never English words for the keyboard to correct.
      autocorrect: !reading,
      onTextChanged: (text) {
        _typedAnswers[key] = text;
        // The back shows it checked, and the grade it suggests.
        if (_isAnswerRevealed && reading) setState(() {});
      },
      onExpandedChanged: (open) {
        if (open != _answerBoxOpen) setState(() => _answerBoxOpen = open);
      },
      hintText: reading ? 'Type the ${_answerName(item).toLowerCase()}…' : null,
      previewOf: switch (item.card.direction.answer) {
        CardAnswer.reading ||
        CardAnswer.pinyin ||
        CardAnswer.jyutping => (text) {
          // In the reading's own system: pinyin's tone marks in any lesson.
          final language = VocabItem.answerLanguage(
            item.card.direction.answer,
            item.lesson.targetLanguage,
          );
          return LanguageSupport.of(language)
              .typedReadingPreview(text, language);
        },
        _ => null,
      },
      resultColor: resultColor,
      result: check == null
          ? null
          : Wrap(
              spacing: 10,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text.rich(
                  key: const ValueKey('typed-verdict'),
                  TextSpan(
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Icon(
                          check.isRight ? Icons.check_circle : Icons.cancel,
                          color: resultColor,
                          size: 18,
                        ),
                      ),
                      TextSpan(text: check.isRight ? ' Right' : ' Wrong'),
                    ],
                  ),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: resultColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                _checkedText(theme, check, colors!.wrong),
              ],
            ),
    );
  }

  /// The colours of a checked answer: green for right, the error colour
  /// for wrong, readable in light and dark themes.
  ({Color right, Color wrong}) _checkColors(ThemeData theme) => (
    right: theme.brightness == Brightness.dark
        ? Colors.green.shade300
        : Colors.green.shade800,
    wrong: theme.colorScheme.error,
  );

  /// What was typed, as it reads (pinyin with tone marks), its wrong parts
  /// in [wrong] and underlined, and the rest of a reading typed in part
  /// (the む of の.む typed as の) muted after it.
  Widget _checkedText(ThemeData theme, ReadingCheck check, Color wrong) =>
      Text.rich(
        key: const ValueKey('typed-checked'),
        TextSpan(
          children: [
            for (final piece in check.pieces)
              TextSpan(
                text: piece.text,
                style: piece.hint
                    // Not typed: the rest of a reading typed in part.
                    ? TextStyle(color: theme.colorScheme.outline)
                    : piece.right
                    ? null
                    : TextStyle(
                        color: wrong,
                        decoration: TextDecoration.underline,
                        decorationColor: wrong,
                      ),
              ),
          ],
        ),
        style: theme.textTheme.titleMedium,
      );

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
  /// `Pinyin`, `Jyutping`, `Zhuyin`, `On'yomi` or `Kun'yomi`.
  String _answerName(StudyCardItem item) => VocabItem.answerLabel(
    item.card.direction.answer,
    item.lesson.targetLanguage,
  );

  /// The front of a reading card (#470): the word as written, or its
  /// meaning with the cloze sentence, as the other cards with that front
  /// show it, and what it asks for. Nothing on it gives the reading away:
  /// no reading, no audio, and its sentence only with the word blanked out.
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
    // The answer box comes before the sentence, as on the back, where it is
    // right under the word and its meaning: front and back alike.
    final sentence = _clozeSentence(context, item);
    final answer = [
      ask,
      const SizedBox(height: 12),
      _answerWorkspace(item),
      if (sentence != null) ...[const SizedBox(height: 20), sentence],
    ];
    if (direction.front == CardFront.meaning) {
      return [..._meaningFront(context, item, sentence: false), ...answer];
    }
    return [
      Center(
        child: Text(
          prompt?.front ?? item.vocab.targetWord,
          key: const ValueKey('reading-front'),
          style: theme.textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: _readingColors(theme).primary,
          ),
          textAlign: TextAlign.center,
        ),
      ),
      _disambiguationCue(context, item.vocab.frontHintFor(direction)),
      // Its sentence with the word blanked out comes after the answer box;
      // it may have the word as it is read (a Korean word's Hangul, asked
      // from its Hanja), so it is blanked.
      ...answer,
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

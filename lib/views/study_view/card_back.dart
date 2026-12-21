part of '../study_view.dart';

/// The back of the card: the word with its forms and pronunciation, the full
/// sentence, the answer workspace, and the notes.
mixin _CardBackArea on _StudyViewStateBase {
  @override
  List<Widget> _cardBack(BuildContext context, StudyCardItem item) {
    final theme = Theme.of(context);
    return [
      _backHeader(context, item),
      if (item.card.direction.isReading) _typedAnswer(context, item),
      const SizedBox(height: 20),

      // Full Example Sentence
      if (item.sentence != null) ...[
        _backSentence(theme, item),
        const SizedBox(height: 16),
      ],
      _answerWorkspace(item),

      ReviewNotesEditor(
        key: ValueKey('review-notes-$_currentIndex-${item.card.id}'),
        card: item.card,
        lesson: item.lesson,
        onSave: (text) {
          item.card.backNotes = text;
          context.read<AppProvider>().saveCards([item.card]);
          setState(() {});
        },
      ),
      if (item.sentence != null)
        _notePanel(context, 'Sentence notes', item.sentence!.notes),

      // Notes (Markdown)
      if (item.vocab.notes.isNotEmpty) ...[
        _vocabNotes(theme, item),
        const SizedBox(height: 16),
      ],

      // Flip back button
      Center(
        child: OutlinedButton.icon(
          icon: const Icon(Icons.flip_to_front),
          label: Text(
            _showKeyHints ? 'Flip back to Front (Space)' : 'Flip back to Front',
          ),
          onPressed: _toggleFlip,
        ),
      ),
    ];
  }

  /// The word with its audio, forms and pronunciation, and its translation.
  Widget _backHeader(BuildContext context, StudyCardItem item) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: CharacterZoom.tappable(
                  context: context,
                  vocab: item.vocab,
                  language: item.lesson.targetLanguage,
                  child: Text(
                    item.vocab.targetWord,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.primary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              AudioButton(
                audioUrl: item.vocab.playableAudioUrl,
                fallbackText: item.vocab.speechText,
                language: item.lesson.targetLanguage,
                compact: true,
              ),
            ],
          ),
          VocabForms(vocab: item.vocab, language: item.lesson.targetLanguage),
          PronunciationLine(
            text: item.vocab.targetWord,
            languageCode: item.lesson.targetLanguage,
            target: PronunciationTarget.vocabulary,
          ),
          const SizedBox(height: 6),
          Text(
            item.vocab.translation,
            style: theme.textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          if (item.vocab.isKanjiEntry) _kanjiWords(context, item),
        ],
      ),
    );
  }

  /// On a reading card's back, what was typed on its front, if anything,
  /// under the word and its readings (#470). Where the language's readings
  /// are checked (Mandarin pinyin), it says whether it is right and marks
  /// the wrong syllables, and a wrong one makes Again the suggested grade;
  /// elsewhere it is there to compare by eye. The back is otherwise the same
  /// as every card's.
  Widget _typedAnswer(BuildContext context, StudyCardItem item) {
    final typed = (_typedAnswers[_answerKeyOf(item)] ?? '').trim();
    if (typed.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final check = _readingCheckOf(item);
    final label = theme.textTheme.labelLarge?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    if (check == null) {
      return Padding(
        key: const ValueKey('typed-answer'),
        padding: const EdgeInsets.only(top: 12),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: 'You typed: ', style: label),
              TextSpan(text: typed, style: theme.textTheme.titleMedium),
            ],
          ),
          textAlign: TextAlign.center,
        ),
      );
    }
    // Checked (#470): what was typed as it reads, its wrong syllables in
    // the error colour and underlined, after a ✓ or ✗ that says it in words
    // too.
    final dark = theme.brightness == Brightness.dark;
    final rightColor = dark ? Colors.green.shade300 : Colors.green.shade800;
    final wrongColor = theme.colorScheme.error;
    final verdictColor = check.isRight ? rightColor : wrongColor;
    return Padding(
      key: const ValueKey('typed-answer'),
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 6,
        runSpacing: 4,
        children: [
          Icon(
            check.isRight ? Icons.check_circle : Icons.cancel,
            color: verdictColor,
            size: 20,
          ),
          Text(
            check.isRight ? 'Right' : 'Wrong',
            key: const ValueKey('typed-verdict'),
            style: label?.copyWith(
              color: verdictColor,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text('· You typed:', style: label),
          Text.rich(
            key: const ValueKey('typed-checked'),
            TextSpan(
              children: [
                for (final piece in check.pieces)
                  TextSpan(
                    text: piece.text,
                    style: piece.right
                        ? null
                        : TextStyle(
                            color: wrongColor,
                            decoration: TextDecoration.underline,
                            decorationColor: wrongColor,
                          ),
                  ),
              ],
            ),
            style: theme.textTheme.titleMedium,
          ),
        ],
      ),
    );
  }

  /// On a kanji's card, the words of its language that are written with
  /// it, each with its meaning: 食べる — to eat.
  Widget _kanjiWords(BuildContext context, StudyCardItem item) {
    final theme = Theme.of(context);
    final words = Provider.of<AppProvider>(
      context,
      listen: false,
    ).wordsUsingKanji(item.vocab, item.lesson.languageKey);
    if (words.isEmpty) return const SizedBox.shrink();
    final muted = theme.colorScheme.onSurfaceVariant;
    return Padding(
      key: const ValueKey('kanji-words'),
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        children: [
          Text(
            'Words with ${item.vocab.targetWord.trim()}',
            style: theme.textTheme.labelLarge?.copyWith(color: muted),
          ),
          const SizedBox(height: 4),
          for (final word in words)
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: word.targetWord,
                    style: theme.textTheme.titleMedium,
                  ),
                  TextSpan(
                    text: '  ${word.translation}',
                    style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                  ),
                ],
              ),
              textAlign: TextAlign.center,
            ),
        ],
      ),
    );
  }

  /// The full sentence with its audio, pronunciation and hidden translation.
  Widget _backSentence(ThemeData theme, StudyCardItem item) {
    return _withChangeSentenceButton(
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.3,
          ),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: EmphasisText(
                    item.vocab.targetTextFor(item.sentence!),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                AudioButton(
                  audioUrl: item.sentence!.playableAudioUrl,
                  fallbackText: item.sentence!.speechText,
                  language: item.lesson.targetLanguage,
                  compact: true,
                ),
              ],
            ),
            PronunciationLine(
              text: item.sentence!.targetText,
              languageCode: item.lesson.targetLanguage,
              centered: false,
              target: PronunciationTarget.sentence,
            ),
            const SizedBox(height: 6),
            SpoilerBlock(
              key: ValueKey('$_currentIndex-${item.sentence!.id}'),
              child: EmphasisText(
                item.vocab.translationTextFor(item.sentence!),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The word's notes (Markdown).
  Widget _vocabNotes(ThemeData theme, StudyCardItem item) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.info_outline, size: 16),
              const SizedBox(width: 6),
              Text('Notes & Nuances:', style: theme.textTheme.labelMedium),
            ],
          ),
          const SizedBox(height: 6),
          MarkdownContent(content: item.vocab.notes),
        ],
      ),
    );
  }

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
}

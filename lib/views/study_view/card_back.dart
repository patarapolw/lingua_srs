part of '../study_view.dart';

/// The back of the card: the word with its forms and pronunciation, the full
/// sentence, the answer workspace, and the notes.
mixin _CardBackArea on _StudyViewStateBase {
  @override
  List<Widget> _cardBack(BuildContext context, StudyCardItem item) {
    final theme = Theme.of(context);
    // A reading card's answer box goes right under the word and its
    // meaning, where a phone shows what was typed, checked, without
    // scrolling; other cards' after the sentence. It stays there whatever
    // is typed or cleared, so its field keeps the focus (and the keyboard
    // stays up) as the check comes and goes.
    final early = item.card.direction.isReading;
    return [
      _backHeader(
        context,
        item,
        afterMeaning: early ? _answerWorkspace(item) : null,
      ),
      if (item.card.direction.isReading) _typedAnswer(context, item),
      const SizedBox(height: 20),

      // Full Example Sentence
      if (item.sentence != null) ...[
        _backSentence(theme, item),
        const SizedBox(height: 16),
      ],
      if (!early) _answerWorkspace(item),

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
        _vocabNotes(
          theme,
          _showWordSound(context, item)
              ? item.vocab.notes
              : NoteFormats.withoutSound(item.vocab.notes),
        ),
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

  /// Whether the card says how its word sounds, under the word and in the
  /// dictionary's part of its notes. Rebuilds [context] when that is switched.
  bool _showWordSound(BuildContext context, StudyCardItem item) =>
      context.select<AppProvider, bool>(
        (provider) => provider.showWordSound(item.lesson.targetLanguage),
      );

  /// The word with its gender and audio, its forms, readings, sound and meaning,
  /// then [afterMeaning], then a kanji's words.
  Widget _backHeader(
    BuildContext context,
    StudyCardItem item, {
    Widget? afterMeaning,
  }) {
    final theme = Theme.of(context);
    final sound = _showWordSound(context, item)
        ? WordSound.of(item.vocab)
        : null;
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
                  child: WordWithGender(
                    key: const ValueKey('back-word'),
                    vocab: item.vocab,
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
          if (sound != null)
            Text(
              sound,
              key: const ValueKey('back-sound'),
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          const SizedBox(height: 6),
          Text(
            item.vocab.translation,
            style: theme.textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          ?afterMeaning,
          if (item.vocab.isCharacterEntryIn(
            LanguageSupport.of(item.lesson.targetLanguage),
          ))
            _characterWords(context, item),
        ],
      ),
    );
  }

  /// On a reading card's back, what was typed on its front, under the word
  /// and its readings, to compare by eye (#470), when it couldn't be
  /// checked: what was typed is checked in every language, and the answer
  /// box says whether it is right ([_answerWorkspace]). The back is
  /// otherwise the same as every card's.
  Widget _typedAnswer(BuildContext context, StudyCardItem item) {
    final typed = (_typedAnswers[_answerKeyOf(item)] ?? '').trim();
    if (typed.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    // A checked answer says so in the answer box instead.
    if (_readingCheckOf(item) != null) return const SizedBox.shrink();
    return Padding(
      key: const ValueKey('typed-answer'),
      padding: const EdgeInsets.only(top: 12),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: 'You typed: ',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            TextSpan(text: typed, style: theme.textTheme.titleMedium),
          ],
        ),
        textAlign: TextAlign.center,
      ),
    );
  }

  /// On a character's card, the words of its language that are written with
  /// it, each with its meaning: 食べる — to eat.
  Widget _characterWords(BuildContext context, StudyCardItem item) {
    final theme = Theme.of(context);
    final words = Provider.of<AppProvider>(
      context,
      listen: false,
    ).wordsUsingCharacter(item.vocab, item.lesson.languageKey);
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

  /// The word's [notes] (Markdown), as the card shows them.
  Widget _vocabNotes(ThemeData theme, String notes) {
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
          MarkdownContent(content: notes),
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

part of '../study_view.dart';

/// Replaying audio, and changing a card's example sentence.
mixin _SentencesArea on _StudyViewStateBase {
  @override
  void _replayWordAudio() {
    if (_currentIndex >= _queue.length) return;
    final item = _queue[_currentIndex];
    final audioService = context.read<AudioService>();
    final vocabAudio = item.vocab.playableAudioUrl;
    if (vocabAudio != null) {
      audioService.playAudio(vocabAudio);
    } else {
      audioService.speak(
        item.vocab.speechText,
        language: item.lesson.targetLanguage,
      );
    }
  }

  @override
  void _replaySentenceAudio() {
    if (_currentIndex >= _queue.length) return;
    final item = _queue[_currentIndex];
    final sentence = item.sentence;
    if (sentence == null) return;
    final audioService = context.read<AudioService>();
    final sentenceAudio = sentence.playableAudioUrl;
    if (sentenceAudio != null) {
      audioService.playAudio(sentenceAudio);
    } else {
      audioService.speak(
        sentence.speechText,
        language: item.lesson.targetLanguage,
      );
    }
  }

  /// Whether the card on screen has another sentence to change to. Asked on
  /// every build, so the answer is kept for the word until the app's data
  /// changes: a word with no sentences of its own looks through the whole
  /// Sentence Pool (#403).
  @override
  bool get _canChangeSentence {
    if (_currentIndex >= _queue.length) return false;
    final vocab = _queue[_currentIndex].vocab;
    if (!identical(vocab, _sentenceChoicesOf)) {
      _sentenceChoicesOf = vocab;
      _hasSentenceChoices = _provider.sentenceChoiceCountForVocab(vocab) > 1;
    }
    return _hasSentenceChoices;
  }

  /// Forgets [_canChangeSentence]'s answer: the app's data changed.
  void _forgetSentenceChoices() => _sentenceChoicesOf = null;

  /// Shows the next of the word's sentences on the card on screen, for a
  /// context that suits better than the one picked at random.
  @override
  void _changeSentence() {
    if (!_canChangeSentence) return;
    final item = _queue[_currentIndex];
    final provider = context.read<AppProvider>();
    final next = provider.nextSentenceForVocab(item.vocab, item.sentence);
    if (identical(next, item.sentence)) return;
    final audioService = context.read<AudioService>();
    audioService.stop();
    setState(() => item.sentence = next);
    _triggerPreload(_currentIndex);
    if (_isAnswerRevealed && provider.autoplayAudio && next != null) {
      final sentenceAudio = next.playableAudioUrl;
      if (sentenceAudio != null) {
        audioService.playAudio(sentenceAudio);
      } else {
        audioService.speak(
          next.speechText,
          language: item.lesson.targetLanguage,
        );
      }
    }
  }

  /// The button on a sentence that changes it to the word's next sentence.
  /// Small and muted on purpose: changing the sentence is an occasional
  /// action, so it should not draw the eye from the sentence or invite a tap
  /// by accident. *Change sentence* in the ⋮ menu names it in full. Its tap
  /// area is the full 48 px on every platform, around the 24 px circle.
  Widget _changeSentenceButton(Color borderColor, double borderWidth) {
    final theme = Theme.of(context);
    return IconButton(
      icon: const Icon(Icons.swap_horiz),
      tooltip: _showKeyHints ? 'Change sentence (N)' : 'Change sentence',
      iconSize: 14,
      color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(
        width: _changeSentenceButtonSize,
        height: _changeSentenceButtonSize,
      ),
      style: IconButton.styleFrom(
        // The card's colour, so the border does not show through.
        backgroundColor:
            theme.cardTheme.color ?? theme.colorScheme.surfaceContainerLow,
        side: BorderSide(color: borderColor, width: borderWidth),
        // Desktop shrink-wraps tap targets by default; keep 48 px there too.
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
      onPressed: _changeSentence,
    );
  }

  /// [box], a sentence box on the card, marked as the place the
  /// change-sentence button follows (see [_changeSentenceOverlay]).
  @override
  Widget _withChangeSentenceButton(Widget box) => CompositedTransformTarget(
    key: const ValueKey('sentence-box'),
    link: _sentenceBoxLink,
    child: box,
  );

  /// The change-sentence button, centred on the top-left corner of the
  /// sentence box. It is laid over the whole card rather than inside the box,
  /// so its 48 px tap area, which reaches past the box's top and left edges,
  /// takes taps all round; the box itself does not move for it.
  @override
  Widget _changeSentenceOverlay(StudyCardItem item, ThemeData theme) {
    // A front with the meaning on it, or a reading card's, has the cloze
    // box, outlined in the primary colour.
    final cloze =
        !_isAnswerRevealed &&
        (item.card.direction.front == CardFront.meaning ||
            item.card.direction.isReading);
    return Positioned(
      left: 0,
      top: 0,
      child: CompositedTransformFollower(
        link: _sentenceBoxLink,
        showWhenUnlinked: false,
        targetAnchor: Alignment.topLeft,
        followerAnchor: Alignment.center,
        child: _changeSentenceButton(
          cloze
              ? theme.colorScheme.primary.withValues(alpha: 0.35)
              : theme.colorScheme.outlineVariant,
          cloze ? 1.5 : 1.0,
        ),
      ),
    );
  }
}

part of '../study_view.dart';

/// Keyboard shortcuts and focus.
mixin _KeyboardArea on _StudyViewStateBase {
  /// Runs the study shortcut for [event] and marks the key as handled, so it
  /// does not also reach a focused button (Enter or Space would press it) or
  /// the app's own shortcuts.
  @override
  KeyEventResult _handleKeyEvent(KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    // Typing a review note must not trigger flip/rate/audio shortcuts.
    if (isEditingText()) return KeyEventResult.ignored;
    final onButton = FocusManager.instance.primaryFocus != _keyboardFocusNode;
    // Esc takes focus off a button reached with Tab, back to the shortcuts.
    if (onButton && event.logicalKey == LogicalKeyboardKey.escape) {
      if (event is KeyDownEvent) _keyboardFocusNode.requestFocus();
      return KeyEventResult.handled;
    }
    // A button reached with Tab takes Enter and Space itself: Enter on a
    // focused Again presses Again, not the Good shortcut.
    if (onButton &&
        (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.numpadEnter ||
            event.logicalKey == LogicalKeyboardKey.space)) {
      return KeyEventResult.ignored;
    }
    final shortcut = _shortcutFor(event.logicalKey);
    if (shortcut == null) return KeyEventResult.ignored;
    // A key held down acts once, but its repeats are handled too.
    if (event is KeyDownEvent) shortcut();
    return KeyEventResult.handled;
  }

  /// Takes focus back when it left the study screen for its route's scope,
  /// as when a focused rating button goes away with the card it rated.
  /// Otherwise no key would reach [_handleKeyEvent]. A dialog or menu on top
  /// keeps its focus.
  @override
  void _reclaimKeyboardFocus(bool hasFocus) {
    if (hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _keyboardFocusNode.hasFocus) return;
      if (ModalRoute.of(context)?.isCurrent == false) return;
      _keyboardFocusNode.requestFocus();
    });
  }

  /// The card and side on screen at the last build, to notice a change.
  (int, bool)? _shownCard;

  /// Takes focus off a button once the card or its side changes, so every
  /// card starts with the shortcuts. Otherwise, when a pressed button goes
  /// away, focus returns to the one focused before it, such as More, and
  /// Enter would open that.
  @override
  void _focusShortcutsOnNewCard() {
    final shown = (_currentIndex, _isAnswerRevealed);
    if (shown == _shownCard) return;
    _shownCard = shown;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || isEditingText() || _keyboardFocusNode.hasPrimaryFocus) {
        return;
      }
      // A dialog or menu on top keeps its focus.
      if (ModalRoute.of(context)?.isCurrent == false) return;
      _keyboardFocusNode.requestFocus();
    });
  }

  /// A reading card's front is on screen: nothing may say the word aloud.
  bool get _readingFrontShown =>
      !_isAnswerRevealed &&
      _currentIndex < _queue.length &&
      _queue[_currentIndex].card.direction.isReading;

  /// What [key] does with the modifiers held now, or null when it is not a
  /// study shortcut. With Ctrl or Cmd, only Enter and Z are: Ctrl+W must not
  /// toggle wrap up, nor Ctrl+P ask to suspend. Alt leaves every key alone.
  VoidCallback? _shortcutFor(LogicalKeyboardKey key) {
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isAltPressed) return null;
    final command = keyboard.isControlPressed || keyboard.isMetaPressed;

    // The done screen has no card: only its buttons' keys work there, Z
    // (or Ctrl/Cmd+Z) for Undo Last Card and W for Cancel Wrap Up (#548).
    if (_isOnDoneScreen) {
      return switch (key) {
        LogicalKeyboardKey.keyZ => _undo,
        LogicalKeyboardKey.keyW when !command && _canCancelWrapUp =>
          _resumeSession,
        _ => null,
      };
    }

    void rate(SrsRating rating) {
      if (_isAnswerRevealed) _rateCard(rating);
    }

    // Enter, or Ctrl/Cmd+Enter: reveals the answer, then rates Good, or
    // Again when a typed reading was checked wrong.
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      return () =>
          _isAnswerRevealed ? _rateCard(_enterRating) : _revealAnswer();
    }
    // Undo: Z, or Ctrl/Cmd+Z.
    if (key == LogicalKeyboardKey.keyZ) return _undo;
    if (command) return null;

    return switch (key) {
      // Space: flip between front and back.
      LogicalKeyboardKey.space => _toggleFlip,
      // Backspace and 1-4 rate once the answer shows.
      LogicalKeyboardKey.backspace => () => rate(SrsRating.again),
      LogicalKeyboardKey.digit1 ||
      LogicalKeyboardKey.numpad1 => () => rate(SrsRating.again),
      LogicalKeyboardKey.digit2 ||
      LogicalKeyboardKey.numpad2 => () => rate(SrsRating.hard),
      LogicalKeyboardKey.digit3 ||
      LogicalKeyboardKey.numpad3 => () => rate(SrsRating.good),
      LogicalKeyboardKey.digit4 ||
      LogicalKeyboardKey.numpad4 => () => rate(SrsRating.easy),
      LogicalKeyboardKey.arrowLeft => _navigateBack,
      LogicalKeyboardKey.arrowRight => _navigateForward,
      // Send to back (B), suspend (P, asks first), wrap up (W) and change
      // the sentence (N).
      LogicalKeyboardKey.keyB => _sendCurrentCardToBack,
      LogicalKeyboardKey.keyP => _confirmSuspendCurrentCard,
      LogicalKeyboardKey.keyW => _toggleWrapUp,
      LogicalKeyboardKey.keyN => _changeSentence,
      // Replay the word (R) or the sentence (S); edit the card (E). Not on
      // a reading card's front, where they would say the answer (#470).
      LogicalKeyboardKey.keyR when !_readingFrontShown => _replayWordAudio,
      LogicalKeyboardKey.keyS when !_readingFrontShown => _replaySentenceAudio,
      LogicalKeyboardKey.keyE => () {
        if (_currentIndex < _queue.length && _isAnswerRevealed) {
          _openEditCurrentCard();
        }
      },
      _ => null,
    };
  }
}

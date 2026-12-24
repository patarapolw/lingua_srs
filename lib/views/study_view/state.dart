part of '../study_view.dart';

/// The state of the study screen its parts share. Each part
/// (`study_view/<part>.dart`) is a mixin on this class; members one
/// part calls on another are declared here, abstract.
abstract class _StudyViewStateBase extends State<StudyView> {
  List<StudyCardItem> _queue = [];

  // False until the session's queue is made: till then the screen shows its
  // app bar alone, not the done screen of an empty queue.
  bool _queueReady = false;

  int _currentIndex = 0;

  int _answeredCount = 0; // Highest index of card answered so far
  bool _isAnswerRevealed = false;

  // The last card whose back was shown. Wrap up keeps it when it is still on
  // screen, even after flipping back to the front.
  StudyCardItem? _revealedItem;

  final List<ReviewHistoryRecord> _history = [];

  // Every undoable action, ratings included, newest last.
  final List<SessionUndoEntry> _undoStack = [];

  final Set<String> _againCardIds = {};

  // Cards still to come dropped by [_followMergedCards] because a merge made
  // them a second copy of a card ahead; Undo of the merge brings them back.
  final List<StudyCardItem> _mergeDuplicates = [];

  // The items [_followMergedCards] put in the queue, by the item each
  // replaced.
  final Map<StudyCardItem, StudyCardItem> _followedItems = Map.identity();

  // Whether [_followMergedCardsLater] is waiting for the end of a frame.
  bool _followScheduled = false;

  // The session's cram mode; a finished session can start a cram session.
  CramMode? _cramMode;

  // Learn New Words: the cards that were new when the session started, the
  // only ones its ratings schedule.
  final Set<String> _learnNewCardIds = {};

  // Wrapped up: no unseen cards are brought in any more.
  WrapUpRecord? _wrapUpRecord;

  final Set<String> _sessionRatedCardIds = {};

  // Reviews the session starts with before new cards: what was left of the
  // day's lead-in when it started (see nextCardIsNew).
  int _newCardLeadIn = 0;

  // For the review log's answer times: the card on screen, when its front was
  // first shown, and when its answer was first shown.
  StudyCardItem? _timedItem;
  DateTime? _frontShownAt;
  DateTime? _answerShownAt;

  // The sentences each card of the session has shown with its answer, so that
  // turning a card over again, or going back to it, doesn't record them
  // twice. By item: a repeat after Again is an item of its own.
  final Map<StudyCardItem, Set<String>> _notedSentences = Map.identity();

  final FocusNode _keyboardFocusNode = FocusNode();

  // Held so dispose() can stop audio without a BuildContext lookup.
  late final AudioService _audio;

  late final AppProvider _provider;

  final _sentenceBoxLink = LayerLink();

  // The word [_canChangeSentence] last answered for, and its answer.
  VocabItem? _sentenceChoicesOf;
  bool _hasSentenceChoices = false;

  bool _confirmingLeave = false;

  // What was typed in the answer box, by [_answerKeyOf], so turning a card
  // over, or coming back to it, keeps it. For this session only.
  final Map<String, String> _typedAnswers = {};

  // Whether the answer box on screen is open, as it last said.
  bool _answerBoxOpen = false;

  /// Names the answer box of [item] at [_currentIndex], front and back
  /// alike.
  String _answerKeyOf(StudyCardItem item) => '$_currentIndex-${item.card.id}';

  /// What was typed on [item], a reading card, checked against the reading
  /// it asks for, by its language's rules ([LanguageSupport.checkReading]);
  /// null when it is no reading card or nothing was typed. Any one of the
  /// readings asked for is right (one of a kanji's on'yomi).
  ReadingCheck? _readingCheckOf(StudyCardItem item) {
    final direction = item.card.direction;
    if (!direction.isReading) return null;
    final typed = _typedAnswers[_answerKeyOf(item)] ?? '';
    if (typed.trim().isEmpty) return null;
    final lessonLanguage = item.lesson.targetLanguage;
    final answer = item.vocab
        .readingPrompts(LanguageSupport.of(lessonLanguage))[direction]
        ?.answer;
    if (answer == null) return null;
    // Checked as the reading's own system is: a Cantonese word's pinyin as
    // pinyin (#566).
    final language = VocabItem.answerLanguage(direction.answer, lessonLanguage);
    return LanguageSupport.of(language).checkReading(
      typed,
      answer,
      language: language,
      word: item.vocab.targetWord,
    );
  }

  /// How letters typed in [item]'s answer turn into its reading's script
  /// (`LanguageSupport.readingInput`), for a reading card whose answer is
  /// in its lesson's own script; null otherwise.
  ReadingInput? _readingInputOf(StudyCardItem item) {
    final answer = item.card.direction.answer;
    if (!item.card.direction.isReading) return null;
    return LanguageSupport.of(
      VocabItem.answerLanguage(answer, item.lesson.targetLanguage),
    ).readingInput;
  }

  /// [item]'s typed answer with every letter turned (`hon` is `ほん`), when
  /// they are turned as they are typed: once the card is turned over.
  void _finishTypedAnswer(StudyCardItem item) {
    final input = _readingInputOf(item);
    final key = _answerKeyOf(item);
    final typed = _typedAnswers[key];
    if (input == null || typed == null) return;
    if (!context.read<AppProvider>().kanaInput) return;
    _typedAnswers[key] = input.finish(
      typed,
      katakana: item.card.direction.answer == CardAnswer.onyomi,
    );
  }

  /// Whether the answer on screen is a typed reading checked wrong: Again
  /// is then the suggested grade, and Enter presses it.
  bool get _suggestsAgain =>
      _isAnswerRevealed &&
      _currentIndex < _queue.length &&
      _readingCheckOf(_queue[_currentIndex])?.isRight == false;

  /// The grade Enter gives on the back: Again for a typed reading checked
  /// wrong, otherwise Good.
  SrsRating get _enterRating =>
      _suggestsAgain ? SrsRating.again : SrsRating.good;

  // Whether the app bar's title, at its last layout, had no room for the
  // ✓/✗ chips; the ⋮ menu then shows the counts (#448).
  bool _countChipsHidden = false;

  // Members one part calls on another, implemented in their parts.
  bool get _canChangeSentence;
  bool get _canResetCurrentCard;
  bool get _canSendCurrentCardToBack;
  bool get _canUndoCardOnScreen;
  void _changeSentence();
  Widget _changeSentenceOverlay(StudyCardItem item, ThemeData theme);
  Future<void> _confirmResetCurrentCard();
  Future<void> _confirmSuspendCurrentCard();
  void _focusShortcutsOnNewCard();
  KeyEventResult _handleKeyEvent(KeyEvent event);
  bool get _isFreshCard;
  bool get _isMistakesMode;
  bool get _isOnSkippedCard;
  bool get _isOnUnansweredCard;
  bool _isPracticeCard(SrsCard card);
  bool get _isPreview;
  bool get _isRepeatCard;
  bool get _isReviewingPast;
  String? _languageOf(SrsCard card);
  Set<String> get _leftOutCardIds;
  void _navigateBack();
  void _navigateForward();
  String _nextIn(SrsRating rating);
  bool get _offersOnlyAgainAndGood;
  void _openAiDiscussion(StudyCardItem item);
  void _openEditCurrentCard();
  void _paceNewCards();
  void _rateCard(SrsRating rating);
  void _reclaimKeyboardFocus(bool hasFocus);
  ReviewHistoryRecord? _recordAt(int index);
  void _replaySentenceAudio();
  void _replayWordAudio();
  void _resumeSession();
  void _revealAnswer();
  void _sendCurrentCardToBack();
  bool get _showKeyHints;
  void _showSnack(String message);
  SkipRecord? _skipAt(int index);
  ({int index, List<RemovedQueueItem> removed, bool wasInAgainSet})
  _skipCurrentCard();
  void _startCram(CramMode mode);
  void _startSession(List<StudyCardItem> queue);
  void _submitAnswerWorkspace();
  void _toggleFlip();
  void _toggleWrapUp();
  void _triggerPreload(int startIndex);
  void _undo();
  void _undoReset(ResetRecord record);
  void _undoSuspend(SuspendRecord record);
  void _undoTurnOff(TurnOffRecord record);
  void _unskip(SkipRecord record);
  Widget _withChangeSentenceButton(Widget box);
  bool get _wrappedUp;

  /// No card is left to show: the done screen is on screen.
  bool get _isOnDoneScreen;

  /// Wrap up left out cards that cancelling it would bring back, so the
  /// done screen offers Cancel Wrap Up.
  bool get _canCancelWrapUp;
  int get rightCount;
  int get wrongCount;
  ({String label, String tooltip})? get _unscheduledChip;

  // The answer box of a card, the same on its front and back.
  Widget _answerWorkspace(StudyCardItem item);

  // The parts of the screen that _buildScreen puts together.
  List<Widget> _cardBack(BuildContext context, StudyCardItem item);
  Widget _doneScreen(BuildContext context, AppProvider provider);
  Widget _flashcard(BuildContext context, _CardOnScreen card);
  Widget _pastCardBar(BuildContext context);
  Widget _ratingBar(BuildContext context);
  PreferredSizeWidget _studyAppBar(
    BuildContext context,
    _CardOnScreen card,
    AppProvider provider,
  );
}

const _changeSentenceButtonSize = 24.0;

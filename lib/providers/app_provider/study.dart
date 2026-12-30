part of '../app_provider.dart';

/// Study queues, review recording and undo, and a left review.
mixin _StudyArea on _AppProviderState {
  /// The review of [activeLanguage] last left with something done in it,
  /// for Undo on the lesson list to reopen. One is kept per language, in
  /// memory only, so a restart drops it. Null once any of its cards is no
  /// longer the app's own (lessons reloaded, synced or deleted, words
  /// merged): its undo history would restore cards that are gone.
  LeftReview? get leftReview {
    final language = activeLanguage;
    final review = _leftReviews[language];
    if (language == null || review == null) return null;
    final current = Set<SrsCard>.identity();
    for (final lesson in _lessons) {
      for (final vocab in lesson.vocabularies) {
        current.addAll(vocab.cards);
      }
    }
    if (!review.cards.every(current.contains)) {
      _leftReviews.remove(language);
      return null;
    }
    return review;
  }

  /// Set by the study view when it is left, kept for the review's language;
  /// null takes [activeLanguage]'s away, as reopening it does. Notifies
  /// nobody: it can be set while the study view is torn down, and the lesson
  /// list reads it only when Undo is asked for. Setting a review also saves
  /// when it was left ([lastReviewLeftAt]).
  set leftReview(LeftReview? review) {
    if (review == null) {
      _leftReviews.remove(activeLanguage);
      return;
    }
    _leftReviews[review.language] = review;
    _lastReviewLeftAt = {..._lastReviewLeftAt, review.language: review.leftAt};
    unawaited(StorageService.saveLastReviewLeftAt(_lastReviewLeftAt));
  }

  /// When a review of [activeLanguage] was last left with something done in
  /// it, saved so that it outlasts [leftReview]: after a restart, or once
  /// that review is dropped, a merge in the language older than this is not
  /// the last action, so Undo does not offer it.
  DateTime? get lastReviewLeftAt => _lastReviewLeftAt[activeLanguage];

  /// Forgets [language]'s left review and when it was left: a reopened
  /// review was left again with everything in it undone, so an earlier
  /// merge is the last action in the language again.
  void forgetLeftReview(String language) {
    _leftReviews.remove(language);
    _lastReviewLeftAt = {..._lastReviewLeftAt}..remove(language);
    unawaited(StorageService.saveLastReviewLeftAt(_lastReviewLeftAt));
  }

  /// Reviews of already-seen cards of the language shown today, on every
  /// device: today's reviews less the new cards started today.
  int get seenCardReviewsToday => _seenCardReviewsTodayOf(activeLanguage);

  int _seenCardReviewsTodayOf(String? language) {
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    final today = _activityDays(language, only: day)[day];
    return today == null ? 0 : max(0, today.count - today.newCards);
  }

  /// Reviews a review of [lessonId] (or of every lesson of the language
  /// shown) starts with before new cards: what is left of the day's
  /// lead-in in its language ([newCardLeadIn]).
  int newCardLeadInFor({String? lessonId}) {
    final (_, language) = _queueScope(lessonId);
    return newCardLeadIn(_seenCardReviewsTodayOf(language));
  }

  /// The lessons a queue for [lessonId] is made from, and the language
  /// whose limits it keeps: every lesson of the language shown without one.
  (List<Lesson>, String?) _queueScope(String? lessonId) {
    final lessons = lessonId == null
        ? activeLessons
        : _lessons.where((l) => l.id == lessonId).toList();
    // The limits are the language's own: the one shown, or the lesson's.
    final language = lessonId == null
        ? activeLanguage
        : lessons.firstOrNull?.languageKey;
    return (lessons, language);
  }

  // Generate study queue for a lesson (or all)
  List<StudyCardItem> getStudyQueue({
    String? lessonId,
    bool dueOnly = true,
    bool mistakesOnly = false,
  }) {
    final (targetLessons, language) = _queueScope(lessonId);
    final rand = Random();
    if (dueOnly && !mistakesOnly) {
      late List<StudyCardItem> queue;
      for (final _ in _dueStudyQueueSteps(
        targetLessons,
        language,
        rand,
        (done) => queue = done,
      )) {}
      return queue;
    }

    final List<StudyCardItem> queue = [];
    final seenCardIds = <String>{};
    for (final lesson in targetLessons) {
      final lessonItems = <StudyCardItem>[];
      for (final vocab in lesson.vocabularies) {
        for (final card in vocab.cards) {
          if (!card.isActive || !_canAsk(vocab, card, lesson)) continue;
          final isEligible = !mistakesOnly || card.hasRecentMistake;
          if (isEligible && seenCardIds.add(card.id)) {
            lessonItems.add(_studyCardItem(vocab, card, lesson));
          }
        }
      }
      // Shuffle within each lesson, interleaved across parts of speech.
      queue.addAll(interleaveByGroup(lessonItems, AppProvider.posKeyOf, rand));
    }
    return queue;
  }

  /// [getStudyQueue] of due and new cards, made [stepTime] at a time, with
  /// frames drawn in between. A review opens with it: on a library of tens
  /// of thousands of cards, making the queue at once held the frame that
  /// shows the review for 250–390 ms on a phone (#403).
  ///
  /// Debug builds make it at once, as [getStudyQueue] does: widget tests
  /// run in one, and when a test's frames come would otherwise depend on
  /// how fast the machine is.
  Future<List<StudyCardItem>> getStudyQueueInSteps({
    String? lessonId,
    @visibleForTesting Duration? stepTime,
  }) async {
    final step = stepTime ?? (kDebugMode ? null : _queueStepTime);
    final (lessons, language) = _queueScope(lessonId);
    late List<StudyCardItem> queue;
    final steps = _dueStudyQueueSteps(
      lessons,
      language,
      Random(),
      (done) => queue = done,
    ).iterator;
    final stopwatch = Stopwatch()..start();
    while (steps.moveNext()) {
      if (step == null || stopwatch.elapsed < step) continue;
      // Lets the next frame in.
      await Future<void>.delayed(Duration.zero);
      stopwatch.reset();
    }
    return queue;
  }

  /// How long [getStudyQueueInSteps] works before letting a frame in: half
  /// a frame at 120 Hz.
  static const _queueStepTime = Duration(milliseconds: 4);

  StudyCardItem _studyCardItem(VocabItem vocab, SrsCard card, Lesson lesson) =>
      StudyCardItem(
        vocab: vocab,
        card: card,
        lesson: lesson,
        sentenceResolver: () => getRandomSentenceForVocab(vocab),
      );

  /// Makes the review of due and new cards of [lessons] and passes it to
  /// [done], yielding between steps so that [getStudyQueueInSteps] can let
  /// frames in; [getStudyQueue] runs it to the end at once. Each kind has its
  /// own limit (new cards: see NewCardQuota). Reviews are shuffled across
  /// lessons, with those taken early ([SrsCard.canReviewEarly]) last; new cards follow hierarchy order and favor lessons already in
  /// progress, and are mixed in after the day's first few reviews, never
  /// first. The session then moves them by how its answers go (see
  /// `nextCardIsNew`).
  ///
  /// It goes over every card of a library that can hold tens of thousands
  /// (#403), so it goes over them once, and makes queue items of new cards
  /// only for the lessons the new-card limit reaches.
  Iterable<void> _dueStudyQueueSteps(
    List<Lesson> lessons,
    String? language,
    Random rand,
    void Function(List<StudyCardItem> queue) done,
  ) sync* {
    final now = DateTime.now();
    final seenCardIds = <String>{};
    final due = <StudyCardItem>[];
    final early = <StudyCardItem>[];
    // Each lesson's new cards, in its own order, made into queue items only
    // when the limit reaches the lesson.
    final newCardsByLesson = <String, List<(VocabItem, SrsCard)>>{};
    for (final lesson in lessons) {
      void visit(VocabItem vocab, SrsCard card) {
        if (!card.isActive) return;
        final isNew = card.status == SrsStatus.isNew;
        final isEarly = !isNew && card.dueDate.isAfter(now);
        if (isEarly && !card.canReviewEarly(now)) return;
        if (!seenCardIds.add(card.id)) return;
        if (isNew) {
          newCardsByLesson.putIfAbsent(lesson.id, () => []).add((vocab, card));
        } else {
          (isEarly ? early : due).add(_studyCardItem(vocab, card, lesson));
        }
      }

      final vocabularies = lesson.vocabularies;
      for (var i = 0; i < vocabularies.length; i++) {
        final vocab = vocabularies[i];
        for (final card in vocab.cards) {
          if (_canAsk(vocab, card, lesson)) visit(vocab, card);
        }
        if (i % 256 == 255) yield null;
      }
      yield null;
    }

    // Sub-24h intervals (1 h / 12 h) ignore the review limit and do not use
    // up any of its quota.
    var reviewBudget = remainingReviews24hOf(language);
    yield null;
    final reviews = <StudyCardItem>[];
    void addReviews(List<StudyCardItem> items) {
      for (final item in interleaveByGroup(items, AppProvider.posKeyOf, rand)) {
        if (item.card.isShortInterval) {
          reviews.add(item);
        } else if (reviewBudget > 0) {
          reviews.add(item);
          reviewBudget--;
        }
      }
    }

    addReviews(due);
    yield null;

    // Continue from the lesson whose new cards the user last started
    // directly, not necessarily the topmost one. Each lesson's new cards are
    // shuffled, interleaved across parts of speech, with words of sentences
    // already seen and of known pieces (Chinese characters, Hanja) first
    // ([pickNewCards]).
    final newCardLimit = remainingNewCards24hOf(language);
    yield null;
    final orderedLessons = _orderedLessons();
    yield null;
    final lastStudiedId = language == null
        ? null
        : _newCardLessons[language]?.lessonId;
    final prioritizedLessons = lessonsFromLastStudied(
      orderedLessons,
      (lesson) => lesson.id == lastStudiedId,
    );
    yield null;
    final known = newCardLimit > 0
        ? _knownPiecesOf(language)
        : const <String>{};
    yield null;
    final seen = SentenceWords();
    if (newCardLimit > 0) {
      for (final (i, text) in _seenSentenceTextsOf(language).indexed) {
        seen.add(text);
        if (i % 128 == 127) yield null;
      }
    }
    yield null;
    final newCards = <StudyCardItem>[];
    for (final lesson in prioritizedLessons) {
      if (newCards.length >= newCardLimit) break;
      final cards = newCardsByLesson.remove(lesson.id);
      if (cards == null) continue;
      final support = LanguageSupport.of(lesson.languageKey);
      final inSeen = <VocabItem>{};
      for (final (i, (vocab, _)) in cards.indexed) {
        if (_isInSeenSentence(vocab, support, seen)) inSeen.add(vocab);
        if (i % 8 == 7) yield null;
      }
      newCards.addAll(
        _pickNewCards(
          [
            for (final (vocab, card) in cards)
              _studyCardItem(vocab, card, lesson),
          ],
          count: newCardLimit - newCards.length,
          language: lesson.languageKey,
          known: known,
          inSeen: inSeen.contains,
          rand: rand,
        ),
      );
      yield null;
    }
    // Cards about to come due join a review that has any card, so that they
    // don't come due right after it (#666). They go after the due ones,
    // which take the limit first and are done first if the review is left.
    if (reviews.isNotEmpty || newCards.isNotEmpty) addReviews(early);
    final leadIn = newCardLeadIn(_seenCardReviewsTodayOf(language));
    yield null;
    done(
      mixNewCardsIntoReviews(
        reviews: reviews,
        newCards: newCards,
        leadIn: leadIn,
      ),
    );
  }

  /// Keeps where new cards go on from over the update that started
  /// recording it (#225): once, a language with none recorded gets the
  /// first guess of [NewCardLesson.guess]. Only once, or a lesson imported
  /// later with a history would take the start, as before #225.
  Future<void> _guessNewCardLessonsOnce() async {
    if (await StorageService.loadNewCardLessonsGuessed()) return;
    final guesses = NewCardLesson.guess(_lessons)
      ..removeWhere((language, _) => _newCardLessons.containsKey(language));
    if (guesses.isNotEmpty) {
      _newCardLessons = {..._newCardLessons, ...guesses};
      await StorageService.saveNewCardLessons(_newCardLessons);
    }
    await StorageService.saveNewCardLessonsGuessed();
  }

  /// Cram queue: every enabled card that is not new, due or not, lesson by
  /// lesson, ignoring the review limit. Crammed from one lesson
  /// ([lessonId]), the lesson's new cards come first; practice does not
  /// start them.
  List<StudyCardItem> getCramQueue({String? lessonId}) {
    final all = getStudyQueue(lessonId: lessonId, dueOnly: false);
    final seen = [
      for (final item in all)
        if (!item.card.isNewCard) item,
    ];
    if (lessonId == null) return seen;
    return [
      for (final item in all)
        if (item.card.isNewCard) item,
      ...seen,
    ];
  }

  /// New cards one Learn New Words session of [lessonId] starts: a batch the
  /// size of the daily new-card limit (all of them while it is unlimited),
  /// whatever is left of the limit. Learn New Words is how to learn more
  /// than the limit, one lesson at a time; the cards it starts still count
  /// toward the limit (see [NewCardQuota]), so normal study brings in fewer.
  int learnableNewCardCount(String lessonId) {
    final lesson = _lessons.where((l) => l.id == lessonId).firstOrNull;
    if (lesson == null) return 0;
    final count = lesson.newCardsCount;
    final limit = maxNewCards24hOf(lesson.languageKey);
    return limit == null ? count : min(count, limit);
  }

  /// The pieces of the words of [language] that have a reviewed card, in
  /// any of its lessons, as its [LanguageSupport.knownPieces] says: for
  /// Chinese, the characters the learner has met; for Korean, the Hanja.
  /// Worked out from the cards each time, so a word learned today counts for
  /// the next new cards, and progress imported from another app (Pleco)
  /// counts too. Empty for a language without pieces.
  @override
  Set<String> _knownPiecesOf(String? language) {
    final support = LanguageSupport.of(language);
    if (!support.hasKnownPieces) return const {};
    final known = <String>{};
    for (final lesson in _lessonsOf(language)) {
      for (final vocab in lesson.vocabularies) {
        // Reviewed, even if the card was turned off since.
        if (!vocab.isReviewed) continue;
        known.addAll(_piecesOf(vocab, support));
      }
    }
    return known;
  }

  /// The ways [vocab] is written, for its pieces ([_piecesOf]) and for
  /// finding it in sentences: the word, its simplified and traditional
  /// forms, and its kanji or Hanja in a language that has them.
  static List<String> _writtenForms(VocabItem vocab, LanguageSupport support) =>
      [
        vocab.targetWord,
        vocab.simplified,
        vocab.traditional,
        if (support.formFields.contains(WordForm.kanji)) vocab.kanji,
        if (support.formFields.contains(WordForm.hanja)) vocab.hanja,
      ];

  /// The pieces of [vocab], a word of the language of [support]
  /// ([LanguageSupport.knownPieces]), in any way it is written.
  @override
  Set<String> _piecesOf(VocabItem vocab, LanguageSupport support) =>
      support.knownPieces(_writtenForms(vocab, support));

  /// The pieces of each sentence linked to [vocab]. Not those of other pool
  /// sentences with the word, which a review falls back to: finding them
  /// goes over the whole pool.
  @override
  Iterable<Set<String>> _sentencePiecesOf(
    VocabItem vocab,
    LanguageSupport support,
  ) =>
      getSentencesForVocab(vocab)
          .map((sentence) => support.knownPieces([sentence.targetText]));

  /// The sentences review cards of [language] have shown, by sentence id.
  Map<String, SeenSentence> seenSentencesOf(String? language) =>
      Map.unmodifiable(_seenSentences[language] ?? const {});

  /// Records that a review card of a lesson of [language] showed [sentence]
  /// with its answer (#584). Nothing on screen depends on it, so it notifies
  /// no one.
  Future<void> recordSentenceShown(
    Sentence sentence, {
    required String language,
    DateTime? at,
  }) async {
    final now = at ?? DateTime.now();
    final seen = _seenSentences.putIfAbsent(language, () => {});
    seen[sentence.id] =
        seen[sentence.id]?.shownAt(now) ??
        SeenSentence(lastShown: now, count: 1);
    await StorageService.saveSeenSentences(_seenSentences);
  }

  /// Moves what is recorded of sentences merged away to the ones they were
  /// merged into ([redirect], from id to id). With [code], a language without
  /// its region, only what was seen on its cards.
  @override
  void _followSeenSentences(Map<String, String> redirect, {String? code}) {
    var changed = false;
    for (final MapEntry(key: language, value: seen) in _seenSentences.entries) {
      if (code != null && Lesson.languageCodeOf(language) != code) continue;
      for (final MapEntry(key: from, value: to) in redirect.entries) {
        final moved = seen.remove(from);
        if (moved == null) continue;
        seen[to] = seen[to]?.joinedWith(moved) ?? moved;
        changed = true;
      }
    }
    if (changed) unawaited(StorageService.saveSeenSentences(_seenSentences));
  }

  /// The text of the sentences seen on review cards of [language], to find
  /// words in ([SentenceWords]).
  Iterable<String> _seenSentenceTextsOf(String? language) => [
    for (final id in _seenSentences[language]?.keys ?? const <String>[])
      ?getSentenceById(id)?.targetText,
  ];

  /// Whether [vocab], a new word, is in a sentence of [seen]
  /// ([_seenSentenceTextsOf]). Another new card of a word already reviewed
  /// isn't put first for being in a seen sentence: its own sentence was
  /// seen in that review, so such cards would go before every new word.
  static bool _isInSeenSentence(
    VocabItem vocab,
    LanguageSupport support,
    SentenceWords seen,
  ) =>
      !vocab.isReviewed &&
      seen.hasAny(
        _writtenForms(vocab, support).expand(support.findInSentences),
      );

  /// Whether a word of [language] is in a sentence seen on its review cards
  /// ([_isInSeenSentence]), for checking many words: the sentences are gone
  /// over once, here.
  @override
  bool Function(VocabItem vocab) _inSeenSentencesOf(String? language) {
    final support = LanguageSupport.of(language);
    final seen = SentenceWords(_seenSentenceTextsOf(language));
    return (vocab) => _isInSeenSentence(vocab, support, seen);
  }

  /// How much each word of [language] is used in the sentences of all its
  /// lessons ([WordUse]), for checking many words: the sentences are gone over
  /// once, here.
  @override
  double Function(VocabItem vocab) _useOf(String language) {
    final support = LanguageSupport.of(language);
    final owners = <String, Set<String>>{};
    for (final lesson in _lessons) {
      if (lesson.languageKey != language) continue;
      for (final vocab in lesson.vocabularies) {
        for (final id in vocab.sentenceIds) {
          (owners[id] ??= {}).add(vocab.id);
        }
      }
    }
    final use = WordUse([
      for (final MapEntry(key: id, value: words) in owners.entries)
        if (getSentenceById(id) case final sentence?)
          (text: sentence.targetText, words: words),
    ]);
    return (vocab) => use.of(
      vocab.id,
      _writtenForms(vocab, support).expand(support.findInSentences),
    );
  }

  /// The first [count] of [items], new cards of a lesson of [language], as
  /// [pickNewCards] orders them with [known] ([_knownPiecesOf]) and [inSeen]
  /// ([_isInSeenSentence]).
  List<StudyCardItem> _pickNewCards(
    Iterable<StudyCardItem> items, {
    required int count,
    required String language,
    required Set<String> known,
    required bool Function(VocabItem vocab) inSeen,
    required Random rand,
  }) {
    final support = LanguageSupport.of(language);
    return pickNewCards(
      items,
      count: count,
      piecesOf: (item) => _piecesOf(item.vocab, support),
      known: known,
      sentencePiecesOf: (item) => _sentencePiecesOf(item.vocab, support),
      inSeenSentence: (item) => inSeen(item.vocab),
      groupOf: AppProvider.posKeyOf,
      rand: rand,
    );
  }

  /// Learn New Words queue for [lessonId]: a batch of its new cards (see
  /// [learnableNewCardCount]), spread evenly among up to
  /// [oldCardsPerNewCard] of the lesson's seen cards each, a seen card first
  /// when there is one. The session moves new cards sooner or later by how
  /// its answers go (see `nextCardIsNew`).
  /// The seen cards are only there to mix with; the session does not
  /// reschedule them.
  List<StudyCardItem> getLearnNewQueue(
    String lessonId, {
    int oldCardsPerNewCard = 2,
  }) {
    final all = getStudyQueue(lessonId: lessonId, dueOnly: false);
    final count = learnableNewCardCount(lessonId);
    final language = all.firstOrNull?.lesson.languageKey;
    final newCards = count == 0 || language == null
        ? const <StudyCardItem>[]
        : _pickNewCards(
            all.where((item) => item.card.isNewCard),
            count: count,
            language: language,
            known: _knownPiecesOf(language),
            inSeen: _inSeenSentencesOf(language),
            rand: Random(),
          );
    if (newCards.isEmpty) return const [];
    final seen = [
      for (final item in all)
        if (!item.card.isNewCard) item,
    ]..shuffle();
    return mixNewCardsIntoReviews(
      reviews: seen.take(newCards.length * oldCardsPerNewCard).toList(),
      newCards: newCards,
      leadIn: 0,
    );
  }

  @override
  List<Lesson> _orderedLessons() {
    final lastSavedRank = _lessonHierarchyOrder.values.fold<int>(
      -1,
      (maximum, rank) => rank > maximum ? rank : maximum,
    );
    final folderOrigins = <String, int>{};
    for (var index = 0; index < _lessons.length; index++) {
      final path = <String>[];
      for (final folder in _lessons[index].folderPath) {
        path.add(folder);
        folderOrigins.putIfAbsent(hierarchyFolderKey(path), () => index);
      }
    }

    final ranksByLesson = <String, List<int>>{};
    for (var index = 0; index < _lessons.length; index++) {
      final lesson = _lessons[index];
      final ranks = <int>[];
      final path = <String>[];
      for (final folder in lesson.folderPath) {
        path.add(folder);
        final key = hierarchyFolderKey(path);
        ranks.add(
          _lessonHierarchyOrder[key] ?? lastSavedRank + folderOrigins[key]! + 1,
        );
      }
      final key = 'lesson:${lesson.id}';
      ranks.add(_lessonHierarchyOrder[key] ?? lastSavedRank + index + 1);
      ranksByLesson[lesson.id] = ranks;
    }

    final originalIndexes = {
      for (var index = 0; index < _lessons.length; index++)
        _lessons[index].id: index,
    };
    final ordered = [..._lessons];
    ordered.sort((first, second) {
      final firstRanks = ranksByLesson[first.id]!;
      final secondRanks = ranksByLesson[second.id]!;
      for (
        var index = 0;
        index < min(firstRanks.length, secondRanks.length);
        index++
      ) {
        final comparison = firstRanks[index].compareTo(secondRanks[index]);
        if (comparison != 0) return comparison;
      }
      final lengthComparison = firstRanks.length.compareTo(secondRanks.length);
      if (lengthComparison != 0) return lengthComparison;
      return originalIndexes[first.id]!.compareTo(originalIndexes[second.id]!);
    });
    return ordered;
  }

  List<StudyCardItem> getRecentMistakesQueue({String? lessonId}) =>
      getStudyQueue(lessonId: lessonId, mistakesOnly: true);

  int getRecentMistakesCount({String? lessonId}) =>
      getRecentMistakesQueue(lessonId: lessonId).length;

  int get totalRecentMistakes => getRecentMistakesCount();

  // Reviews made before daily counts were tracked: credit each card's last
  // review to its day so the activity calendar is not empty.
  bool _backfillDailyReviewCounts() {
    final seen = <String>{};
    for (final vocab in _lessons.expand((lesson) => lesson.vocabularies)) {
      for (final card in vocab.cards) {
        final reviewed = card.lastReviewed;
        if (reviewed == null || !seen.add(card.id)) continue;
        final date = DateTime(reviewed.year, reviewed.month, reviewed.day);
        _dailyReviewCounts[date] = (_dailyReviewCounts[date] ?? 0) + 1;
      }
    }
    return _dailyReviewCounts.isNotEmpty;
  }

  /// Answers an SRS review and counts it: one review on the day of [at]
  /// (default: now), under its [rating] too, as a new card started if the
  /// card was new, and, unless the card was on a sub-24h interval, a review
  /// toward the 24-hour limit. Pass the same [at]
  /// to [undoCardReview] to take the count back, or to [recountCardReview]
  /// when the rating changes.
  ///
  /// The review is also counted for its language: [language], a
  /// [Lesson.languageKey], or else that of a lesson [card] is in.
  ///
  /// With [log], and while [ReviewLog.enabled], the review is also added to
  /// the review log, under [at].
  ///
  /// [fromLessonId] is the lesson the review was opened from, null for the
  /// review of every lesson. Starting a new card there makes it the lesson
  /// the review of every lesson starts its new cards from (#225).
  Future<void> recordCardReview(
    SrsCard card,
    SrsRating rating, {
    DateTime? at,
    String? language,
    ReviewLogContext? log,
    String? fromLessonId,
  }) async {
    // Decide before processReview reschedules the card: reviewing a card that
    // was on a sub-24h interval does not count toward the 24 h review limit.
    final countsTowardLimit = !card.isShortInterval;
    final startsNewCard = card.status == SrsStatus.isNew;
    final before = ReviewCardState.of(card);
    final lastReviewed = card.lastReviewed;
    SrsService.processReview(card, rating);
    final now = at ?? DateTime.now();
    if (log != null && ReviewLog.enabled) {
      _reviewLog.add(
        ReviewLogEntry(
          at: now,
          cardId: card.id,
          wordId: log.wordId,
          direction: card.direction,
          language: language ?? _languageOfCard(card),
          rating: rating,
          session: log.session,
          lastReviewed: lastReviewed,
          before: before,
          after: ReviewCardState.of(card),
          thinkMs: log.thinkMs,
          answerMs: log.answerMs,
          help: log.help,
        ),
      );
      await StorageService.appendReviewLog(_reviewLog);
    }
    final date = DateTime(now.year, now.month, now.day);
    _dailyReviewCounts[date] = (_dailyReviewCounts[date] ?? 0) + 1;
    _addRatingCount(date, rating, 1);
    if (startsNewCard) {
      _dailyNewCardCounts[date] = (_dailyNewCardCounts[date] ?? 0) + 1;
    }
    final reviewed = language ?? _languageOfCard(card);
    final newCardLessonMoved =
        startsNewCard && reviewed != null && fromLessonId != null;
    if (newCardLessonMoved) {
      // The time too when the lesson stays: of two devices, the later wins.
      _newCardLessons = {
        ..._newCardLessons,
        reviewed: NewCardLesson(fromLessonId, now),
      };
    }
    if (reviewed != null) {
      _languageActivity
        ..prune(now)
        ..record(
          reviewed,
          now,
          rating,
          newCard: startsNewCard,
          timed: countsTowardLimit,
        );
      await StorageService.saveLanguageActivity(_languageActivity);
      await _settleActivityRestLanguage();
      if (newCardLessonMoved) {
        await StorageService.saveNewCardLessons(_newCardLessons);
      }
    }
    await StorageService.saveDailyReviewCounts(_dailyReviewCounts);
    await StorageService.saveDailyRatingCounts(_dailyRatingCounts);
    if (startsNewCard) {
      await StorageService.saveDailyNewCardCounts(_dailyNewCardCounts);
    }
    if (countsTowardLimit) {
      _reviewTimestamps.removeWhere((t) => !ReviewLimit.keeps(t, now));
      _reviewTimestamps.add(now);
      await StorageService.saveReviewTimestamps(_reviewTimestamps);
    }
    await saveCards([card]);
  }

  /// The review log, oldest first: every rating that changed a card's
  /// schedule while [ReviewLog.enabled], and the repeats of a card in the
  /// session it was rated in ([recordRepeatReview]). See [ReviewLog].
  List<ReviewLogEntry> get reviewLog => List.unmodifiable(_reviewLog);

  /// Logs a repeat of [card] rated [rating] at [at] (default: now): a card
  /// rated again in the session that already rated it, as after Again. It
  /// changes nothing else: not the card's schedule, its Again history, the
  /// counts or the 24-hour limit. The entry is marked as not scheduled
  /// ([ReviewLogEntry.scheduled]), and its before and after states are the
  /// card's schedule as the first rating left it. Only while
  /// [ReviewLog.enabled]. Pass the same [at] to [undoRepeatReview] or
  /// [rerateRepeatReview].
  ///
  /// [language] is a [Lesson.languageKey], or else that of a lesson [card]
  /// is in.
  Future<void> recordRepeatReview(
    SrsCard card,
    SrsRating rating, {
    required ReviewLogContext log,
    DateTime? at,
    String? language,
  }) async {
    if (!ReviewLog.enabled) return;
    final now = at ?? DateTime.now();
    // The card's previous rating, as logged: the session's first rating of
    // it or its last repeat, which the card itself does not keep.
    final lastReviewed =
        _reviewLog.reversed
            .where((entry) => entry.cardId == card.id && !entry.isImported)
            .firstOrNull
            ?.at ??
        card.lastReviewed;
    final state = ReviewCardState.of(card);
    _reviewLog.add(
      ReviewLogEntry(
        at: now,
        cardId: card.id,
        wordId: log.wordId,
        direction: card.direction,
        language: language ?? _languageOfCard(card),
        rating: rating,
        session: log.session,
        lastReviewed: lastReviewed,
        before: state,
        after: state,
        thinkMs: log.thinkMs,
        answerMs: log.answerMs,
        help: log.help,
        scheduled: false,
      ),
    );
    await StorageService.appendReviewLog(_reviewLog);
  }

  /// Takes back the entry [recordRepeatReview] logged at [at], when its
  /// rating is undone.
  Future<void> undoRepeatReview(DateTime at) async {
    final logged = _reviewLog.length;
    _reviewLog.removeWhere((entry) => entry.at == at && !entry.scheduled);
    if (_reviewLog.length != logged) {
      await StorageService.saveReviewLog(_reviewLog);
    }
  }

  /// Gives the entry [recordRepeatReview] logged at [at] the rating [to],
  /// when the repeat is re-rated. Its schedule stays, as the repeat's did.
  Future<void> rerateRepeatReview(DateTime at, SrsRating to) async {
    final logged = _reviewLog.indexWhere(
      (entry) => entry.at == at && !entry.scheduled,
    );
    if (logged < 0 || _reviewLog[logged].rating == to) return;
    final entry = _reviewLog[logged];
    _reviewLog[logged] = entry.rerated(to, entry.after);
    await StorageService.saveReviewLog(_reviewLog);
  }

  /// Takes back what [recordCardReview] counted for the review made [at] and
  /// rated [rating], when its rating is undone: one review on that day and
  /// under that rating, the new card started if [startedNewCard], and its
  /// entry toward the 24-hour limit if it had one, and its entry in the review
  /// log. The card itself is
  /// restored by the caller, before this call; this saves it, so the caller
  /// doesn't call [saveState] as well: only the word holding [card] when it
  /// is given ([saveCards]), else every lesson.
  Future<void> undoCardReview(
    DateTime at,
    SrsRating rating, {
    bool startedNewCard = false,
    String? language,
    SrsCard? card,
  }) async {
    final date = DateTime(at.year, at.month, at.day);
    if (language != null) {
      _languageActivity.undo(language, at, rating, newCard: startedNewCard);
      await StorageService.saveLanguageActivity(_languageActivity);
    }
    final logged = _reviewLog.length;
    _reviewLog.removeWhere((entry) => entry.at == at && !entry.isImported);
    if (_reviewLog.length != logged) {
      await StorageService.saveReviewLog(_reviewLog);
    }
    _decrementDayCount(_dailyReviewCounts, date);
    _addRatingCount(date, rating, -1);
    if (startedNewCard) _decrementDayCount(_dailyNewCardCounts, date);
    final hadTimestamp = _reviewTimestamps.remove(at);
    notifyListeners();
    await _saveCardOrLessons(card);
    await StorageService.saveDailyReviewCounts(_dailyReviewCounts);
    await StorageService.saveDailyRatingCounts(_dailyRatingCounts);
    if (startedNewCard) {
      await StorageService.saveDailyNewCardCounts(_dailyNewCardCounts);
    }
    if (hadTimestamp) {
      await StorageService.saveReviewTimestamps(_reviewTimestamps);
    }
  }

  /// Moves the review made [at] from rating [from] to [to], when an answered
  /// card is re-rated. It is still one review, so no total changes. The
  /// caller reschedules the card before this call; this saves it, so the
  /// caller doesn't call [saveState] as well. With the rescheduled [card],
  /// the review's entry in the review log takes the new rating and schedule,
  /// and only the word holding it is saved ([saveCards]), not every lesson.
  Future<void> recountCardReview(
    DateTime at,
    SrsRating from,
    SrsRating to, {
    String? language,
    SrsCard? card,
  }) async {
    if (from == to) return;
    final logged = _reviewLog.indexWhere(
      (entry) => entry.at == at && !entry.isImported,
    );
    if (logged >= 0 && card != null) {
      _reviewLog[logged] = _reviewLog[logged].rerated(
        to,
        ReviewCardState.of(card),
      );
      await StorageService.saveReviewLog(_reviewLog);
    }
    final date = DateTime(at.year, at.month, at.day);
    if (language != null) {
      _languageActivity.recount(language, at, from, to);
      await StorageService.saveLanguageActivity(_languageActivity);
    }
    _addRatingCount(date, from, -1);
    _addRatingCount(date, to, 1);
    notifyListeners();
    await _saveCardOrLessons(card);
    await StorageService.saveDailyRatingCounts(_dailyRatingCounts);
  }

  /// Whether [card] of [vocab] has something to ask in [lesson]: always for
  /// the cards that ask for the meaning or the word, and for a reading card
  /// while the word has the reading it asks for (#470). A reading card
  /// turned on stays on when its reading is taken away, and is left out of
  /// reviews until the word has one again.
  static bool _canAsk(VocabItem vocab, SrsCard card, Lesson lesson) =>
      vocab.canAsk(card, LanguageSupport.of(lesson.targetLanguage));

  /// The language of a lesson [card] is in, or null when no lesson has it.
  String? _languageOfCard(SrsCard card) =>
      _wordOfCard(card)?.lesson.languageKey;

  /// The first word holding [card], and its lesson, or null when no lesson
  /// has it.
  ({Lesson lesson, VocabItem vocab})? _wordOfCard(SrsCard card) {
    for (final lesson in _lessons) {
      for (final vocab in lesson.vocabularies) {
        if (vocab.cards.any((own) => own.id == card.id)) {
          return (lesson: lesson, vocab: vocab);
        }
      }
    }
    return null;
  }

  /// Saves [cards] after a review or a study action changed only them, and
  /// tells listeners, as [saveState] does. Only the words holding them are
  /// written, not every lesson and sentence: [saveState] encoded and
  /// decoded the whole library, about a second on a phone, for each card
  /// rated (#484).
  @override
  Future<void> saveCards(Iterable<SrsCard> cards) async {
    await PerfLog.time('saveCards', () => _saveWordsOf(cards));
    notifyListeners();
  }

  /// Saves the word holding [card], or every lesson without one.
  Future<void> _saveCardOrLessons(SrsCard? card) => PerfLog.time(
    'saveCards',
    () => card == null
        ? StorageService.saveLessons(_lessons)
        : _saveWordsOf([card]),
  );

  /// Saves the words holding [cards] ([StorageService.saveWords]), or every
  /// lesson when a card is in none.
  Future<void> _saveWordsOf(Iterable<SrsCard> cards) {
    final ids = <String>{};
    for (final card in cards) {
      final word = _wordOfCard(card);
      if (word == null) return StorageService.saveLessons(_lessons);
      ids.add(word.vocab.id);
    }
    return StorageService.saveWords(_lessons, ids);
  }

  /// Adds [delta] to [rating]'s count on [date], dropping counts and days that
  /// reach zero.
  void _addRatingCount(DateTime date, SrsRating rating, int delta) {
    final day = _dailyRatingCounts.putIfAbsent(date, () => {});
    final count = (day[rating] ?? 0) + delta;
    if (count > 0) {
      day[rating] = count;
    } else {
      day.remove(rating);
    }
    if (day.isEmpty) _dailyRatingCounts.remove(date);
  }
}

/// Takes one off [date] in [counts], dropping the day when it reaches zero.
void _decrementDayCount(Map<DateTime, int> counts, DateTime date) {
  final count = counts[date] ?? 0;
  if (count <= 1) {
    counts.remove(date);
  } else {
    counts[date] = count - 1;
  }
}

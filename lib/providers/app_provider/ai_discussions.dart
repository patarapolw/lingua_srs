part of '../app_provider.dart';

/// Saved AI chats and the questions typed in them.
mixin _AiDiscussionsArea on _AppProviderState {
  List<AiDiscussionMessage> getAiDiscussion(String discussionId) =>
      List.unmodifiable(_aiDiscussions[discussionId] ?? const []);

  Future<void> addAiDiscussionMessage(
    String discussionId,
    AiDiscussionMessage message,
  ) async {
    final savedMessage = message.createdAt == null
        ? AiDiscussionMessage(
            role: message.role,
            content: message.content,
            createdAt: DateTime.now(),
          )
        : message;
    final messages = List<AiDiscussionMessage>.from(
      _aiDiscussions[discussionId] ?? const [],
    )..add(savedMessage);
    _aiDiscussions[discussionId] = messages;
    await StorageService.saveAiDiscussions(_aiDiscussions);
    notifyListeners();
  }

  /// Questions typed in AI chats, by id. See [TypedQuestions].
  Map<String, TypedQuestion> get typedQuestions =>
      Map.unmodifiable(_typedQuestions);

  /// Notes that [question] was typed in an AI chat about [subject] (a word,
  /// or a lesson's title), or tapped after it was offered as one typed
  /// before, so it is offered again. Does nothing for a question that only
  /// fits that one word or lesson.
  Future<void> recordTypedQuestion({
    required String question,
    required String subject,
    required String language,
    required TypedQuestionScope scope,
    DateTime? now,
  }) async {
    final next = TypedQuestions.recordUse(
      _typedQuestions,
      question: question,
      subject: subject,
      language: language,
      scope: scope,
      now: now ?? DateTime.now(),
    );
    if (identical(next, _typedQuestions)) return;
    _typedQuestions = next;
    await StorageService.saveTypedQuestions(_typedQuestions);
    notifyListeners();
  }

  /// How often each offered question was tapped and sent as it was, by id.
  /// See [SuggestedQuestionTaps].
  Map<String, SuggestedQuestionTap> get suggestedQuestionTaps =>
      Map.unmodifiable(_suggestedQuestionTaps);

  /// Counts [question], offered from [source] on [turn], as tapped and sent
  /// unchanged in an AI chat about [subject] (a word, or a lesson's title).
  /// Saved on the device only; nothing is shown and nothing syncs.
  Future<void> recordSuggestedQuestionTap({
    required String question,
    required String subject,
    required String language,
    required TypedQuestionScope scope,
    required SuggestedQuestionSource source,
    required SuggestedQuestionTurn turn,
    DateTime? now,
  }) async {
    final next = SuggestedQuestionTaps.recordTap(
      _suggestedQuestionTaps,
      question: question,
      subject: subject,
      language: language,
      scope: scope,
      source: source,
      turn: turn,
      now: now ?? DateTime.now(),
    );
    if (identical(next, _suggestedQuestionTaps)) return;
    _suggestedQuestionTaps = next;
    await StorageService.saveSuggestedQuestionTaps(_suggestedQuestionTaps);
  }

  /// Adds [entry], a turn of an AI chat that offered questions, to the
  /// question-offer log, while [QuestionLog.enabled]; does nothing
  /// otherwise. Kept on the device and in backups, not synced.
  Future<void> recordQuestionOffer(QuestionOfferEntry entry) async {
    if (!QuestionLog.enabled) return;
    await StorageService.appendQuestionLog(entry);
  }

  /// Stops offering the typed question with [id].
  Future<void> removeTypedQuestion(String id) async {
    if (!_typedQuestions.containsKey(id)) return;
    _typedQuestions = {..._typedQuestions}..remove(id);
    await StorageService.saveTypedQuestions(_typedQuestions);
    notifyListeners();
  }

  Future<void> deleteAiDiscussion(String discussionId) async {
    if (_aiDiscussions.remove(discussionId) == null) return;
    await StorageService.saveAiDiscussions(_aiDiscussions);
    notifyListeners();
  }

  /// Every saved discussion with the lesson, vocabulary and sentence it is
  /// about, for listing and searching.
  List<AiDiscussionSummary> get aiDiscussionSummaries => [
    for (final entry in _aiDiscussions.entries)
      AiDiscussionSummary.resolve(
        id: entry.key,
        messages: entry.value,
        lessons: _lessons,
        sentenceById: getSentenceById,
      ),
  ];

  /// [aiDiscussionSummaries] of [activeLanguage]: chats about its lessons
  /// and their words. A chat whose lesson or word is gone belongs to no
  /// language, and is listed in every one.
  List<AiDiscussionSummary> get activeAiDiscussionSummaries {
    final all = aiDiscussionSummaries;
    final shown = activeLessons;
    if (identical(shown, _lessons)) return all;
    final lessonIds = {for (final lesson in shown) lesson.id};
    final vocabIds = {
      for (final lesson in shown)
        for (final vocab in lesson.vocabularies) vocab.id,
    };
    return [
      for (final summary in all)
        if (summary.lesson != null
            ? lessonIds.contains(summary.lesson!.id)
            : summary.vocab == null || vocabIds.contains(summary.vocab!.id))
          summary,
    ];
  }

  /// Earlier discussions worth showing when [discussionId] is opened: other
  /// discussions of the same word first, then related words.
  ///
  /// Opening a chat with no messages runs this before the chat shows, so it
  /// looks only at the words that have a saved chat and the one opened, not
  /// every word: on a library of 11,000 words it held that frame for about
  /// 300 ms (#416).
  List<AiDiscussionSuggestion> relatedAiDiscussions(
    String discussionId, {
    int limit = 6,
  }) {
    final vocabId = AiDiscussionIds.vocabIdFrom(discussionId);
    if (vocabId == null) return const [];
    // Lesson chats and empty ones are never listed.
    final chats = [
      for (final entry in _aiDiscussions.entries)
        if (entry.value.isNotEmpty &&
            !LessonAiPrompt.isLessonDiscussion(entry.key))
          entry,
    ];
    final wanted = {
      vocabId,
      for (final entry in chats) ?AiDiscussionIds.vocabIdFrom(entry.key),
    };
    // Where each wanted word is, as AiDiscussionSummary.resolve would find
    // it: the first lesson that has it.
    final found = <String, ({Lesson lesson, VocabItem vocab})>{};
    for (final lesson in _lessons) {
      for (final vocab in lesson.vocabularies) {
        if (wanted.contains(vocab.id)) {
          found.putIfAbsent(vocab.id, () => (lesson: lesson, vocab: vocab));
        }
      }
    }
    return AiDiscussionSuggestions.forDiscussion(
      discussionId: discussionId,
      groups: vocabGroupsOf(wanted),
      discussions: [
        for (final entry in chats)
          AiDiscussionSummary.resolve(
            id: entry.key,
            messages: entry.value,
            lessons: _lessons,
            sentenceById: getSentenceById,
            findVocab: (id) => found[id],
          ),
      ],
      limit: limit,
    );
  }

  /// The id of every vocabulary right now, to tell afterwards which words got
  /// a new one.
  @override
  Map<VocabItem, String> _currentVocabIds() =>
      HashMap<VocabItem, String>.identity()..addEntries(
        _lessons
            .expand((lesson) => lesson.vocabularies)
            .map((vocab) => MapEntry(vocab, vocab.id)),
      );

  /// Moves saved AI discussions along with words whose id changed since
  /// [before] (from [_currentVocabIds]). An id changes when the word is
  /// re-imported after an edit, when its id is edited, or when it adopts the id
  /// of the same word in another lesson. Discussions are saved under the id, so
  /// without this they would be orphaned.
  ///
  /// Only a word that moved to another id follows its chats. If anything else
  /// still has the old id the word was split off, and the old id keeps them. If
  /// one old id became several, or the new id is itself being renamed away,
  /// nothing is moved, because it is not clear which chats belong where.
  @override
  Future<void> _followVocabIdChanges(Map<VocabItem, String> before) async {
    final renamedTo = <String, Set<String>>{};
    final inUse = <String>{};
    for (final vocab in _lessons.expand((lesson) => lesson.vocabularies)) {
      inUse.add(vocab.id);
      final previous = before[vocab];
      if (previous != null && previous != vocab.id) {
        renamedTo.putIfAbsent(previous, () => <String>{}).add(vocab.id);
      }
    }
    var moved = false;
    for (final entry in renamedTo.entries) {
      final oldId = entry.key;
      if (inUse.contains(oldId) || entry.value.length != 1) continue;
      final newId = entry.value.single;
      if (renamedTo.containsKey(newId)) continue;
      if (_moveAiDiscussions({oldId}, newId)) moved = true;
    }
    if (moved) await StorageService.saveAiDiscussions(_aiDiscussions);
  }

  /// Moves the saved discussions of [absorbedIds] to [survivorId], because
  /// merged words share one id afterwards and the old ids would be orphaned.
  /// Both words' conversations are joined, oldest message first.
  @override
  bool _moveAiDiscussions(Set<String> absorbedIds, String survivorId) {
    var changed = false;
    for (final key in List<String>.of(_aiDiscussions.keys)) {
      final vocabId = AiDiscussionIds.vocabIdFrom(key);
      if (vocabId == null || !absorbedIds.contains(vocabId)) continue;
      _joinAiDiscussion(
        AiDiscussionIds.forVocab(survivorId),
        _aiDiscussions.remove(key)!,
      );
      changed = true;
    }
    return changed;
  }

  /// Appends [messages] to the conversation saved under [key].
  @override
  void _joinAiDiscussion(String key, List<AiDiscussionMessage> messages) {
    _aiDiscussions[key] = AiDiscussionMessages.join([
      _aiDiscussions[key] ?? const [],
      messages,
    ]);
  }

  /// Folds the per-sentence discussions of a word, saved before its sentences
  /// shared one, into the word's single discussion. Returns whether anything
  /// moved.
  bool _canonicalizeAiDiscussions() {
    var changed = false;
    for (final key in List<String>.of(_aiDiscussions.keys)) {
      final canonical = AiDiscussionIds.canonical(key);
      if (canonical == key) continue;
      _joinAiDiscussion(canonical, _aiDiscussions.remove(key)!);
      changed = true;
    }
    return changed;
  }
}

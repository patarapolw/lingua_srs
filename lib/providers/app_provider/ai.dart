part of '../app_provider.dart';

/// AI helpers: reading vocabulary sections, merge and hint suggestions.
mixin _AiArea on _AppProviderState {
  // ------------------------------------------------------------- AI helpers

  Future<T> _withAi<T>(Future<T> Function() call) async {
    // Not asked again with it: Retry says why, as the first try did.
    if (_deepSeekKeyRejected) {
      throw const DeepSeekException.rejectedKey();
    }
    if (!canUseAi) {
      throw StateError('Add a DeepSeek API key in settings first.');
    }
    try {
      return await call();
    } on DeepSeekException catch (error) {
      noteAiError(error);
      rethrow;
    }
  }

  /// Notes that a request to the AI failed with [error]: a key DeepSeek
  /// rejected isn't used by the AI helpers until it is saved again.
  void noteAiError(DeepSeekException error) {
    if (!error.isAuthError || _deepSeekKeyRejected) return;
    _deepSeekKeyRejected = true;
    notifyListeners();
  }

  /// The words of [section], a lesson's `## Vocabulary` section, as an AI
  /// reads them, for [VocabularySectionMove.apply].
  Future<VocabularySectionReading> readVocabularySection(
    String section,
    Lesson lesson, {
    http.Client? client,
  }) => _withAi(
    () async => VocabularySectionMove.parseReply(
      await DeepSeekService.completeJson(
        apiKey: _deepSeekApiKey,
        messages: VocabularySectionMove.prompt(section, lesson),
        client: client,
      ),
    ),
  );

  /// The words an AI finds in [markdown], the text of [lesson] with no list
  /// of words, for [VocabularySectionMove.apply]. Each word gets
  /// [LessonAiPrompt.aiWordNote], as it is the AI's suggestion.
  Future<VocabularySectionReading> generateLessonVocabulary(
    String markdown,
    Lesson lesson, {
    http.Client? client,
  }) => _withAi(() async {
    final reading = VocabularySectionMove.parseReply(
      await DeepSeekService.completeJson(
        apiKey: _deepSeekApiKey,
        messages: VocabularySectionMove.lessonPrompt(markdown, lesson),
        client: client,
      ),
      suggestedLanguage: lesson.targetLanguage,
    );
    for (final word in reading.words) {
      word.notes.add(LessonAiPrompt.aiWordNote);
    }
    // Only words: the lesson's text stays as it is.
    return VocabularySectionReading(words: reading.words);
  });

  /// Merge suggestions for the words of the language shown, asked for in
  /// several requests; with [only], for those groups, the
  /// [VocabMergeSearch.unchecked] ones of an earlier search. A request that
  /// fails ends the search, but what was found before it is kept (#659).
  /// Throws if it fails before anything was checked.
  Future<VocabMergeSearch> suggestVocabMerges({
    List<VocabMergeGroup>? only,
    http.Client? client,
  }) {
    return _withAi(() async {
      final groups = vocabGroups;
      final reviewsById = {for (final g in groups) g.id: g.reviews};
      final search = await _searchMerges(
        only ?? VocabSimilarity.findCandidateGroups(groups),
        client,
      );
      return VocabMergeSearch(
        // Words split apart (#478) are not offered to merge back.
        suggestions: [
          for (final s in search.suggestions)
            if (withoutSplitPairs(s) case final kept?)
              kept.withSurvivor(reviewsById),
        ],
        unchecked: search.unchecked,
        error: search.error,
      );
    });
  }

  /// Asks about [groups], a batch at a time. A batch whose answer is cut off
  /// or unreadable is asked again in halves, down to a single group, which is
  /// left unchecked, so one bad group cannot stop the others. Any other
  /// failure would most likely meet the next request too, so it ends the
  /// search.
  Future<VocabMergeSearch> _searchMerges(
    List<VocabMergeGroup> groups,
    http.Client? client,
  ) async {
    final suggestions = <VocabMergeSuggestion>[];
    final unchecked = <VocabMergeGroup>[];
    Object? unreadable;
    var checked = false;
    final batches = Queue.of(_mergeBatches(groups));
    while (batches.isNotEmpty) {
      final batch = batches.removeFirst();
      try {
        final reply = await DeepSeekService.completeJson(
          apiKey: _deepSeekApiKey,
          messages: VocabAiPrompts.mergeMessages(batch),
          client: client ?? aiClient,
        );
        suggestions.addAll(VocabAiPrompts.parseMergeSuggestions(reply, batch));
        checked = true;
      } catch (error) {
        if (error is DeepSeekTruncatedException || error is FormatException) {
          if (batch.length < 2) {
            unchecked.addAll(batch);
            unreadable = error;
          } else {
            final middle = batch.length ~/ 2;
            batches
              ..addFirst(batch.sublist(middle))
              ..addFirst(batch.sublist(0, middle));
          }
          continue;
        }
        if (!checked) rethrow;
        if (error is DeepSeekException) noteAiError(error);
        return VocabMergeSearch(
          suggestions: suggestions,
          unchecked: [...unchecked, ...batch, ...batches.expand((b) => b)],
          error: error,
        );
      }
    }
    return VocabMergeSearch(
      suggestions: suggestions,
      unchecked: unchecked,
      error: unreadable,
    );
  }

  /// Merge suggestions for one vocabulary. Only words spelled like it are sent,
  /// and only suggestions that involve it are returned.
  Future<List<VocabMergeSuggestion>> suggestMergesForVocab(
    VocabItem vocab, {
    http.Client? client,
  }) {
    return _withAi(() async {
      final groups = vocabGroups;
      final self = groups.where((g) => g.id == vocab.id).firstOrNull;
      final others = VocabSimilarity.sameFormPool(vocab, groups);
      if (self == null || others.isEmpty) return const <VocabMergeSuggestion>[];
      final reviewsById = {for (final g in groups) g.id: g.reviews};
      final group = VocabMergeGroup(
        1,
        VocabSimilarity.normalizeTarget(vocab.targetWord),
        [self, ...others],
      );
      final search = await _searchMerges([group], client);
      // Not taken for a word without duplicates.
      if (search.error case final error?) throw error;
      return [
        for (final s in search.suggestions)
          if (withoutSplitPairs(s) case final kept?)
            if (kept.keepId == vocab.id || kept.mergeIds.contains(vocab.id))
              kept.withSurvivor(reviewsById),
      ];
    });
  }

  /// Other senses of [vocab] that its saved meaning does not cover, for
  /// *Split off another sense…* in the word editor (#377), most useful
  /// first; empty when the AI finds none. [savedExamples] are the ids of
  /// [vocab]'s examples listed to the AI
  /// ([NewWordSuggestions.savedExampleIds]).
  Future<List<NewWordSuggestion>> suggestOtherSenses(
    VocabItem vocab, {
    required List<String> savedExamples,
    http.Client? client,
  }) {
    return _withAi(() async {
      final lesson = _lessons
          .where(
            (lesson) => lesson.vocabularies.any(
              (word) => identical(word, vocab) || word.id == vocab.id,
            ),
          )
          .firstOrNull;
      final messages = NewWordSuggestions.otherSensesMessages(
        // A saved word is in a lesson; a neutral language otherwise.
        targetLanguage: lesson?.targetLanguage ?? '',
        meaningLanguage: lesson?.aiMeaningLanguage ?? 'en',
        targetWord: vocab.targetWord,
        translation: vocab.translation,
        reading: vocab.reading,
        savedExamples: [
          for (final id in savedExamples)
            if (getSentenceById(id) case final sentence?)
              vocab.targetTextFor(sentence),
        ],
        splitSenses: splitSensesOf(vocab.id),
      );
      final reply = await DeepSeekService.completeJson(
        apiKey: _deepSeekApiKey,
        messages: messages,
        client: client ?? aiClient,
      );
      return [
        for (final sense in NewWordSuggestions.parseOtherSenses(
          reply,
          targetLanguage: lesson?.targetLanguage ?? '',
          translation: vocab.translation,
        ))
          if (!isSplitOff(vocab.id, sense)) sense,
      ];
    });
  }

  /// How to change the word split from in [record], and which hints tell it
  /// and the new word apart, for the learner to accept or edit in
  /// [SplitUpdateDialog] (#478). Nothing is saved here.
  Future<SplitUpdateSuggestion> suggestSplitUpdate(
    VocabSplitRecord record, {
    http.Client? client,
  }) {
    return _withAi(() async {
      final found = splitOriginal(record);
      if (found == null) throw StateError('One of the words is gone.');
      final (vocab: original, :lesson, :newWord) = found;
      final examples = examplesSharedBy(record);
      final before = _splitWordOf(original);
      final split = _splitWordOf(newWord);
      final reply = await DeepSeekService.completeJson(
        apiKey: _deepSeekApiKey,
        messages: SplitUpdateSuggestions.messages(
          targetLanguage: lesson.targetLanguage,
          meaningLanguage: lesson.aiMeaningLanguage,
          original: before,
          newWord: split,
          examples: [
            for (final sentence in examples) original.targetTextFor(sentence),
          ],
        ),
        client: client ?? aiClient,
      );
      return SplitUpdateSuggestions.parse(
        reply,
        original: before,
        newWord: split,
        exampleIds: [for (final sentence in examples) sentence.id],
      );
    });
  }

  static SplitWord _splitWordOf(VocabItem vocab) => (
    sense: _SplitArea._senseOf(vocab),
    pos: vocab.pos,
    tts: vocab.ttsText ?? '',
    hint: vocab.frontHintFor(CardDirection.targetToNative),
  );

  /// The language of the lesson [vocab] is in, or null.
  String? _languageOfVocab(VocabItem vocab) =>
      _lessonOfVocab(vocab)?.targetLanguage;

  /// The words a hint for a word of [language] is told apart from: those of
  /// [language], whichever language the switch shows (#466). Without a
  /// language, those of the language shown ([vocabGroups]).
  List<VocabGroup> _hintGroupsOf(String? language) => language == null
      ? vocabGroups
      : _vocabGroupsIn(_lessonsOf(Lesson.languageKeyOf(language)), null);

  /// Target ➔ EN: only words with the same spelling matter. No request is
  /// made when there are none. [language] is the word's lesson language,
  /// for a word not saved yet; else it is looked up.
  Future<SimilarMeaningResult> suggestKoEnHint(
    VocabItem vocab, {
    String? language,
    http.Client? client,
  }) {
    return _withAi(() async {
      final wordLanguage = language ?? _languageOfVocab(vocab);
      final sameForm = VocabSimilarity.sameFormPool(
        vocab,
        _hintGroupsOf(wordLanguage),
      );
      if (sameForm.isEmpty) {
        return const SimilarMeaningResult(hint: '', similar: []);
      }
      final prompt = VocabAiPrompts.koEnPrompt(
        vocab,
        sameForm,
        language: wordLanguage,
      );
      final reply = await DeepSeekService.completeJson(
        apiKey: _deepSeekApiKey,
        messages: prompt.messages,
        client: client ?? aiClient,
      );
      return VocabAiPrompts.parseSimilarResult(reply, prompt.ids);
    });
  }

  /// EN ➔ target: near-synonyms with different forms, from all same-POS
  /// vocab. [language] is as for [suggestKoEnHint].
  Future<SimilarMeaningResult> suggestEnKoHint(
    VocabItem vocab, {
    String? language,
    http.Client? client,
  }) {
    return _withAi(() async {
      final wordLanguage = language ?? _languageOfVocab(vocab);
      final sameFront = getDuplicateFrontVocabularies(
        vocab,
        CardDirection.nativeToTarget,
        language: wordLanguage,
      );
      final pool = VocabSimilarity.shortlist(
        vocab,
        VocabSimilarity.similarPool(vocab, _hintGroupsOf(wordLanguage)),
      );
      final prompt = VocabAiPrompts.enKoPrompt(
        vocab,
        sameFront,
        pool,
        language: wordLanguage,
      );
      final reply = await DeepSeekService.completeJson(
        apiKey: _deepSeekApiKey,
        messages: prompt.messages,
        client: client ?? aiClient,
      );
      return VocabAiPrompts.parseSimilarResult(reply, prompt.ids);
    });
  }

  /// Sets [direction]'s front hint on vocab that have none. Returns the count.
  Future<int> applyFrontHints(
    Map<String, String> hintsByVocabId,
    CardDirection direction,
  ) async {
    var changed = 0;
    final seen = <String>{};
    for (final vocab in _lessons.expand((l) => l.vocabularies)) {
      final hint = hintsByVocabId[vocab.id];
      if (hint == null || !seen.add(vocab.id)) continue;
      final card = vocab.cardOf(direction);
      if (card == null || !SharedVocab.isBlank(card.frontHint)) continue;
      card.frontHint = hint; // cards are shared, so every lesson sees it
      changed++;
    }
    if (changed > 0) await saveState();
    return changed;
  }
}

/// Packs groups into requests of at most [_maxItemsPerRequest] entries.
List<List<VocabMergeGroup>> _mergeBatches(List<VocabMergeGroup> groups) {
  final batches = <List<VocabMergeGroup>>[];
  var current = <VocabMergeGroup>[];
  var items = 0;
  for (final group in groups) {
    if (current.isNotEmpty &&
        items + group.items.length > _maxItemsPerRequest) {
      batches.add(current);
      current = [];
      items = 0;
    }
    current.add(group);
    items += group.items.length;
  }
  if (current.isNotEmpty) batches.add(current);
  return batches;
}

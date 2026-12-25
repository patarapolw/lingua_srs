part of '../app_provider.dart';

/// Importing lessons, file updates and same-named lessons.
mixin _ImportArea on _AppProviderState {
  // Import YAML
  Future<Lesson> importYaml(
    String yamlText, {
    String? defaultTitle,
    String? defaultUnitTitle,
  }) async {
    final parsed = YamlParserService.parseLessonYaml(
      yamlText,
      defaultTitle: defaultTitle,
      defaultUnitTitle: defaultUnitTitle,
    );
    final before = _currentVocabIds();
    final lesson = _applyParsedLesson(
      parsed,
      existing: _importTarget(parsed.lesson).$1,
    );
    _linkSharedVocabProgress();
    await _followVocabIdChanges(before);
    await _saveImportedLessons();
    notifyListeners();
    return lesson;
  }

  /// Imports [parsedLessons] in order. A lesson at the same virtual path as
  /// one in its folder updates it. One that only shares its name (or, for a
  /// lesson saved without a file name, the older `Lesson N` match) is a
  /// [LessonNameClash]: [onClash] picks which lesson is kept, and without
  /// it the imported lesson overwrites the saved one.
  ///
  /// A word new to the app with nothing for its native-to-target card to
  /// show comes in with that card off, and with its target-to-native card on
  /// if it would have none ([_setUpClozeCard]). The words the app had keep
  /// their cards.
  Future<List<Lesson>> importParsedLessons(
    List<YamlParseResult> parsedLessons, {
    void Function(int current, int total)? onProgress,
    Future<LessonClashChoice> Function(LessonNameClash clash)? onClash,
  }) => PerfLog.time(
    'import',
    () => _importParsedLessons(
      parsedLessons,
      onProgress: onProgress,
      onClash: onClash,
    ),
    always: true,
    detail: (imported) => {
      'lessons': parsedLessons.length,
      'imported': imported.length,
      'words': imported.fold<int>(
        0,
        (sum, lesson) => sum + lesson.vocabularies.length,
      ),
    },
  );

  Future<List<Lesson>> _importParsedLessons(
    List<YamlParseResult> parsedLessons, {
    void Function(int current, int total)? onProgress,
    Future<LessonClashChoice> Function(LessonNameClash clash)? onClash,
  }) async {
    final importedLessons = <Lesson>[];
    final sentenceIndex = <String, List<Sentence>>{};
    for (final sentence in _sentences) {
      sentenceIndex
          .putIfAbsent(_sentenceSignature(sentence), () => [])
          .add(sentence);
    }
    final vocabIndex = _newVocabProgressIndex();
    final idsBefore = _currentVocabIds();
    final knownIds = {...idsBefore.values};
    final knownWords = HashSet<SharedVocab>.identity()
      ..addAll(idsBefore.keys.map((vocab) => vocab.shared));
    _importSentenceSet = HashSet<Sentence>.identity()..addAll(_sentences);
    _importSentenceCodes = _sentenceCodes();
    try {
      for (var index = 0; index < parsedLessons.length; index++) {
        final parsed = parsedLessons[index];
        var (target, ask) = _importTarget(parsed.lesson);
        if (target != null && ask) {
          final clash = LessonNameClash(
            existing: target,
            incoming: parsed.lesson,
            // Keep both renames it only when the names are the same, not
            // for a clash by the older `Lesson <number>` rule.
            renamedTitle: _sameName(target, parsed.lesson)
                ? _unusedName(parsed.lesson, parsed.lesson.folderPath)
                : parsed.lesson.displayTitle,
          );
          final choice = onClash == null
              ? LessonClashChoice.keepIncoming
              : await onClash(clash);
          if (choice == LessonClashChoice.keepExisting) {
            // A lesson saved before file names were kept takes the file's,
            // so importing that file again finds it without asking.
            if (target.fileName == null) {
              target.fileName = parsed.lesson.fileName;
              target.fileFolder = parsed.lesson.fileFolder;
            }
            importedLessons.add(target);
            onProgress?.call(index + 1, parsedLessons.length);
            continue;
          }
          if (choice == LessonClashChoice.keepBoth) {
            if (_sameName(target, parsed.lesson)) {
              _rename(parsed.lesson, clash.renamedTitle);
            }
            target = null;
          }
        }
        final regrouped = target == null
            ? _regroupedLessonsFor(parsed.lesson)
            : const <Lesson>[];
        importedLessons.add(
          regrouped.isNotEmpty
              ? _importIntoRegrouped(parsed, regrouped, sentenceIndex)
              : _applyParsedLesson(
                  parsed,
                  existing: target,
                  sentenceIndex: sentenceIndex,
                  vocabIndex: vocabIndex,
                ),
        );
        onProgress?.call(index + 1, parsedLessons.length);
        await Future<void>.delayed(Duration.zero);
      }
    } finally {
      _importSentenceSet = null;
      _importSentenceCodes = null;
    }
    if (parsedLessons.isNotEmpty) {
      _linkSharedVocabProgress();
      await _setUpNewWords(knownIds, knownWords);
      await _followVocabIdChanges(idsBefore);
      await _saveImportedLessons();
      notifyListeners();
    }
    return importedLessons;
  }

  /// Sets up the native-to-target cards ([_setUpClozeCard]) of the words an
  /// import has just added: those whose id is not of [knownIds] and whose
  /// progress is not of [knownWords], the words the app had before. The id
  /// alone doesn't tell, since a word edited in its file can get a new one.
  Future<void> _setUpNewWords(
    Set<String> knownIds,
    Set<SharedVocab> knownWords,
  ) async {
    final added = LinkedHashMap<SharedVocab, List<VocabItem>>.identity();
    for (final vocab in _lessons.expand((lesson) => lesson.vocabularies)) {
      if (knownIds.contains(vocab.id) || knownWords.contains(vocab.shared)) {
        continue;
      }
      (added[vocab.shared] ??= []).add(vocab);
    }
    final watch = Stopwatch()..start();
    await _lookingUpSentences(() async {
      for (final entries in added.values) {
        await _breatheAfter(watch);
        _setUpClozeCard(entries, isNew: true);
      }
    });
  }

  /// Lets a frame be drawn once [watch] has run for a while: looking for a
  /// word's sentence can go over the whole pool, for each word.
  Future<void> _breatheAfter(Stopwatch watch) async {
    if (watch.elapsedMilliseconds <= 8) return;
    await Future<void>.delayed(Duration.zero);
    watch.reset();
  }

  /// Turns off the native-to-target (cloze) card of an imported word, given
  /// by its [entries] in the lessons, when it was never reviewed and none of
  /// them has both a meaning and a sentence a review could show
  /// ([hasSentenceForVocab]): the card's front would be the meaning alone,
  /// or nothing. Returns how many cards changed.
  ///
  /// A word that [isNew] to the app and left with neither card has its
  /// target-to-native card turned on. Another word gets no card turned on,
  /// and keeps its cloze card when that is its last.
  int _setUpClozeCard(List<VocabItem> entries, {required bool isNew}) {
    final cloze = entries.first.cardNativeToTarget;
    final forward = entries.first.cardTargetToNative;
    var changed = 0;
    if (cloze.isEnabled &&
        cloze.status == SrsStatus.isNew &&
        (isNew || forward.isEnabled) &&
        !entries.any(
          (vocab) =>
              vocab.translation.trim().isNotEmpty && hasSentenceForVocab(vocab),
        )) {
      cloze.isEnabled = false;
      changed++;
    }
    if (isNew && !cloze.isEnabled && !forward.isEnabled) {
      forward.isEnabled = true;
      changed++;
    }
    return changed;
  }

  /// The ids of the words of [parsed], a lesson not imported yet, whose
  /// native-to-target card the import would turn off ([_setUpClozeCard]),
  /// for its preview. [saved] has the ids of the words the app has
  /// ([savedWordsAmong]), which keep their cards.
  Set<String> newWordsWithoutCloze(
    YamlParseResult parsed, {
    required Set<String> saved,
  }) {
    final own = {for (final sentence in parsed.sentences) sentence.id};
    bool hasCloze(VocabItem vocab) =>
        vocab.translation.trim().isNotEmpty &&
        (vocab.sentenceIds.any(own.contains) ||
            parsed.sentences.any(
              (sentence) => sentence.targetText.contains(vocab.targetWord),
            ) ||
            hasSentenceForVocab(vocab, language: parsed.lesson.languageKey));
    final without = <String>{};
    final having = <String>{};
    for (final vocab in parsed.lesson.vocabularies) {
      if (saved.contains(vocab.id) ||
          having.contains(vocab.id) ||
          !vocab.cardNativeToTarget.isEnabled) {
        continue;
      }
      (hasCloze(vocab) ? having : without).add(vocab.id);
    }
    return without.difference(having);
  }

  /// Gives the words of [parsedLessons], read from another app's export, the
  /// ids of the words saved from an earlier export of that app, so that the
  /// import updates those and keeps their progress. Returns the ids changed,
  /// from old to new.
  ///
  /// An app's formats can name the same card differently: Pleco's XML gives
  /// its dictionary entry, its text only the word. A word is the saved one
  /// when it is written the same, in every form, and read the same, in the
  /// same language. Of several, the one with the same meaning is taken first.
  /// Only words that came from the same app are looked at, by how their ids
  /// start (`pleco-`): any other is for [duplicatesBeforeImport] to ask
  /// about.
  Map<String, String> matchExportedWords(
    Iterable<YamlParseResult> parsedLessons,
  ) {
    String appOf(String id) => id.split('-').first;
    String keyOf(String app, VocabItem vocab, Lesson lesson) => [
      app,
      lesson.languageKey,
      vocab.targetWord.trim(),
      vocab.simplified.trim(),
      vocab.traditional.trim(),
      LanguageSupport.of(lesson.targetLanguage).normalizeReading(vocab.reading),
    ].join('\u0000');

    final apps = {
      for (final parsed in parsedLessons)
        for (final vocab in parsed.lesson.vocabularies)
          if (vocab.idIsExplicit) appOf(vocab.id),
    };
    final savedIds = <String>{};
    final saved = <String, List<VocabItem>>{};
    for (final lesson in _lessons) {
      for (final vocab in lesson.vocabularies) {
        final ids = [vocab.id, ...vocab.mergedFromIds];
        if (!savedIds.add(vocab.id)) continue;
        savedIds.addAll(vocab.mergedFromIds);
        for (final app in ids.map(appOf).toSet().intersection(apps)) {
          (saved[keyOf(app, vocab, lesson)] ??= []).add(vocab);
        }
      }
    }
    // Saved words the export names itself are not another word's.
    final taken = {
      for (final parsed in parsedLessons)
        for (final vocab in parsed.lesson.vocabularies)
          if (savedIds.contains(vocab.id)) vocab.id,
    };
    final changed = <String, String>{};
    for (final parsed in parsedLessons) {
      for (final vocab in parsed.lesson.vocabularies) {
        if (!vocab.idIsExplicit || savedIds.contains(vocab.id)) continue;
        var id = changed[vocab.id];
        if (id == null) {
          final free = [
            for (final word
                in saved[keyOf(appOf(vocab.id), vocab, parsed.lesson)] ??
                    const <VocabItem>[])
              if (!taken.contains(word.id) &&
                  !word.mergedFromIds.any(taken.contains))
                word,
          ];
          if (free.isEmpty) continue;
          final match = free.firstWhere(
            (word) => _sameVocabMeaning(word, vocab),
            orElse: () => free.first,
          );
          id = changed[vocab.id] = match.id;
          taken.add(id);
        }
        vocab.id = id;
      }
    }
    return changed;
  }

  /// Words of [parsedLessons] that are words already saved, or each other,
  /// found before they are imported, so that the person can say which to
  /// merge (#501): a merge after the import would be harder to take back.
  /// The same word, reading and meaning, as [ImportDuplicates.sameWord]
  /// says, compared only within a language.
  ///
  /// Left out: words to import that the import itself links to a saved word
  /// (the same id, or the same word and meaning), words split apart (#478),
  /// and the saved words of a lesson the same file updates, whose changed
  /// words are edits of them. [reviews], from another app's export, count
  /// as the imported words' reviews, so that a merge keeps the progress of
  /// the word with more.
  Future<List<ImportDuplicate>> duplicatesBeforeImport(
    List<YamlParseResult> parsedLessons, {
    Iterable<ImportedReview> reviews = const [],
  }) async {
    final savedIds = <String>{};
    final savedMeanings = <String>{};
    for (final vocab in _lessons.expand((lesson) => lesson.vocabularies)) {
      savedIds
        ..add(vocab.id)
        ..addAll(vocab.mergedFromIds);
      savedMeanings.add(_vocabMeaningIdentity(vocab));
    }
    final reviewed = <String, int>{};
    for (final review in reviews) {
      reviewed[review.vocabId] = max(
        reviewed[review.vocabId] ?? 0,
        max(1, review.repetitions + review.lapses),
      );
    }
    final incoming = <String, List<Lesson>>{};
    final edited = <Lesson>{};
    for (final parsed in parsedLessons) {
      final lesson = parsed.lesson;
      final (target, _) = _importTarget(lesson);
      if (target != null &&
          (_sameVirtualPath(target, lesson) ||
              _sameSourcePath(target, lesson))) {
        edited.add(target);
      }
      (incoming[lesson.languageKey] ??= []).add(lesson);
    }

    final pairs = <ImportDuplicate>[];
    for (final MapEntry(key: language, value: lessons) in incoming.entries) {
      final meaningLanguage = <String, String>{};
      for (final lesson in lessons) {
        for (final vocab in lesson.vocabularies) {
          if (savedIds.contains(vocab.id) ||
              (!vocab.idIsExplicit &&
                  savedMeanings.contains(_vocabMeaningIdentity(vocab)))) {
            continue;
          }
          meaningLanguage.putIfAbsent(vocab.id, () => lesson.meaningLanguage);
        }
      }
      if (meaningLanguage.isEmpty) continue;
      final found = ImportDuplicates.find(
        saved: _vocabGroupsIn(
          _lessons.where(
            (lesson) =>
                lesson.languageKey == language && !edited.contains(lesson),
          ),
          null,
        ),
        incoming: [
          for (final group in _vocabGroupsIn(
            lessons,
            meaningLanguage.keys.toSet(),
          ))
            VocabGroup(
              id: group.id,
              entry: group.entry,
              reviews: max(group.reviews, reviewed[group.id] ?? 0),
              language: group.language,
            )..lessonTitles.addAll(group.lessonTitles),
        ],
        language: lessons.first.targetLanguage,
        meaningLanguage: meaningLanguage,
      );
      for (final pair in found) {
        if (!isSplitPair(pair.incoming.id, pair.other.id)) pairs.add(pair);
      }
      // Lets the screen draw between languages of a large import.
      await Future<void>.delayed(Duration.zero);
    }
    return pairs;
  }

  /// Merges the words the person said were the same word before an import
  /// ([duplicatesBeforeImport]), each set into the word picked to keep its
  /// progress, as Find duplicates does, so each merge can be undone there.
  /// Skips a word the import did not bring after all, as when a lesson
  /// clash kept the saved lesson. Returns how many merges were made.
  Future<int> mergeAfterImport(
    List<({String survivorId, List<String> absorbedIds})> merges,
  ) async {
    var made = 0;
    for (final merge in merges) {
      final ids = {
        for (final vocab in _lessons.expand((lesson) => lesson.vocabularies))
          vocab.id,
      };
      if (!ids.contains(merge.survivorId)) continue;
      final record = await mergeVocab(
        survivorId: merge.survivorId,
        absorbedIds: merge.absorbedIds.where(ids.contains),
        source: 'import',
      );
      if (record != null) made++;
    }
    return made;
  }

  /// Sets up the cards of words imported from another app's export, such as
  /// Pleco's (#412), and returns how many cards changed:
  ///
  /// A word new to the app comes in studied in exactly one direction. A word
  /// it had before, of [known] (every word is new when it is empty), keeps
  /// the cards the person turned on and off: the import turns none of its
  /// cards on, and turns one off only while it is new and the word keeps
  /// another card on.
  ///
  /// - [reviews], the progress the export brings, goes on its words'
  ///   target-to-native cards ([ImportedReview.applyTo]). A new word's is
  ///   turned on: a word reviewed there is reviewed here the same way,
  ///   whatever its part of speech gives it. Its native-to-target card is
  ///   turned off while it is new.
  /// - The words [exported] have their native-to-target card set up as every
  ///   import does for new words ([_setUpClozeCard]). For an export, the
  ///   words the app had before are set up too, within the limits above.
  ///
  /// While [ReviewLog.enabled], each card of [reviews] gets one entry for
  /// them in the review log ([ReviewLogEntry.fromImport], #426), whether or
  /// not the import changed the card, so importing an export again fills in
  /// cards imported before the log. A card never gets a second one: an
  /// entry that differs, as when a later version reads the export better or
  /// the other app has reviewed the card since, is replaced. Not counted in
  /// the returned number.
  Future<int> applyImportedReviews(
    Iterable<ImportedReview> reviews, {
    Iterable<String> exported = const [],
    Set<String> known = const {},
  }) => PerfLog.time(
    'import.reviews',
    () => _applyImportedReviews(reviews, exported, known),
    always: true,
    detail: (changed) => {'cards': changed},
  );

  /// Imports [parsedLessons] as [importParsedLessons] does, then sets up the
  /// cards of their words from an export ([applyImportedReviews]), knowing
  /// which words the app had before.
  Future<List<Lesson>> importLessonFiles(
    List<YamlParseResult> parsedLessons, {
    Iterable<ImportedReview> reviews = const [],
    Iterable<String> exported = const [],
    void Function(int current, int total)? onProgress,
    Future<LessonClashChoice> Function(LessonNameClash clash)? onClash,
  }) async {
    final known = {
      for (final lesson in _lessons)
        for (final vocab in lesson.vocabularies) vocab.id,
    };
    final lessons = await importParsedLessons(
      parsedLessons,
      onProgress: onProgress,
      onClash: onClash,
    );
    await applyImportedReviews(reviews, exported: exported, known: known);
    return lessons;
  }

  Future<int> _applyImportedReviews(
    Iterable<ImportedReview> reviews,
    Iterable<String> exported,
    Set<String> known,
  ) async {
    if (reviews.isEmpty && exported.isEmpty) return 0;
    final byId = <String, VocabItem>{};
    final languageOf = <String, String>{};
    for (final lesson in _lessons) {
      for (final vocab in lesson.vocabularies) {
        byId.putIfAbsent(vocab.id, () => vocab);
        languageOf.putIfAbsent(vocab.id, () => lesson.languageKey);
      }
    }
    // A word merged into another (#501) is still in the export under its
    // own id: its reviews go to the word it was merged into, where the
    // newer progress wins ([ImportedReview.applyTo]).
    for (final vocab in _lessons.expand((lesson) => lesson.vocabularies)) {
      for (final id in vocab.mergedFromIds) {
        byId.putIfAbsent(id, () => vocab);
      }
    }
    final logged = {
      for (final (index, entry) in _reviewLog.indexed)
        if (entry.isImported) entry.cardId: index,
    };
    var changed = 0;
    var logChanged = false;
    for (final review in reviews) {
      final vocab = byId[review.vocabId];
      if (vocab == null) continue;
      final card = vocab.cardTargetToNative;
      final cloze = vocab.cardNativeToTarget;
      var shown = false;
      if (!known.contains(vocab.id) && !card.isEnabled) {
        card.isEnabled = true;
        shown = true;
      }
      // One direction per word: the cloze card a verb's or adjective's part
      // of speech turned on is hidden while it is new, but never the word's
      // last card.
      final hidden =
          card.isEnabled && cloze.isEnabled && cloze.status == SrsStatus.isNew;
      if (hidden) cloze.isEnabled = false;
      if (review.applyTo(card) || shown || hidden) changed++;
      if (ReviewLog.enabled) {
        final entry = _importedLogEntry(
          review,
          card,
          vocab,
          languageOf[vocab.id],
        );
        final index = logged[card.id];
        if (index == null) {
          logged[card.id] = _reviewLog.length;
          _reviewLog.add(entry);
          logChanged = true;
        } else if (jsonEncode(_reviewLog[index].toJson()) !=
            jsonEncode(entry.toJson())) {
          _reviewLog[index] = entry;
          logChanged = true;
        }
      }
    }
    if (logChanged) await StorageService.saveReviewLog(_reviewLog);
    final entriesOf = <String, List<VocabItem>>{};
    for (final vocab in _lessons.expand((lesson) => lesson.vocabularies)) {
      (entriesOf[vocab.id] ??= []).add(vocab);
    }
    final watch = Stopwatch()..start();
    await _lookingUpSentences(() async {
      for (final id in {...exported}) {
        await _breatheAfter(watch);
        final vocab = byId[id];
        if (vocab == null) continue;
        changed += _setUpClozeCard(
          entriesOf[vocab.id]!,
          isNew: !known.contains(vocab.id),
        );
      }
    });
    if (changed > 0) await saveState();
    return changed;
  }

  /// The review log's entry for [review], the reviews another app made of
  /// [card], [vocab]'s target-to-native card, in a lesson of [language].
  ReviewLogEntry _importedLogEntry(
    ImportedReview review,
    SrsCard card,
    VocabItem vocab,
    String? language,
  ) {
    // The state the import gives a new card, whatever this card has had
    // since: a replay starts from there.
    final imported = SrsCard(id: card.id, direction: card.direction);
    review.applyTo(imported);
    return ReviewLogEntry.fromImport(
      at: review.lastReviewed,
      cardId: card.id,
      wordId: vocab.id,
      direction: card.direction,
      language: language,
      rating: review.lastRating,
      after: ReviewCardState.of(imported),
      imported: ImportedHistory(
        source: review.source,
        firstReviewed: review.firstReviewed,
        grades: review.grades,
        interval: review.interval,
        ease: review.easeFactor,
        lapses: review.lapses,
      ),
    );
  }

  @override
  String _followMerges(String id) {
    final merges = _mergedInto;
    if (merges == null) return id;
    var current = id;
    for (var hops = 0; merges.containsKey(current); hops++) {
      if (hops > merges.length) break;
      current = merges[current]!;
    }
    return current;
  }

  Lesson _applyParsedLesson(
    YamlParseResult parsed, {
    required Lesson? existing,
    Map<String, List<Sentence>>? sentenceIndex,
    Map<String, VocabItem>? vocabIndex,
  }) {
    _mergedInto = {};
    final shownBefore = activeLanguage;
    try {
      final lesson = _applyParsedLessonTracked(
        parsed,
        existing: existing,
        sentenceIndex: sentenceIndex,
        vocabIndex: vocabIndex,
      );
      // A new lesson in a language that is not the one shown would be
      // imported out of sight: show its language.
      final language = lesson.languageKey;
      if (existing == null && shownBefore != null && language != shownBefore) {
        _pickedLanguage = language;
        unawaited(StorageService.saveActiveLanguage(language));
      }
      return lesson;
    } finally {
      _mergedInto = null;
    }
  }

  Lesson _applyParsedLessonTracked(
    YamlParseResult parsed, {
    required Lesson? existing,
    Map<String, List<Sentence>>? sentenceIndex,
    Map<String, VocabItem>? vocabIndex,
  }) {
    final existingLesson = existing;
    if (existingLesson != null) {
      // Only the file a lesson came from can have had its entries edited:
      // another file that takes the lesson's name brings other words.
      final sameFile =
          _sameVirtualPath(existingLesson, parsed.lesson) ||
          _sameSourcePath(existingLesson, parsed.lesson);
      final sameFolder = isSameHierarchyPath(
        existingLesson.folderPath,
        parsed.lesson.folderPath,
      );
      // Keep a name given to tell it from another lesson in its folder.
      final nameTaken = _lessons.any(
        (other) =>
            !identical(other, existingLesson) &&
            isSameHierarchyPath(other.folderPath, parsed.lesson.folderPath) &&
            _sameName(other, parsed.lesson),
      );
      if (!nameTaken) {
        existingLesson.title = sameFolder
            ? parsed.lesson.title
            : parsed.lesson.displayTitle;
      }
      if (sameFolder) {
        existingLesson.unitTitle =
            parsed.lesson.unitTitle ?? existingLesson.unitTitle;
      }
      existingLesson.targetLanguage = parsed.lesson.targetLanguage;
      // Vocabulary added without `meaning:` keeps the lesson's (#352).
      if (parsed.lesson.hasMeaningLanguage) {
        existingLesson.meaningLanguage = parsed.lesson.meaningLanguage;
      }
      if (parsed.lesson.markdownContent.isNotEmpty) {
        existingLesson.markdownContent = parsed.lesson.markdownContent;
      }
      if (parsed.lesson.fileName != null) {
        existingLesson.fileName = parsed.lesson.fileName;
        existingLesson.fileFolder = parsed.lesson.fileFolder;
      }
      _mergeImportedLesson(
        existingLesson,
        parsed,
        sentenceIndex,
        edits: sameFile,
      );
    } else {
      if (vocabIndex == null) {
        _reuseExistingVocabProgress(
          parsed.lesson.vocabularies,
          parsed.lesson.id,
        );
      } else {
        _reuseVocabProgressFromIndex(
          parsed.lesson.vocabularies,
          vocabIndex,
          parsed.lesson.id,
        );
      }
      final sentenceIds = <String, String>{};
      for (final sentence in parsed.sentences) {
        sentenceIds[sentence.id] = _upsertSentence(
          sentence,
          language: parsed.lesson.languageKey,
          bySignature: sentenceIndex,
        ).id;
      }
      sentenceIds.updateAll((_, id) => _followMerges(id));
      for (final vocab in parsed.lesson.vocabularies) {
        _redirectSentences(vocab, sentenceIds);
        vocab.shared.stampUnowned(parsed.lesson.id);
      }
      _lessons.add(parsed.lesson);
      _selectedLessonId = parsed.lesson.id;
    }
    return existingLesson ?? parsed.lesson;
  }

  Future<void> _saveImportedLessons() async {
    await StorageService.saveSentences(_sentences);
    await StorageService.saveLessons(_lessons);
    _loadNewHanFonts();
  }

  /// The saved lesson [incoming] would update, and whether that has to be
  /// asked (see [importParsedLessons]).
  (Lesson?, bool) _importTarget(Lesson incoming) {
    final sourceMatches = _lessons
        .where((lesson) => _sameSourcePath(lesson, incoming))
        .toList();
    if (sourceMatches.length == 1) return (sourceMatches.single, false);

    final inFolder = _lessons
        .where(
          (lesson) =>
              isSameHierarchyPath(lesson.folderPath, incoming.folderPath),
        )
        .toList();
    for (final lesson in inFolder) {
      if (_sameVirtualPath(lesson, incoming)) return (lesson, false);
    }
    for (final lesson in inFolder) {
      if (_sameName(lesson, incoming) ||
          (lesson.fileName == null &&
              _lessonIdentity(lesson) == _lessonIdentity(incoming))) {
        return (lesson, true);
      }
    }
    return (null, false);
  }

  /// [lesson]'s name with the first ` (2)`, ` (3)`, … suffix no other lesson
  /// in [folder] has.
  String _unusedName(Lesson lesson, List<String> folder) {
    final taken = {
      for (final other in _lessons)
        if (!identical(other, lesson) &&
            isSameHierarchyPath(other.folderPath, folder))
          other.displayTitle.trim().toLowerCase(),
    };
    final base = lesson.displayTitle.trim();
    for (var n = 2; ; n++) {
      final name = '$base ($n)';
      if (!taken.contains(name.toLowerCase())) return name;
    }
  }

  /// Whether a saved lesson is the one [file] would update when imported
  /// (a lesson file without its vocabulary, from
  /// [YamlParserService.lessonFileInfo]). A file whose lesson was deleted
  /// has none, and is to be imported again even if it has not changed.
  bool hasLessonForFile(Lesson file) =>
      _importTarget(file).$1 != null || _regroupedLessonsFor(file).isNotEmpty;

  /// The ids of the words in the saved lesson that importing [incoming]
  /// would update. A dictionary fills a word in with the meaning it has
  /// there, which may not be the likeliest one.
  Set<String> savedWordIdsFor(Lesson incoming) {
    final (lesson, _) = _importTarget(incoming);
    return {
      for (final lesson
          in lesson == null ? _regroupedLessonsFor(incoming) : [lesson])
        for (final vocab in lesson.vocabularies) ...[
          vocab.id,
          ...vocab.mergedFromIds,
        ],
    };
  }

  /// The lessons *Regroup words* made from the folder [incoming] goes in,
  /// of its language when it says one ([Lesson.regroup]): those whose files were in its
  /// file folder, or with no file folder, those in its app folder. Empty
  /// when that folder wasn't regrouped.
  List<Lesson> _regroupedLessonsFor(Lesson incoming) {
    // A file read only for its title and path doesn't say its language.
    final language =
        incoming.targetLanguage == YamlParserService.unknownLanguage
        ? null
        : incoming.languageKey;
    final fileFolder = incoming.fileFolder?.toLowerCase();
    return [
      for (final lesson in _lessons)
        if (lesson.regroup != null &&
            (language == null || lesson.languageKey == language) &&
            (fileFolder != null && lesson.fileFolder != null
                ? lesson.fileFolder!.toLowerCase() == fileFolder
                : isSameHierarchyPath(lesson.folderPath, incoming.folderPath)))
          lesson,
    ];
  }

  /// Imports [parsed], a file of a folder regrouped into [regrouped], into
  /// those lessons instead of a lesson of its own: each word updates the
  /// word with its id where it is now, and the others go into the folder's
  /// lesson of words added since ([RegroupTier.imported]), made when there
  /// is none. Returns that lesson, or else the first lesson it updated.
  Lesson _importIntoRegrouped(
    YamlParseResult parsed,
    List<Lesson> regrouped,
    Map<String, List<Sentence>>? sentenceIndex,
  ) {
    final holder = <String, Lesson>{
      for (final lesson in regrouped)
        for (final word in lesson.vocabularies) word.id: lesson,
    };
    final byLesson = <Lesson, List<VocabItem>>{};
    final added = <VocabItem>[];
    for (final word in parsed.lesson.vocabularies) {
      final lesson = holder[word.id];
      if (lesson == null) {
        added.add(word);
      } else {
        byLesson.putIfAbsent(lesson, () => []).add(word);
      }
    }
    Lesson? addedLesson;
    if (added.isNotEmpty) {
      final template = regrouped.first;
      addedLesson = regrouped
          .where((lesson) => lesson.regroup == RegroupTier.imported.key)
          .firstOrNull;
      if (addedLesson == null) {
        addedLesson = Lesson(
          title: RegroupTier.imported.label,
          unitTitle: template.unitTitle,
          targetLanguage: template.targetLanguage,
          meaningLanguage: template.meaningLanguage,
          fileFolder: template.fileFolder,
          regroup: RegroupTier.imported.key,
        );
        final at = _lessons.lastIndexWhere(regrouped.contains);
        _lessons.insert(at + 1, addedLesson);
      }
      byLesson[addedLesson] = [...?byLesson[addedLesson], ...added];
    }
    _mergedInto = {};
    try {
      for (final MapEntry(key: lesson, value: words) in byLesson.entries) {
        final sentenceIds = {for (final word in words) ...word.sentenceIds};
        _mergeImportedLesson(
          lesson,
          YamlParseResult(
            lesson: Lesson(
              id: parsed.lesson.id,
              title: parsed.lesson.title,
              unitTitle: parsed.lesson.unitTitle,
              targetLanguage: parsed.lesson.targetLanguage,
              meaningLanguage: parsed.lesson.meaningLanguage,
              vocabularies: words,
            ),
            sentences: [
              for (final sentence in parsed.sentences)
                if (sentenceIds.contains(sentence.id)) sentence,
            ],
          ),
          sentenceIndex,
          edits: false,
        );
      }
    } finally {
      _mergedInto = null;
    }
    return addedLesson ?? byLesson.keys.firstOrNull ?? regrouped.first;
  }

  /// The language of the lesson saved from [file] (a lesson without its
  /// vocabulary, [YamlParserService.lessonFileInfo]), matched by its path,
  /// or null. A file that doesn't say its language keeps the one it was
  /// imported with, instead of asking again (#296).
  String? savedLanguageForFile(Lesson file) {
    final (lesson, ask) = _importTarget(file);
    return lesson == null || ask ? null : lesson.targetLanguage;
  }

  /// What [markdown], the text of a lesson file, needs for its vocabulary
  /// to say what the app does, or null when it needs nothing or no saved
  /// lesson is at the file's virtual path. [file] is the file without its
  /// vocabulary ([YamlParserService.lessonFileInfo]).
  ///
  /// Throws a [FormatException] when the file cannot be updated safely.
  LessonFileUpdate? planFileUpdate(String markdown, Lesson file) {
    final (lesson, ask) = _importTarget(file);
    if (lesson == null || ask) return null;
    return LessonFileUpdate.plan(markdown, lesson, {
      for (final sentence in _sentences) sentence.id: sentence,
    });
  }

  /// Records that the files of [written] now say what the app does, so the
  /// next import of them takes only what is edited in them from then on.
  Future<void> adoptFileUpdates(Iterable<LessonFileUpdate> written) async {
    var changed = false;
    for (final update in written) {
      for (final entry in update.sources.entries) {
        entry.key.source = entry.value;
        changed = true;
      }
    }
    if (changed) await StorageService.saveLessons(_lessons);
  }

  /// Gives saved lessons the real file paths of [files] (lessons without
  /// vocabulary, from [YamlParserService.lessonFileInfo]): files a folder or
  /// ZIP import skipped because they had not changed, so a lesson imported
  /// before file paths were kept still follows its file. A lesson in the
  /// same app folder with the same file name takes the file's folder names;
  /// one with no file name takes both, when it is the only lesson in that
  /// folder that the file matches the way an import would (by name, or the
  /// older `Lesson <number>` rule). Returns how many lessons changed.
  Future<int> adoptFilePaths(List<Lesson> files) async {
    var changed = 0;
    for (final file in files) {
      final name = file.fileName?.toLowerCase();
      if (name == null) continue;
      final inFolder = _lessons
          .where(
            (lesson) => isSameHierarchyPath(lesson.folderPath, file.folderPath),
          )
          .toList();
      final same = inFolder
          .where((lesson) => lesson.fileName?.toLowerCase() == name)
          .toList();
      if (same.length == 1) {
        if (same.single.fileFolder != file.fileFolder) {
          same.single.fileFolder = file.fileFolder;
          changed++;
        }
        continue;
      }
      if (same.isNotEmpty) continue;
      final matches = inFolder
          .where(
            (lesson) =>
                lesson.fileName == null &&
                (_sameName(lesson, file) ||
                    _lessonIdentity(lesson) == _lessonIdentity(file)),
          )
          .toList();
      if (matches.length != 1) continue;
      matches.single
        ..fileName = file.fileName
        ..fileFolder = file.fileFolder;
      changed++;
    }
    if (changed > 0) await saveState();
    return changed;
  }

  /// Saved lessons that share a name with an earlier lesson in their folder
  /// (each against the first one), for the person to sort out. Lessons at
  /// the same virtual path are merged without asking when loaded or synced.
  List<LessonNameClash> get lessonNameClashes {
    final byName = <String, Lesson>{};
    final byPath = <String, Lesson>{};
    final clashes = <LessonNameClash>[];
    for (final lesson in _lessons) {
      final nameKey =
          '${hierarchyFolderKey(lesson.folderPath)}'
          '\n${lesson.displayTitle.trim().toLowerCase()}';
      final pathKey = _pathKey(lesson);
      final earlier = byName[nameKey] ?? byPath[pathKey];
      if (earlier == null) {
        byName[nameKey] = lesson;
        byPath[pathKey] = lesson;
        continue;
      }
      final sameName = _sameName(earlier, lesson);
      clashes.add(
        LessonNameClash(
          existing: earlier,
          incoming: lesson,
          renamedTitle: sameName
              ? _unusedName(lesson, lesson.folderPath)
              : lesson.displayTitle,
          sameFile: _pathKey(earlier) == pathKey,
        ),
      );
    }
    return clashes;
  }

  /// Settles a clash from [lessonNameClashes]: the lesson [choice] keeps
  /// overwrites the other (which goes, after giving the kept one any words
  /// it lacks, so no study progress is lost), or both stay: the later one
  /// is renamed if the names match, and lets go of the file if they share
  /// one.
  Future<void> resolveLessonNameClash(
    LessonNameClash clash,
    LessonClashChoice choice,
  ) async {
    var chatsMoved = false;
    switch (choice) {
      case LessonClashChoice.keepExisting:
        chatsMoved = _absorbLesson(clash.existing, clash.incoming);
      case LessonClashChoice.keepIncoming:
        chatsMoved = _absorbLesson(clash.incoming, clash.existing);
      case LessonClashChoice.keepBoth:
        // Two lessons from one file: the first keeps it, so the next import
        // of the file updates that one, and the second goes back to a
        // virtual path from its title.
        if (clash.sameFile) {
          clash.incoming
            ..fileName = null
            ..fileFolder = null;
        }
        if (_sameName(clash.existing, clash.incoming)) {
          _rename(
            clash.incoming,
            _unusedName(clash.incoming, clash.incoming.folderPath),
          );
        }
    }
    if (chatsMoved) await StorageService.saveAiDiscussions(_aiDiscussions);
    await saveState();
  }

  /// Moves [other]'s words that [primary] lacks into [primary], joins
  /// [other]'s AI chat into [primary]'s (oldest message first), then removes
  /// [other]. Returns whether a chat moved.
  bool _absorbLesson(Lesson primary, Lesson other) {
    if (identical(primary, other)) return false;
    final ids = {for (final vocab in primary.vocabularies) vocab.id};
    for (final vocab in other.vocabularies) {
      if (ids.add(vocab.id)) primary.vocabularies.add(vocab);
    }
    for (final sentence in _sentences) {
      if (sentence.lessonId == other.id) sentence.lessonId = primary.id;
    }
    if (primary.markdownContent.trim().isEmpty) {
      primary.markdownContent = other.markdownContent;
    }
    if (primary.fileName == null) {
      primary.fileName = other.fileName;
      primary.fileFolder = other.fileFolder;
    }
    _lessons.removeWhere((lesson) => identical(lesson, other));
    if (_selectedLessonId == other.id) _selectedLessonId = primary.id;
    if (primary.id == other.id) return false;
    final chat = _aiDiscussions.remove(LessonAiPrompt.discussionId(other.id));
    if (chat == null) return false;
    _joinAiDiscussion(LessonAiPrompt.discussionId(primary.id), chat);
    return true;
  }

  /// Merges saved lessons at the same virtual path (say, one file imported
  /// on two devices before they synced) into the first of them, with their
  /// AI chats, when that keeps all their text: the same text, or one has
  /// none. Pairs whose texts differ are left for [lessonNameClashes]. Returns whether any lessons were merged, and whether any
  /// chats moved.
  @override
  ({bool lessons, bool chats}) _mergeSameVirtualPathLessons() {
    final first = <String, Lesson>{};
    final merges = <(Lesson, Lesson)>[];
    for (final lesson in _lessons) {
      // As [_sameVirtualPath]: the app folders and the file name, so a
      // lesson saved before original folder names were kept compares the
      // same as one imported since.
      final key = _pathKey(lesson);
      final earlier = first[key];
      if (earlier == null) {
        first[key] = lesson;
      } else if (_textFits(earlier, lesson)) {
        merges.add((earlier, lesson));
      }
      // Otherwise merging would drop one lesson's text: the pair is left
      // for the person to sort out ([lessonNameClashes]), where the
      // warning says so.
    }
    var chats = false;
    for (final (primary, other) in merges) {
      if (_absorbLesson(primary, other)) chats = true;
    }
    return (lessons: merges.isNotEmpty, chats: chats);
  }
}

/// [map] with Korean syllables in its keys composed, as lesson names are
/// ([Lesson]), so the order and expansion saved for a folder whose name a
/// Mac stored as separate jamo still find it.
Map<String, V> _composedKeys<V>(Map<String, V> map) => {
  for (final entry in map.entries) composeHangul(entry.key): entry.value,
};

bool _sameName(Lesson a, Lesson b) =>
    a.displayTitle.trim().toLowerCase() == b.displayTitle.trim().toLowerCase();

bool _sameVirtualPath(Lesson a, Lesson b) =>
    isSameHierarchyPath(a.folderPath, b.folderPath) &&
    a.virtualFileName.toLowerCase() == b.virtualFileName.toLowerCase();

bool _sameSourcePath(Lesson a, Lesson b) =>
    a.fileName != null &&
    b.fileName != null &&
    a.fileName!.toLowerCase() == b.fileName!.toLowerCase() &&
    (a.fileFolder ?? '').toLowerCase() == (b.fileFolder ?? '').toLowerCase();

void _rename(Lesson lesson, String name) {
  final parts = splitHierarchyPath(lesson.title);
  lesson.title = parts.length <= 1
      ? name
      : joinHierarchyPath([...parts.take(parts.length - 1), name]);
}

/// The app folders and file name of [lesson], ignoring case: two lessons
/// with the same one come from the same file ([_sameVirtualPath]).
String _pathKey(Lesson lesson) => [
  for (final part in [...lesson.folderPath, lesson.virtualFileName])
    part.toLowerCase(),
].join('/');

/// Whether merging [a] and [b] keeps all their text: the same text, or
/// one of them has none.
bool _textFits(Lesson a, Lesson b) {
  final textA = a.markdownContent.trim();
  final textB = b.markdownContent.trim();
  return textA.isEmpty || textB.isEmpty || textA == textB;
}

String _lessonIdentity(Lesson lesson) {
  final lessonNumber = RegExp(
    r'^(Lesson\s+\d+)',
    caseSensitive: false,
  ).firstMatch(lesson.displayTitle.trim());
  return lessonNumber?.group(1)?.toLowerCase() ??
      lesson.displayTitle.trim().toLowerCase();
}

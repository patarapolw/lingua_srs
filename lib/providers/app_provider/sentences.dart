part of '../app_provider.dart';

/// The Sentence Pool: lookup, upsert, links to words, and its upkeep.
mixin _SentencesArea on _AppProviderState {
  /// Merges sentences of a language with the same text into one, and points
  /// every word at it, once each language has its own ([_splitByLanguage]).
  /// Every device must keep the same copy, or two devices that imported
  /// the same sentence would each delete the other's and lose it when they
  /// sync (#90). So the copy kept does not depend on the order of the list:
  /// the one with a recording, then the smallest id. The others' notes, TTS
  /// text, recording and lesson fill in what it lacks, in that same order.
  /// Returns whether anything changed.
  @override
  bool _canonicalizeSentencePool() {
    final split = _splitByLanguage();
    final bySignature = <String, List<Sentence>>{};
    for (final sentence in _sentences) {
      (bySignature[_sentenceSignature(sentence)] ??= []).add(sentence);
    }
    final alike = [
      for (final group in bySignature.values)
        if (group.length > 1) group,
    ];
    if (alike.isEmpty) return split;
    final codes = _sentenceCodes();
    final groups = [
      for (final group in alike)
        for (final same in _byLanguage(group, codes))
          if (same.length > 1) same,
    ];
    if (groups.isEmpty) return split;

    bool hasAudio(Sentence sentence) =>
        sentence.audioUrl?.trim().isNotEmpty == true;
    bool hasText(String? text) => text?.trim().isNotEmpty == true;
    final merged = <Sentence>{};
    final redirectedIds = <String, String>{};
    for (final group in groups) {
      final ranked = [...group]
        ..sort((a, b) {
          final byAudio = (hasAudio(b) ? 1 : 0).compareTo(hasAudio(a) ? 1 : 0);
          return byAudio != 0 ? byAudio : a.id.compareTo(b.id);
        });
      final canonical = ranked.first;
      for (final other in ranked.skip(1)) {
        if (!hasText(canonical.notes) && hasText(other.notes)) {
          canonical.notes = other.notes;
        }
        if (!hasText(canonical.ttsText) && hasText(other.ttsText)) {
          canonical.ttsText = other.ttsText;
        }
        if (!hasAudio(canonical) && hasAudio(other)) {
          canonical.audioUrl = other.audioUrl;
        }
        canonical.lessonId ??= other.lessonId;
        redirectedIds[other.id] = canonical.id;
        merged.add(other);
      }
    }

    for (final vocab in _lessons.expand((lesson) => lesson.vocabularies)) {
      _redirectSentences(vocab, redirectedIds);
    }
    _followSeenSentences(redirectedIds);
    _sentences = [
      for (final sentence in _sentences)
        if (!merged.contains(sentence)) sentence,
    ];
    return true;
  }

  /// [group], sentences with the same text, by their language in [codes].
  /// One whose language nothing says goes with the others: those of the
  /// language its script suggests, or else the first by its code, so that
  /// every device decides alike. One that came with a lesson not here is left
  /// out: the lesson may still be on its way from another device, which would
  /// lose the sentence if it were merged into another language's.
  List<List<Sentence>> _byLanguage(
    List<Sentence> group,
    Map<String, String> codes,
  ) {
    final byCode = <String, List<Sentence>>{};
    final unknown = <Sentence>[];
    for (final sentence in group) {
      final code = codes[sentence.id];
      if (code == null && sentence.lessonId != null) continue;
      (code == null ? unknown : byCode[code] ??= []).add(sentence);
    }
    if (byCode.isEmpty) return [unknown];
    final guess = LanguageSupport.detect([group.first.targetText]);
    final code = byCode.containsKey(guess)
        ? guess
        : byCode.keys.reduce((a, b) => a.compareTo(b) <= 0 ? a : b);
    byCode[code]!.addAll(unknown);
    return [...byCode.values];
  }

  /// Gives each language a sentence of its own where words of several use
  /// one, as they did before languages were told apart (#612). The language
  /// of the lesson the sentence came with keeps it, or else the first by its
  /// code. The others get a copy, whose id every device makes alike, so that
  /// they agree once they sync. Its notes are the same until the lesson is
  /// imported again, as which language they were for isn't known. Returns
  /// whether anything changed.
  bool _splitByLanguage() {
    final firstCode = <String, String>{};
    final shared = <String>{};
    for (final lesson in _lessons) {
      final code = Lesson.languageCodeOf(lesson.languageKey);
      for (final vocab in lesson.vocabularies) {
        for (final id in vocab.sentenceIds) {
          if (firstCode.putIfAbsent(id, () => code) != code) shared.add(id);
        }
      }
    }
    if (shared.isEmpty) return false;
    final users = <String, Map<String, Set<Lesson>>>{};
    for (final lesson in _lessons) {
      final code = Lesson.languageCodeOf(lesson.languageKey);
      for (final vocab in lesson.vocabularies) {
        for (final id in vocab.sentenceIds.where(shared.contains)) {
          ((users[id] ??= {})[code] ??= {}).add(lesson);
        }
      }
    }
    final codeOfLesson = {
      for (final lesson in _lessons)
        lesson.id: Lesson.languageCodeOf(lesson.languageKey),
    };
    final ids = {for (final sentence in _sentences) sentence.id};
    final redirects = <String, Map<String, String>>{};
    final copies = <Sentence>[];
    for (final sentence in _sentences) {
      final byCode = users[sentence.id];
      if (byCode == null || byCode.length < 2) continue;
      final codes = byCode.keys.toList()..sort();
      final own = [
        codeOfLesson[sentence.lessonId],
        sentence.language,
      ].firstWhere(codes.contains, orElse: () => codes.first);
      for (final code in codes) {
        if (code == own) continue;
        final id = '${sentence.id}-$code';
        (redirects[code] ??= {})[sentence.id] = id;
        if (!ids.add(id)) continue;
        copies.add(
          Sentence.fromJson({
            ...sentence.toJson(),
            'id': id,
            'lessonId': byCode[code]!
                .map((lesson) => lesson.id)
                .reduce((a, b) => a.compareTo(b) <= 0 ? a : b),
            'language': null,
          }),
        );
      }
    }
    if (redirects.isEmpty) return false;
    for (final lesson in _lessons) {
      final redirect = redirects[codeOfLesson[lesson.id]];
      if (redirect == null) continue;
      for (final vocab in lesson.vocabularies) {
        _redirectSentences(vocab, redirect);
      }
    }
    for (final MapEntry(key: code, value: redirect) in redirects.entries) {
      _followSeenSentences(redirect, code: code);
    }
    _sentences = [..._sentences, ...copies];
    return true;
  }

  /// Moves the `**` emphasis of sentences saved before each word had its own:
  /// every word linking such a sentence takes the marking as its own, and the
  /// pool keeps plain text. Returns whether anything changed.
  bool _splitSentenceEmphasis() {
    final byId = {for (final sentence in _sentences) sentence.id: sentence};
    var changed = false;
    for (final vocab in _lessons.expand((lesson) => lesson.vocabularies)) {
      for (final id in vocab.sentenceIds) {
        final sentence = byId[id];
        if (sentence == null || vocab.sentenceEmphasis.containsKey(id)) {
          continue;
        }
        if (!Sentence.hasEmphasis(sentence.targetText) &&
            !Sentence.hasEmphasis(sentence.translationText)) {
          continue;
        }
        vocab.sentenceEmphasis[id] = SentenceEmphasis(
          target: sentence.targetText,
          translation: sentence.translationText,
        );
        changed = true;
      }
    }
    for (final sentence in _sentences) {
      final target = Sentence.stripEmphasis(sentence.targetText);
      final translation = Sentence.stripEmphasis(sentence.translationText);
      if (target == sentence.targetText &&
          translation == sentence.translationText) {
        continue;
      }
      sentence
        ..targetText = target
        ..translationText = translation;
      changed = true;
    }
    return changed;
  }

  /// Drops an id a word lists twice. Returns whether anything changed.
  @override
  bool _dedupeSentenceLinks() {
    var changed = false;
    for (final vocab in _lessons.expand((lesson) => lesson.vocabularies)) {
      final unique = _unique(vocab.sentenceIds);
      if (unique.length == vocab.sentenceIds.length) continue;
      vocab.sentenceIds = unique;
      changed = true;
    }
    return changed;
  }

  /// After [sentence] was edited, fits every word's emphasis of it to the new
  /// text: what the edit did not touch stays emphasized, and a word whose
  /// emphasis was edited away gets a fresh suggestion from its own text.
  ///
  /// Returns whether any word's emphasis changed. Emphasis that already fits
  /// the text is left as it is.
  @override
  bool _carryEmphasisTo(Sentence sentence) {
    var changed = false;
    for (final lesson in _lessons) {
      final language = LanguageSupport.of(lesson.targetLanguage);
      final meaning = LanguageSupport.of(lesson.meaningLanguage);
      for (final vocab in lesson.vocabularies) {
        final emphasis = vocab.sentenceEmphasis[sentence.id];
        if (emphasis == null) continue;
        final carried = SentenceEmphasis(
          target:
              Sentence.carryEmphasis(emphasis.target, sentence.targetText) ??
              Sentence.suggestEmphasis(
                sentence.targetText,
                vocab.targetWord,
                target: language,
              ),
          translation:
              Sentence.carryEmphasis(
                emphasis.translation,
                sentence.translationText,
              ) ??
              Sentence.suggestEmphasis(
                sentence.translationText,
                vocab.translation,
                meaning: meaning,
                isVerb: vocab.isVerb,
              ),
        );
        if (carried == emphasis) continue;
        vocab.sentenceEmphasis[sentence.id] = carried;
        changed = true;
      }
    }
    return changed;
  }

  /// The pool sentence with [id], or null when there is none.
  @override
  Sentence? getSentenceById(String id) {
    final indexed = _indexedSentence(id);
    if (indexed != null) return indexed;
    // Not indexed, or the list changed since. Scan for it, as a missing id
    // costs no more than before, and index again only when it is there.
    for (final sentence in _sentences) {
      if (sentence.id != id) continue;
      _indexSentences();
      return sentence;
    }
    return null;
  }

  Sentence? _indexedSentence(String id) {
    final index = _sentenceIndexById[id];
    if (index == null || index >= _sentences.length) return null;
    final sentence = _sentences[index];
    return sentence.id == id ? sentence : null;
  }

  void _indexSentences() {
    final byId = <String, int>{};
    for (var index = 0; index < _sentences.length; index++) {
      // The first of any repeated id, as a scan would find.
      byId.putIfAbsent(_sentences[index].id, () => index);
    }
    _sentenceIndexById = byId;
  }

  @override
  List<Sentence> getSentencesForVocab(VocabItem vocab) {
    return vocab.sentenceIds
        .map((id) => getSentenceById(id))
        .whereType<Sentence>()
        .toList();
  }

  /// Whether [vocab] already has [sentence] as an example: one of its own
  /// sentences is the same ([Sentence.signature]). Looks only at [vocab]'s
  /// sentences, not the whole pool as [findDuplicateSentence] does, so it is
  /// cheap enough to call while building, as the AI chat does for each
  /// example an answer suggests (#411).
  bool hasSameExample(VocabItem vocab, Sentence sentence) {
    final signature = _sentenceSignature(sentence);
    for (final id in vocab.sentenceIds) {
      final existing = getSentenceById(id);
      if (existing != null && _sentenceSignature(existing) == signature) {
        return true;
      }
    }
    return false;
  }

  /// The pool sentence [sentence] would merge into when added, if any: one
  /// of its language, which is [language], or else that of its lesson, or
  /// the one shown.
  Sentence? findDuplicateSentence(Sentence sentence, {String? language}) =>
      _sameSentences(
        sentence,
        _sentences,
        language ?? _languageOfNew(sentence),
      ).firstOrNull;

  /// The language of [sentence], which may not be in the pool yet.
  String? _languageOfNew(Sentence sentence) =>
      _lessons
          .where((lesson) => lesson.id == sentence.lessonId)
          .firstOrNull
          ?.languageKey ??
      sentence.language ??
      activeLanguage;

  /// Those of [among] that are the same as [sentence] in [language]: with its
  /// text, and of its language, or of one nothing says.
  List<Sentence> _sameSentences(
    Sentence sentence,
    Iterable<Sentence> among,
    String? language,
  ) {
    final signature = _sentenceSignature(sentence);
    final alike = [
      for (final other in among)
        if (!identical(other, sentence) &&
            _sentenceSignature(other) == signature)
          other,
    ];
    if (alike.isEmpty || language == null) return alike;
    final codes = _importSentenceCodes ?? _sentenceCodes();
    final code = Lesson.languageCodeOf(language);
    return [
      for (final other in alike)
        if ((codes[other.id] ?? code) == code) other,
    ];
  }

  Future<Sentence> addSentenceToPool(Sentence sentence) async {
    // Added by hand, it has no lesson to tell its language: it is in the
    // language shown.
    if (sentence.lessonId == null && sentence.language == null) {
      final active = activeLanguage;
      if (active != null) sentence.language = Lesson.languageCodeOf(active);
    }
    final canonical = _upsertSentence(
      sentence,
      language: _languageOfNew(sentence),
    );
    await StorageService.saveSentences(_sentences);
    notifyListeners();
    return canonical;
  }

  Future<Sentence> updateSentenceInPool(Sentence sentence) async {
    final canonical = _upsertSentence(
      sentence,
      language: _sentenceCodes()[sentence.id] ?? _languageOfNew(sentence),
    );
    _carryEmphasisTo(canonical);
    await StorageService.saveSentences(_sentences);
    await StorageService.saveLessons(_lessons);
    notifyListeners();
    return canonical;
  }

  /// Removes [sentence] from the pool and from every word listing it as an
  /// example. Saved AI discussions are kept, as they are when a word is deleted.
  Future<void> deleteSentenceFromPool(Sentence sentence) async {
    final before = _sentences.length;
    _sentences.removeWhere((s) => s.id == sentence.id);
    if (_sentences.length == before) return;
    for (final vocab in _lessons.expand((lesson) => lesson.vocabularies)) {
      vocab.sentenceIds.removeWhere((id) => id == sentence.id);
    }
    await StorageService.saveSentences(_sentences);
    await StorageService.saveLessons(_lessons);
    notifyListeners();
  }

  /// Puts [incoming], a sentence of [language], in the pool, merged with
  /// those the same as it in that language.
  @override
  Sentence _upsertSentence(
    Sentence incoming, {
    required String? language,
    Map<String, List<Sentence>>? bySignature,
  }) {
    final signature = _sentenceSignature(incoming);
    // With an index, a missing signature means no duplicates; rescanning the
    // whole pool per sentence made large batch imports quadratic.
    final duplicates = _sameSentences(
      incoming,
      bySignature == null
          ? _sentences
          : bySignature[signature] ?? const <Sentence>[],
      language,
    );
    final candidates = [incoming, ...duplicates];
    // Keep the copy _canonicalizeSentencePool keeps, which every device
    // agrees on: a recording first, then the smallest id. Keeping the incoming
    // copy instead made an import delete a copy pulled from another device,
    // which that device keeps, and push the deletion (#102).
    bool hasAudio(Sentence sentence) =>
        sentence.audioUrl?.trim().isNotEmpty == true;
    final canonical = candidates.reduce((best, sentence) {
      final byAudio = (hasAudio(sentence) ? 1 : 0).compareTo(
        hasAudio(best) ? 1 : 0,
      );
      if (byAudio != 0) return byAudio > 0 ? sentence : best;
      return sentence.id.compareTo(best.id) < 0 ? sentence : best;
    });
    final audioUrl = candidates
        .map((sentence) => sentence.audioUrl)
        .firstWhere(
          (audio) => audio?.trim().isNotEmpty == true,
          orElse: () => null,
        );
    final notes = candidates
        .map((sentence) => sentence.notes)
        .firstWhere((notes) => notes.trim().isNotEmpty, orElse: () => '');
    final ttsText = candidates
        .map((sentence) => sentence.ttsText)
        .firstWhere(
          (tts) => tts?.trim().isNotEmpty == true,
          orElse: () => null,
        );
    canonical
      // The pool is plain text: the `**` marking belongs to each word.
      ..targetText = Sentence.stripEmphasis(incoming.targetText)
      ..translationText = Sentence.stripEmphasis(incoming.translationText)
      ..audioUrl = audioUrl
      ..ttsText = ttsText
      ..notes = notes
      // An edit decides. An import always brings the default (on), so it must
      // not switch a recording back on that was switched off.
      ..useAudio = _importSentenceSet == null
          ? incoming.useAudio
          : candidates.every((sentence) => sentence.useAudio)
      ..lessonId ??= incoming.lessonId;
    final known = _importSentenceSet;
    if (known != null) {
      if (known.add(canonical)) _sentences.add(canonical);
    } else if (!_sentences.any((sentence) => identical(sentence, canonical))) {
      _sentences.add(canonical);
    }

    final removedIds = {
      ...duplicates.map((sentence) => sentence.id),
      if (!identical(canonical, incoming)) incoming.id,
    }..remove(canonical.id);
    if (removedIds.isNotEmpty) {
      final merges = _mergedInto;
      if (merges != null) {
        for (final id in removedIds) {
          merges[id] = canonical.id;
        }
      }
      // A sentence a file brings that the pool already has is not in the
      // pool during an import: only the words being imported list its id,
      // and the import points them at the pool's copy ([_mergedInto]).
      // Going over every saved word and sentence for it made each such
      // sentence cost a pass over the whole library (#345).
      final pooledIds = known == null || known.contains(incoming)
          ? removedIds
          : ({...duplicates.map((sentence) => sentence.id)}
              ..remove(canonical.id));
      if (pooledIds.isNotEmpty) {
        final redirect = {for (final id in pooledIds) id: canonical.id};
        for (final vocab in _lessons.expand((lesson) => lesson.vocabularies)) {
          _redirectSentences(vocab, redirect);
        }
        _followSeenSentences(redirect);
        _sentences.removeWhere((sentence) {
          final remove =
              !identical(sentence, canonical) &&
              pooledIds.contains(sentence.id);
          if (remove) known?.remove(sentence);
          return remove;
        });
      }
    }
    if (language != null) {
      _importSentenceCodes?[canonical.id] = Lesson.languageCodeOf(language);
    }
    if (bySignature != null) {
      // Those of other languages stay.
      bySignature[signature] = [
        for (final other in bySignature[signature] ?? const <Sentence>[])
          if (!identical(other, incoming) && !duplicates.contains(other)) other,
        canonical,
      ];
    }
    return canonical;
  }

  Future<void> linkSentenceToVocab(VocabItem vocab, String sentenceId) async {
    if (!vocab.sentenceIds.contains(sentenceId)) {
      vocab.sentenceIds.add(sentenceId);
      await saveState();
    }
  }

  /// Adds example sentences an AI suggested in a chat about [vocab] to the
  /// word. A new one joins the Sentence Pool with
  /// [LessonAiPrompt.aiSentenceNote] after its notes; one already in the pool
  /// is the learner's, and that sentence is linked as it is. Each is linked
  /// to the word with the AI's `**` marking, or, when the AI marked nothing,
  /// one suggested from the word as the word editor does. Sentences the word
  /// already has are left as they are. Returns the sentences newly linked.
  Future<List<Sentence>> addSuggestedExamples(
    VocabItem vocab,
    List<ExampleSentence> examples,
  ) async {
    String? lessonId;
    var language = LanguageSupport.neutral;
    var meaning = LanguageSupport.neutral;
    String? languageKey;
    for (final lesson in _lessons) {
      if (lesson.vocabularies.any((other) => identical(other, vocab))) {
        lessonId = lesson.id;
        language = LanguageSupport.of(lesson.targetLanguage);
        meaning = LanguageSupport.of(lesson.meaningLanguage);
        languageKey = lesson.languageKey;
        break;
      }
    }
    final added = <Sentence>[];
    for (final (:sentence, :emphasis) in examples) {
      final canonical =
          findDuplicateSentence(sentence, language: languageKey) ??
          _upsertSentence(
            Sentence(
              targetText: sentence.targetText,
              translationText: sentence.translationText,
              audioUrl: sentence.audioUrl,
              ttsText: sentence.ttsText,
              notes: LessonAiPrompt.withNote(
                sentence.notes,
                LessonAiPrompt.aiSentenceNote,
              ),
              lessonId: lessonId,
            ),
            language: languageKey ?? activeLanguage,
          );
      if (vocab.sentenceIds.contains(canonical.id)) continue;
      vocab.sentenceIds.add(canonical.id);
      final target = Sentence.hasEmphasis(emphasis.target)
          ? emphasis.target
          : Sentence.suggestEmphasis(
              canonical.targetText,
              vocab.targetWord,
              target: language,
            );
      if (Sentence.hasEmphasis(target)) {
        vocab.sentenceEmphasis[canonical.id] = SentenceEmphasis(
          target: target,
          translation: Sentence.hasEmphasis(emphasis.target)
              ? emphasis.translation
              : Sentence.suggestEmphasis(
                  canonical.translationText,
                  vocab.translation,
                  meaning: meaning,
                  isVerb: vocab.isVerb,
                ),
        );
      }
      added.add(canonical);
    }
    await saveState();
    return added;
  }

  Future<void> unlinkSentenceFromVocab(
    VocabItem vocab,
    String sentenceId,
  ) async {
    if (vocab.sentenceIds.remove(sentenceId)) {
      await saveState();
    }
  }

  /// Whether the Sentence Pool has a sentence that importing [sentence] in a
  /// lesson of [language] would merge with: the same text and translation,
  /// apart from emphasis, case and spacing.
  bool hasSentenceLike(Sentence sentence, {required String language}) =>
      findDuplicateSentence(sentence, language: language) != null;

  /// Sentences a review of [vocab] may show: the ones linked to it, or else any
  /// pool sentence of its language containing the word.
  List<Sentence> _sentenceCandidatesForVocab(VocabItem vocab) {
    final linked = getSentencesForVocab(vocab);
    if (linked.isNotEmpty) return linked;
    return _poolSentencesWith(vocab).toList();
  }

  /// The pool sentences with [vocab]'s word in them, of its language: 食 is
  /// in Japanese, Mandarin and Cantonese ones, each read its own way (#612).
  Iterable<Sentence> _poolSentencesWith(
    VocabItem vocab, {
    String? language,
  }) sync* {
    if (vocab.targetWord.isEmpty) return;
    for (final sentence in _sentences) {
      if (!sentence.targetText.contains(vocab.targetWord)) continue;
      if (languages.length < 2) {
        yield sentence;
        continue;
      }
      final (words, sentences) = _poolLanguages ??= _readPoolLanguages();
      final code =
          words[vocab] ??
          (language == null ? null : Lesson.languageCodeOf(language));
      // Nothing says a word's language: any sentence will do.
      if (code == null || sentences[sentence.id] == code) yield sentence;
    }
  }

  /// The language of every word and sentence, kept until the code running
  /// now is done: a review's queue and an import ask it for thousands of
  /// words in a row.
  (Map<VocabItem, String>, Map<String, String>)? _poolLanguages;

  /// Whether [_poolLanguages] is kept across waits.
  bool _keepPoolLanguages = false;

  void _forgetPoolLanguages() => _poolLanguages = null;

  /// Runs [lookUp], which looks for many words' sentences a few at a time and
  /// changes no lesson, reading the languages of the pool only once.
  @override
  Future<void> _lookingUpSentences(Future<void> Function() lookUp) async {
    _forgetPoolLanguages();
    _keepPoolLanguages = true;
    try {
      await lookUp();
    } finally {
      _keepPoolLanguages = false;
      _forgetPoolLanguages();
    }
  }

  (Map<VocabItem, String>, Map<String, String>) _readPoolLanguages() {
    if (!_keepPoolLanguages) scheduleMicrotask(_forgetPoolLanguages);
    final words = HashMap<VocabItem, String>.identity();
    for (final lesson in _lessons) {
      final code = Lesson.languageCodeOf(lesson.languageKey);
      for (final vocab in lesson.vocabularies) {
        words[vocab] = code;
      }
    }
    return (words, _sentenceLanguages({...words.values}));
  }

  /// Picks one random sentence linked to the vocab, or falls back to any pool sentence of its language containing the word.
  @override
  Sentence? getRandomSentenceForVocab(VocabItem vocab) {
    final candidates = _sentenceCandidatesForVocab(vocab);
    if (candidates.isEmpty) return null;
    return candidates[Random().nextInt(candidates.length)];
  }

  /// How many sentences a review of [vocab] can choose from.
  int sentenceChoiceCountForVocab(VocabItem vocab) =>
      _sentenceCandidatesForVocab(vocab).length;

  /// Whether a review of [vocab] has a sentence to show: one linked to it,
  /// or a pool sentence of its language containing the word. Stops at the
  /// first. [language] is that of a word in no lesson yet.
  @override
  bool hasSentenceForVocab(VocabItem vocab, {String? language}) {
    if (getSentencesForVocab(vocab).isNotEmpty) return true;
    return _poolSentencesWith(vocab, language: language).isNotEmpty;
  }

  /// The sentence after [current] among those a review of [vocab] may show,
  /// wrapping around, so changing the sentence in review steps through them
  /// all. The first one when [current] is null or no longer among them; null
  /// when there are none.
  Sentence? nextSentenceForVocab(VocabItem vocab, Sentence? current) {
    final candidates = _sentenceCandidatesForVocab(vocab);
    if (candidates.isEmpty) return null;
    final at = current == null
        ? -1
        : candidates.indexWhere((s) => s.id == current.id);
    return candidates[(at + 1) % candidates.length];
  }

  /// The sentence a review card for [vocab] should show after the vocab was
  /// edited: [current] while it is still one of the vocab's sentences, else a
  /// new random pick, so deselecting the sentence on screen swaps it out.
  Sentence? refreshSentenceForVocab(VocabItem vocab, Sentence? current) {
    if (current != null &&
        _sentenceCandidatesForVocab(vocab).any((s) => s.id == current.id)) {
      return current;
    }
    return getRandomSentenceForVocab(vocab);
  }
}

/// Points [vocab] at the sentences [redirect] maps its ids to, and keeps its
/// emphasis with them. When two ids become one, the emphasis already kept
/// for the surviving id wins.
void _redirectSentences(VocabItem vocab, Map<String, String> redirect) {
  if (redirect.isEmpty) return;
  // Most words list none of the ids: leave them as they are, without
  // copying, since a merge in the pool goes over every saved word (#345).
  if (!vocab.sentenceIds.any(redirect.containsKey) &&
      !vocab.sentenceEmphasis.keys.any(redirect.containsKey)) {
    return;
  }
  final emphasis = <String, SentenceEmphasis>{};
  for (final entry in vocab.sentenceEmphasis.entries) {
    if (!redirect.containsKey(entry.key)) emphasis[entry.key] = entry.value;
  }
  for (final entry in vocab.sentenceEmphasis.entries) {
    emphasis.putIfAbsent(redirect[entry.key] ?? entry.key, () => entry.value);
  }
  vocab.sentenceEmphasis = emphasis;
  vocab.sentenceIds = _unique(
    vocab.sentenceIds.map((id) => redirect[id] ?? id),
  );
}

List<T> _unique<T>(Iterable<T> values) {
  final seen = <T>{};
  return values.where(seen.add).toList();
}

String _sentenceSignature(Sentence sentence) => sentence.signature;

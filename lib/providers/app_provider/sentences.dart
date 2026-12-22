part of '../app_provider.dart';

/// The Sentence Pool: lookup, upsert, links to words, and its upkeep.
mixin _SentencesArea on _AppProviderState {
  /// Merges sentences with the same text into one, and points every word at
  /// it. Every device must keep the same copy, or two devices that imported
  /// the same sentence would each delete the other's and lose it when they
  /// sync (#90). So the copy kept does not depend on the order of the list:
  /// the one with a recording, then the smallest id. The others' notes, TTS
  /// text, recording and lesson fill in what it lacks, in that same order.
  /// Returns whether anything changed.
  @override
  bool _canonicalizeSentencePool() {
    final groups = <String, List<Sentence>>{};
    for (final sentence in _sentences) {
      groups.putIfAbsent(_sentenceSignature(sentence), () => []).add(sentence);
    }
    if (groups.values.every((group) => group.length == 1)) return false;

    bool hasAudio(Sentence sentence) =>
        sentence.audioUrl?.trim().isNotEmpty == true;
    bool hasText(String? text) => text?.trim().isNotEmpty == true;
    final kept = <Sentence>{};
    final redirectedIds = <String, String>{};
    for (final group in groups.values) {
      final ranked = [...group]
        ..sort((a, b) {
          final byAudio = (hasAudio(b) ? 1 : 0).compareTo(hasAudio(a) ? 1 : 0);
          return byAudio != 0 ? byAudio : a.id.compareTo(b.id);
        });
      final canonical = ranked.first;
      kept.add(canonical);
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
      }
    }

    for (final vocab in _lessons.expand((lesson) => lesson.vocabularies)) {
      _redirectSentences(vocab, redirectedIds);
    }
    _followSeenSentences(redirectedIds);
    _sentences = [
      for (final sentence in _sentences)
        if (kept.contains(sentence)) sentence,
    ];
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

  /// The pool sentence [sentence] would merge into when added, if any.
  Sentence? findDuplicateSentence(Sentence sentence) {
    final signature = _sentenceSignature(sentence);
    for (final existing in _sentences) {
      if (_sentenceSignature(existing) == signature) return existing;
    }
    return null;
  }

  Future<Sentence> addSentenceToPool(Sentence sentence) async {
    // Added by hand, it has no lesson to tell its language: it is in the
    // language shown.
    if (sentence.lessonId == null && sentence.language == null) {
      final active = activeLanguage;
      if (active != null) sentence.language = Lesson.languageCodeOf(active);
    }
    final canonical = _upsertSentence(sentence);
    await StorageService.saveSentences(_sentences);
    notifyListeners();
    return canonical;
  }

  Future<Sentence> updateSentenceInPool(Sentence sentence) async {
    final canonical = _upsertSentence(sentence);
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

  @override
  Sentence _upsertSentence(
    Sentence incoming, {
    Map<String, List<Sentence>>? bySignature,
  }) {
    final signature = _sentenceSignature(incoming);
    // With an index, a missing signature means no duplicates; rescanning the
    // whole pool per sentence made large batch imports quadratic.
    final duplicates =
        (bySignature != null
                ? bySignature[signature] ?? const <Sentence>[]
                : _sentences.where(
                    (sentence) => _sentenceSignature(sentence) == signature,
                  ))
            .where((sentence) => !identical(sentence, incoming))
            .toList();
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
    bySignature?[signature] = [canonical];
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
    for (final lesson in _lessons) {
      if (lesson.vocabularies.any((other) => identical(other, vocab))) {
        lessonId = lesson.id;
        language = LanguageSupport.of(lesson.targetLanguage);
        break;
      }
    }
    final added = <Sentence>[];
    for (final (:sentence, :emphasis) in examples) {
      final canonical =
          findDuplicateSentence(sentence) ??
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

  /// Whether the Sentence Pool has a sentence that importing [sentence]
  /// would merge with: the same text and translation, apart from emphasis,
  /// case and spacing.
  bool hasSentenceLike(Sentence sentence) {
    final signature = _sentenceSignature(sentence);
    return _sentences.any((s) => _sentenceSignature(s) == signature);
  }

  /// Sentences a review of [vocab] may show: the ones linked to it, or else any
  /// pool sentence containing the word.
  List<Sentence> _sentenceCandidatesForVocab(VocabItem vocab) {
    final linked = getSentencesForVocab(vocab);
    if (linked.isNotEmpty) return linked;
    // Fallback: look in global sentence pool for any sentence matching targetWord
    if (vocab.targetWord.isEmpty) return const [];
    return _sentences
        .where((s) => s.targetText.contains(vocab.targetWord))
        .toList();
  }

  /// Picks one random sentence linked to the vocab, or falls back to any pool sentence containing the word.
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
  /// or a pool sentence containing the word. Stops at the first.
  @override
  bool hasSentenceForVocab(VocabItem vocab) {
    if (getSentencesForVocab(vocab).isNotEmpty) return true;
    final word = vocab.targetWord;
    return word.isNotEmpty &&
        _sentences.any((s) => s.targetText.contains(word));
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

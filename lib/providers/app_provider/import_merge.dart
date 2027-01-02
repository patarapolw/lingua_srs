part of '../app_provider.dart';

/// Merging an imported lesson into the saved one, and reusing progress.
mixin _ImportMergeArea on _AppProviderState {
  @override
  void _mergeImportedLesson(
    Lesson lesson,
    YamlParseResult parsed,
    Map<String, List<Sentence>>? sentenceIndex, {
    required bool edits,
  }) {
    final lessonSentenceIds = lesson.vocabularies
        .expand((vocab) => vocab.sentenceIds)
        .toSet();
    final oldSentences = _sentences
        .where(
          (sentence) =>
              sentence.lessonId == lesson.id ||
              lessonSentenceIds.contains(sentence.id),
        )
        .toList();
    final sentencesByContent = <String, List<Sentence>>{};
    for (final sentence in oldSentences) {
      sentencesByContent
          .putIfAbsent(_sentenceSignature(sentence), () => [])
          .add(sentence);
    }

    final importedSentenceIds = <String, String>{};
    final importedSentenceBySignature = <String, String>{};
    // Sentences this import put in the pool, to take out again if no word
    // ends up listing them (see [_mergeFileWord]).
    final addedSentences = <Sentence>[];
    for (final sentence in parsed.sentences) {
      final signature = _sentenceSignature(sentence);
      final previousImport = importedSentenceBySignature[signature];
      if (previousImport != null) {
        final canonical = _upsertSentence(
          sentence,
          language: lesson.languageKey,
          bySignature: sentenceIndex,
        );
        importedSentenceIds[sentence.id] = canonical.id;
        continue;
      }
      final matches = sentencesByContent[signature];
      final existingSentence = matches == null || matches.isEmpty
          ? null
          : matches.removeAt(0);
      if (existingSentence == null) {
        sentence.lessonId = lesson.id;
        final canonical = _upsertSentence(
          sentence,
          language: lesson.languageKey,
          bySignature: sentenceIndex,
        );
        importedSentenceIds[sentence.id] = canonical.id;
        if (identical(canonical, sentence)) addedSentences.add(sentence);
      } else {
        existingSentence
          ..targetText = sentence.targetText
          ..translationText = sentence.translationText
          ..audioUrl = existingSentence.audioUrl?.trim().isNotEmpty == true
              ? existingSentence.audioUrl
              : sentence.audioUrl
          ..ttsText = sentence.ttsText?.trim().isNotEmpty == true
              ? sentence.ttsText
              : existingSentence.ttsText
          ..notes = sentence.notes.trim().isNotEmpty
              ? sentence.notes
              : existingSentence.notes
          ..lessonId = lesson.id;
        importedSentenceIds[sentence.id] = _upsertSentence(
          existingSentence,
          language: lesson.languageKey,
          bySignature: sentenceIndex,
        ).id;
      }
      importedSentenceBySignature[signature] =
          importedSentenceIds[sentence.id]!;
    }
    importedSentenceIds.updateAll((_, id) => _followMerges(id));

    final vocabById = <String, List<VocabItem>>{};
    final vocabByMeaning = <String, List<VocabItem>>{};
    for (final vocab in lesson.vocabularies) {
      _addVocabToIndexes(vocab, vocabById, vocabByMeaning);
    }
    for (final vocab
        in _lessons
            .where((candidate) => candidate.id != lesson.id)
            .expand((candidate) => candidate.vocabularies)) {
      _addVocabToIndexes(vocab, vocabById, vocabByMeaning);
    }
    // The saved word each entry is when its id and its meaning no longer
    // say so: a word edited in the app, or an entry corrected in the file.
    final fileMatches = LessonWordMatch.match(
      parsed.lesson.vocabularies,
      lesson.vocabularies,
      edits: edits,
    );
    final sentenceById = {
      for (final sentence in _sentences) sentence.id: sentence,
    };
    final matchedLessonVocabularies = <VocabItem>{};
    final newVocabularies = <VocabItem>[];
    for (final importedVocab in parsed.lesson.vocabularies) {
      _redirectSentences(importedVocab, importedSentenceIds);

      var previousVocab = _findExistingVocabInIndexes(
        importedVocab,
        vocabById,
        vocabByMeaning,
        matchedLessonVocabularies,
      );
      var lessonMatch =
          previousVocab != null && lesson.vocabularies.contains(previousVocab)
          ? previousVocab
          : null;
      var editedInFile = false;
      final fileMatch = fileMatches[importedVocab];
      if (lessonMatch == null &&
          fileMatch != null &&
          (fileMatch.kind == WordMatchKind.source ||
              fileMatch.kind == WordMatchKind.edited) &&
          !matchedLessonVocabularies.contains(fileMatch.word)) {
        lessonMatch = previousVocab = fileMatch.word;
        editedInFile = fileMatch.kind == WordMatchKind.edited;
      }
      if (lessonMatch == null) {
        if (previousVocab != null) {
          _takeMergedId(importedVocab, previousVocab);
          _reuseProgress(importedVocab, previousVocab, lessonId: lesson.id);
        }
        newVocabularies.add(importedVocab);
        _addVocabToIndexes(importedVocab, vocabById, vocabByMeaning);
        continue;
      }

      matchedLessonVocabularies.add(lessonMatch);
      _removeVocabFromIndexes(lessonMatch, vocabById, vocabByMeaning);
      // An id made from the word and its translation that is still the
      // saved word's says the entry reads as it did when it was imported,
      // even if sharing progress with another lesson marked it explicit.
      final unchangedInFile =
          !editedInFile &&
          !importedVocab.idIsExplicit &&
          importedVocab.id == lessonMatch.id;
      lessonMatch
        ..id = lessonMatch.idIsExplicit ? lessonMatch.id : importedVocab.id
        ..idIsExplicit = lessonMatch.idIsExplicit || importedVocab.idIsExplicit;
      _mergeFileWord(
        lessonMatch,
        importedVocab,
        sentenceById,
        unchangedInFile: unchangedInFile,
      );
      lessonMatch.shared
        ..mergeImport(
          SharedVocab.audioField,
          importedVocab.audioUrl,
          lessonId: lesson.id,
        )
        ..mergeImport(
          SharedVocab.notesField,
          importedVocab.notes,
          lessonId: lesson.id,
        )
        ..mergeImport(
          SharedVocab.disambiguationField,
          importedVocab.disambiguation,
          lessonId: lesson.id,
        )
        ..mergeImport(
          SharedVocab.ttsField,
          importedVocab.ttsText,
          lessonId: lesson.id,
        )
        ..addImportedCards(importedVocab.shared);
      _addVocabToIndexes(lessonMatch, vocabById, vocabByMeaning);
      if (previousVocab != null && !identical(previousVocab, lessonMatch)) {
        _reuseProgress(lessonMatch, previousVocab, lessonId: lesson.id);
      }
    }
    lesson.vocabularies = [...lesson.vocabularies, ...newVocabularies];
    _dropUnusedSentences(addedSentences, lesson, sentenceIndex);
  }

  /// Brings [word], a saved word, up to date with [file], the entry of its
  /// lesson file, taking from the file only what changed there since the
  /// file was last imported ([VocabItem.source]). What was edited in the
  /// app stays, and so does the app's edit when both changed.
  ///
  /// A word saved before the file's values were kept has nothing to compare
  /// with. Its word and translation stay when [unchangedInFile] says the
  /// entry still reads as it did; otherwise they follow the file, as they
  /// used to. Its examples are kept, and the file's are added to them.
  void _mergeFileWord(
    VocabItem word,
    VocabItem file,
    Map<String, Sentence> sentenceById, {
    required bool unchangedInFile,
  }) {
    final base = word.source;
    String merged(String? was, String theirs, String ours) {
      if (was == null) return unchangedInFile ? ours : theirs;
      if (theirs == was) return ours;
      return ours == was ? theirs : ours;
    }

    word
      ..targetWord = merged(base?.targetWord, file.targetWord, word.targetWord)
      ..translation = merged(
        base?.translation,
        file.translation,
        word.translation,
      );
    // A reading or form has no "as edited" to fall back on: a word saved
    // before these were kept had none, so what the file says now is new.
    String form(String was, String theirs, String ours) =>
        theirs == was || ours != was ? ours : theirs;
    word
      ..reading = form(base?.reading ?? '', file.reading, word.reading)
      ..simplified = form(
        base?.simplified ?? '',
        file.simplified,
        word.simplified,
      )
      ..traditional = form(
        base?.traditional ?? '',
        file.traditional,
        word.traditional,
      )
      ..hanja = form(base?.hanja ?? '', file.hanja, word.hanja)
      ..kanji = form(base?.kanji ?? '', file.kanji, word.kanji)
      ..variants = form(base?.variants ?? '', file.variants, word.variants)
      ..onyomi = form(base?.onyomi ?? '', file.onyomi, word.onyomi)
      ..kunyomi = form(base?.kunyomi ?? '', file.kunyomi, word.kunyomi)
      ..pinyin = form(base?.pinyin ?? '', file.pinyin, word.pinyin)
      ..jyutping = form(base?.jyutping ?? '', file.jyutping, word.jyutping)
      ..zhuyin = form(base?.zhuyin ?? '', file.zhuyin, word.zhuyin);
    if (base == null || !_sameNames(base.sectionPath, file.sectionPath)) {
      word
        ..pos = file.pos
        ..sectionPath = file.sectionPath;
    }
    // Whether it is a character goes with its section in the file (#211).
    word.isCharacter = file.isCharacter;

    String? keyOf(VocabItem owner, String id) {
      final sentence = sentenceById[id];
      return sentence == null ? null : owner.exampleKey(sentence);
    }

    final fileKeys = {for (final id in file.sentenceIds) id: keyOf(file, id)};
    final was = base?.examples.toSet();
    final wasPlain = was?.map(Sentence.stripEmphasis).toSet();
    final now = fileKeys.values.whereType<String>().toSet();
    if (was == null || !(was.length == now.length && was.containsAll(now))) {
      final ids = [...word.sentenceIds];
      final emphasis = {...word.sentenceEmphasis};
      if (was != null) {
        // Gone from the file, and still as the file had it here.
        ids.removeWhere((id) {
          final key = keyOf(word, id);
          final gone =
              key != null &&
              was.contains(key) &&
              !now.contains(key) &&
              !file.sentenceIds.contains(id);
          if (gone) emphasis.remove(id);
          return gone;
        });
      }
      for (final id in file.sentenceIds) {
        final key = fileKeys[id];
        final isNew = was == null || key == null || !was.contains(key);
        if (!isNew) continue;
        final mark = file.sentenceEmphasis[id];
        if (!ids.contains(id)) {
          // An example the file had before, marked another way, that the word
          // no longer has: it was removed in the app, and stays so.
          if (key != null &&
              (wasPlain?.contains(Sentence.stripEmphasis(key)) ?? false)) {
            continue;
          }
          ids.add(id);
          if (mark != null) emphasis[id] = mark;
        } else if (was != null &&
            mark != null &&
            was.contains(keyOf(word, id))) {
          // The same sentence, marked another way in the file.
          emphasis[id] = mark;
        }
      }
      word
        ..sentenceIds = ids
        ..sentenceEmphasis = emphasis;
    }
    // Vocabulary added to a lesson by hand is not what its file says.
    if (file.source != null) word.source = file.source;
  }

  /// Takes [added] sentences out of the pool again when no word lists them:
  /// examples the file still has of a word whose examples were edited in the
  /// app, which would otherwise pile up in the pool at every import.
  void _dropUnusedSentences(
    List<Sentence> added,
    Lesson lesson,
    Map<String, List<Sentence>>? sentenceIndex,
  ) {
    if (added.isEmpty) return;
    final listed = {
      for (final vocab in lesson.vocabularies) ...vocab.sentenceIds,
    };
    final unused = added
        .where((sentence) => !listed.contains(_followMerges(sentence.id)))
        .toList();
    if (unused.isEmpty) return;
    final listedAnywhere = {
      for (final vocab in _lessons.expand((lesson) => lesson.vocabularies))
        ...vocab.sentenceIds,
    };
    for (final sentence in unused) {
      if (listedAnywhere.contains(sentence.id)) continue;
      // Merged into another sentence since: that one is not this import's.
      if (!_sentences.any((other) => identical(other, sentence))) continue;
      _sentences.removeWhere((other) => identical(other, sentence));
      _importSentenceSet?.remove(sentence);
      final sameText = sentenceIndex?[_sentenceSignature(sentence)];
      sameText?.removeWhere((other) => identical(other, sentence));
      if (sameText != null && sameText.isEmpty) {
        sentenceIndex!.remove(_sentenceSignature(sentence));
      }
    }
  }

  @override
  VocabItem? _findExistingVocab(
    VocabItem imported,
    Iterable<VocabItem> candidates,
  ) {
    final vocabularies = candidates.toList();
    final matchingId = vocabularies
        .where((vocab) => vocab.id == imported.id)
        .toList();
    if (matchingId.length == 1) return matchingId.single;
    if (matchingId.isNotEmpty) {
      for (final vocab in matchingId) {
        if (_sameSectionPath(vocab, imported)) return vocab;
      }
      return matchingId.first;
    }
    final merged = vocabularies
        .where((vocab) => vocab.mergedFromIds.contains(imported.id))
        .firstOrNull;
    if (merged != null) return merged;
    if (imported.idIsExplicit) return null;

    for (final vocab in vocabularies) {
      if (_sameVocabMeaning(vocab, imported)) return vocab;
    }
    return null;
  }

  @override
  void _reuseExistingVocabProgress(List<VocabItem> imported, String lessonId) {
    _reuseVocabProgressFromIndex(imported, _newVocabProgressIndex(), lessonId);
  }

  /// The saved words that [words], words to import, are linked to by the
  /// import, by the id of the word to import: the same `id` (or one merged
  /// into a saved word), or without an `id` the same word and meaning, as
  /// [_reuseVocabProgressFromIndex] finds them. Once imported, each shares
  /// the saved word's progress and cards. For the import screen's Words
  /// tab, which marks the others as new.
  Map<String, VocabItem> savedWordsAmong(Iterable<VocabItem> words) {
    final index = _newVocabProgressIndex();
    return {
      for (final vocab in words)
        vocab.id:
            ?(index[_progressIdentity(vocab)] ??
            (vocab.idIsExplicit
                ? null
                : index['text:${_vocabMeaningIdentity(vocab)}'])),
    };
  }

  @override
  Map<String, VocabItem> _newVocabProgressIndex() {
    final index = <String, VocabItem>{};
    for (final vocab in _lessons.expand((lesson) => lesson.vocabularies)) {
      index.putIfAbsent(_progressIdentity(vocab), () => vocab);
      for (final id in vocab.mergedFromIds) {
        index.putIfAbsent('id:$id', () => vocab);
      }
      index.putIfAbsent('text:${_vocabMeaningIdentity(vocab)}', () => vocab);
    }
    return index;
  }

  @override
  void _reuseVocabProgressFromIndex(
    List<VocabItem> imported,
    Map<String, VocabItem> index,
    String lessonId,
  ) {
    for (final vocab in imported) {
      final previous =
          index[_progressIdentity(vocab)] ??
          (vocab.idIsExplicit
              ? null
              : index['text:${_vocabMeaningIdentity(vocab)}']);
      if (previous != null) {
        _takeMergedId(vocab, previous);
        _reuseProgress(vocab, previous, lessonId: lessonId);
      }
      index.putIfAbsent(_progressIdentity(vocab), () => vocab);
      index.putIfAbsent('text:${_vocabMeaningIdentity(vocab)}', () => vocab);
    }
  }

  @override
  void _linkSharedVocabProgress() {
    final canonical = <String, VocabItem>{};
    for (final vocab in _lessons.expand((lesson) => lesson.vocabularies)) {
      final shared = canonical[vocab.id];
      if (shared == null) {
        canonical[vocab.id] = vocab;
      } else if (!identical(shared, vocab)) {
        _reuseProgress(vocab, shared);
      }
    }
  }
}

bool _sameNames(List<String> first, List<String> second) {
  if (first.length != second.length) return false;
  for (var index = 0; index < first.length; index++) {
    if (first[index] != second[index]) return false;
  }
  return true;
}

VocabItem? _findExistingVocabInIndexes(
  VocabItem imported,
  Map<String, List<VocabItem>> byId,
  Map<String, List<VocabItem>> byMeaning,
  Set<VocabItem> matchedLessonVocabularies,
) {
  List<VocabItem> unmatched(List<VocabItem>? values) =>
      values
          ?.where((vocab) => !matchedLessonVocabularies.contains(vocab))
          .toList() ??
      const [];

  final matchingId = unmatched(byId[imported.id]);
  if (matchingId.length == 1) return matchingId.single;
  if (matchingId.isNotEmpty) {
    for (final vocab in matchingId) {
      if (_sameSectionPath(vocab, imported)) return vocab;
    }
    return matchingId.first;
  }
  if (imported.idIsExplicit) return null;

  final exactMeaning = unmatched(byMeaning[_vocabMeaningIdentity(imported)]);
  if (exactMeaning.isNotEmpty) return exactMeaning.first;

  return null;
}

void _addVocabToIndexes(
  VocabItem vocab,
  Map<String, List<VocabItem>> byId,
  Map<String, List<VocabItem>> byMeaning,
) {
  byId.putIfAbsent(vocab.id, () => []).add(vocab);
  // Found by the ids it had before a merge too, as its file still has them.
  for (final id in vocab.mergedFromIds) {
    byId.putIfAbsent(id, () => []).add(vocab);
  }
  byMeaning.putIfAbsent(_vocabMeaningIdentity(vocab), () => []).add(vocab);
}

void _removeVocabFromIndexes(
  VocabItem vocab,
  Map<String, List<VocabItem>> byId,
  Map<String, List<VocabItem>> byMeaning,
) {
  for (final id in {vocab.id, ...vocab.mergedFromIds}) {
    final idMatches = byId[id];
    if (idMatches == null) continue;
    idMatches.removeWhere((candidate) => identical(candidate, vocab));
    if (idMatches.isEmpty) byId.remove(id);
  }

  final meaningIdentity = _vocabMeaningIdentity(vocab);
  final meaningMatches = byMeaning[meaningIdentity]!;
  meaningMatches.removeWhere((candidate) => identical(candidate, vocab));
  if (meaningMatches.isEmpty) byMeaning.remove(meaningIdentity);
}

bool _sameSectionPath(VocabItem first, VocabItem second) {
  final firstPath = first.effectiveSectionPath;
  final secondPath = second.effectiveSectionPath;
  if (firstPath.length != secondPath.length) return false;
  for (var index = 0; index < firstPath.length; index++) {
    if (firstPath[index].toLowerCase() != secondPath[index].toLowerCase()) {
      return false;
    }
  }
  return true;
}

bool _sameVocabMeaning(VocabItem first, VocabItem second) =>
    _vocabMeaningIdentity(first) == _vocabMeaningIdentity(second);

String _vocabMeaningIdentity(VocabItem vocab) {
  // Each lesson an import merges indexes every saved word by this, so it is
  // kept per word until its word or translation changes (#345).
  final targetWord = vocab.targetWord;
  final translation = vocab.translation;
  final isCharacter = vocab.isCharacter;
  final kept = _meaningIdentities[vocab];
  if (kept != null &&
      identical(kept.targetWord, targetWord) &&
      identical(kept.translation, translation) &&
      kept.isCharacter == isCharacter) {
    return kept.identity;
  }
  // A character is never the word written the same way (#211).
  final identity =
      '${isCharacter ? '${LanguageSupport.characterSection}\u0000' : ''}'
      '${_normalizeVocabWord(targetWord)}\u0000'
      '${_normalizeVocabWord(translation)}';
  _meaningIdentities[vocab] = (
    targetWord: targetWord,
    translation: translation,
    isCharacter: isCharacter,
    identity: identity,
  );
  return identity;
}

/// [_vocabMeaningIdentity] of each word, with the word and translation it
/// was made from.
final _meaningIdentities =
    Expando<
      ({
        String targetWord,
        String translation,
        bool isCharacter,
        String identity,
      })
    >();

String _normalizeVocabWord(String word) =>
    word.trim().toLowerCase().replaceAll(_whitespace, ' ');

final _whitespace = RegExp(r'\s+');

String _progressIdentity(VocabItem vocab) =>
    vocab.idIsExplicit ? 'id:${vocab.id}' : _vocabMeaningIdentity(vocab);

/// Gives [imported] the id of [saved], the word it was merged into before,
/// when [saved] was found by the id [imported] had then: it stays merged.
void _takeMergedId(VocabItem imported, VocabItem saved) {
  if (imported.id == saved.id || !saved.mergedFromIds.contains(imported.id)) {
    return;
  }
  imported.mergedFromIds.add(imported.id);
  imported
    ..id = saved.id
    ..idIsExplicit = true;
}

void _reuseProgress(VocabItem target, VocabItem source, {String? lessonId}) {
  if (!identical(target.shared, source.shared)) {
    for (final field in SharedVocab.detailFields) {
      source.shared.mergeImport(
        field,
        target.shared.valueOf(field),
        lessonId: lessonId,
      );
    }
    source.shared.addImportedCards(target.shared);
  }
  target
    ..id =
        target.idIsExplicit ||
            (target.id.startsWith('auto-') && !source.idIsExplicit)
        ? target.id
        : source.id
    ..idIsExplicit = target.idIsExplicit || source.idIsExplicit
    ..shared = source.shared;
}

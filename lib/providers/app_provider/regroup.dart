part of '../app_provider.dart';

/// *Regroup words*: rebuilding the lessons of a folder by how ready their
/// words are to learn ([LessonRegroup]).
mixin _RegroupArea on _AppProviderState {
  /// The lessons of the language shown directly in [folderPath], in the
  /// order the list shows them.
  List<Lesson> _lessonsInFolder(List<String> folderPath) {
    final language = activeLanguage;
    return [
      for (final lesson in _orderedLessons())
        if (isSameHierarchyPath(lesson.folderPath, folderPath) &&
            (language == null || lesson.languageKey == language))
          lesson,
    ];
  }

  /// Whether [folderPath] can be regrouped ([regroupPlan]): it holds
  /// lessons of the language shown, with words, in a language with pieces.
  bool canRegroup(List<String> folderPath) {
    final lessons = _lessonsInFolder(folderPath);
    return lessons.isNotEmpty &&
        LanguageSupport.of(lessons.first.targetLanguage).hasKnownPieces &&
        lessons.any((lesson) => lesson.vocabularies.isNotEmpty);
  }

  /// The lessons regrouping [folderPath] would make, or null when it can't
  /// be regrouped: it holds no lesson of the language shown with words, or
  /// the language has no pieces to know (`LanguageSupport.hasKnownPieces`).
  List<RegroupLesson>? regroupPlan(List<String> folderPath) {
    final lessons = _lessonsInFolder(folderPath);
    if (lessons.isEmpty) return null;
    final language = lessons.first.languageKey;
    final support = LanguageSupport.of(lessons.first.targetLanguage);
    if (!support.hasKnownPieces) return null;
    final words = [for (final lesson in lessons) ...lesson.vocabularies];
    if (words.isEmpty) return null;
    return LessonRegroup.plan(
      words,
      piecesOf: (word) => support.knownPieces([
        word.targetWord,
        word.simplified,
        word.traditional,
      ]),
      known: _knownPiecesOf(language),
      isReviewed: (word) =>
          word.cardTargetToNative.status != SrsStatus.isNew ||
          word.cardNativeToTarget.status != SrsStatus.isNew,
      piecesName: support.knownPiecesName,
    );
  }

  /// What the pieces the regroup of [folderPath] sorts by are called
  /// (`characters`; `LanguageSupport.knownPiecesName`).
  String regroupPiecesName(List<String> folderPath) {
    final lessons = _lessonsInFolder(folderPath);
    return LanguageSupport.of(lessons.firstOrNull?.targetLanguage)
        .knownPiecesName;
  }

  /// How many lessons [regroupFolder] replaces in [folderPath].
  int lessonsInFolderCount(List<String> folderPath) =>
      _lessonsInFolder(folderPath).length;

  /// The lessons directly in [folderPath] with text of their own, which
  /// [regroupFolder] does not keep.
  List<Lesson> lessonsWithTextIn(List<String> folderPath) => [
    for (final lesson in _lessonsInFolder(folderPath))
      if (lesson.markdownContent.trim().isNotEmpty) lesson,
  ];

  /// Replaces the lessons directly in [folderPath] with the lessons of
  /// [regroupPlan], in their place in the list. The words keep their
  /// progress, which is theirs, not their lessons'; their sentences, and
  /// the values their lessons gave them ([SharedVocab.moveLessonOwner]),
  /// move with them; new cards go on from the first new lesson with new
  /// cards when they went on from one of the old ones (#225). The old
  /// lessons' text and AI chats are not moved: their chats stay saved, as
  /// for a deleted lesson. Returns the new lessons, or none when the folder
  /// can't be regrouped.
  Future<List<Lesson>> regroupFolder(List<String> folderPath) async {
    final plan = regroupPlan(folderPath);
    if (plan == null) return const [];
    final old = _lessonsInFolder(folderPath);
    final oldIds = {for (final lesson in old) lesson.id};
    final template = old.first;
    final fileFolders = {for (final lesson in old) lesson.fileFolder};
    final created = [
      for (final part in plan)
        Lesson(
          title: part.name,
          unitTitle: folderPath.isEmpty ? null : joinHierarchyPath(folderPath),
          targetLanguage: template.targetLanguage,
          meaningLanguage: template.meaningLanguage,
          vocabularies: [...part.words],
          // The files the words came from, so that importing them again
          // finds the folder even after it is moved.
          fileFolder: fileFolders.length == 1 ? fileFolders.single : null,
          regroup: part.tier.key,
        ),
    ];

    final oldLessonsOfWord = <String, List<String>>{};
    for (final lesson in old) {
      for (final word in lesson.vocabularies) {
        oldLessonsOfWord.putIfAbsent(word.id, () => []).add(lesson.id);
      }
    }
    final lessonOfSentence = <String, String>{};
    for (final lesson in created) {
      for (final word in lesson.vocabularies) {
        for (final from in oldLessonsOfWord[word.id] ?? const <String>[]) {
          word.shared.moveLessonOwner(from, lesson.id);
        }
        for (final id in word.sentenceIds) {
          lessonOfSentence.putIfAbsent(id, () => lesson.id);
        }
      }
    }
    for (final sentence in _sentences) {
      if (oldIds.contains(sentence.lessonId)) {
        sentence.lessonId = lessonOfSentence[sentence.id] ?? created.first.id;
      }
    }

    final at = _lessons.indexWhere((lesson) => oldIds.contains(lesson.id));
    _lessons
      ..removeWhere((lesson) => oldIds.contains(lesson.id))
      ..insertAll(at, created);
    final ranks = [
      for (final id in oldIds) ?_lessonHierarchyOrder['lesson:$id'],
    ];
    final firstRank = ranks.isEmpty ? null : ranks.reduce(min);
    _lessonHierarchyOrder = {
      for (final entry in _lessonHierarchyOrder.entries)
        if (!oldIds.any((id) => entry.key == 'lesson:$id'))
          entry.key: entry.value,
      if (firstRank != null)
        for (final (index, lesson) in created.indexed)
          'lesson:${lesson.id}': firstRank + index,
    };
    if (_selectedLessonId != null && oldIds.contains(_selectedLessonId)) {
      _selectedLessonId = created.first.id;
    }
    final language = template.languageKey;
    if (oldIds.contains(_newCardLessons[language]?.lessonId)) {
      final next = created.firstWhere(
        (lesson) => lesson.newCardsCount > 0,
        orElse: () => created.first,
      );
      // Now, not the old lesson's time: of two devices, the later record
      // wins, and one that still names an old lesson names one that's gone.
      _newCardLessons = {
        ..._newCardLessons,
        language: NewCardLesson(next.id, DateTime.now()),
      };
    }
    await StorageService.saveLessonHierarchyOrder(_lessonHierarchyOrder);
    await StorageService.saveNewCardLessons(_newCardLessons);
    await saveState();
    return created;
  }
}

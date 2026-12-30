part of '../app_provider.dart';

/// *Regroup words*: rebuilding the lessons of a folder by how ready their
/// words are to learn ([LessonRegroup]), in any language.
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
  /// lessons of the language shown, with a word that has pieces to know
  /// (`LanguageSupport.knownPieces`) or a new word in a sentence its review
  /// cards have shown (#584): otherwise, as in a folder of Korean words
  /// without Hanja, a regroup would only split reviewed words from new ones.
  bool canRegroup(List<String> folderPath) {
    final lessons = _lessonsInFolder(folderPath);
    if (lessons.isEmpty) return false;
    return _havePieces(lessons) ||
        lessons
            .expand((lesson) => lesson.vocabularies)
            .any(_inSeenSentencesOf(lessons.first.languageKey));
  }

  /// Whether a word of [lessons], all of one language, has pieces to know.
  bool _havePieces(List<Lesson> lessons) {
    final support = LanguageSupport.of(lessons.firstOrNull?.targetLanguage);
    return support.hasKnownPieces &&
        lessons.any(
          (lesson) => lesson.vocabularies.any(
            (word) => _piecesOf(word, support).isNotEmpty,
          ),
        );
  }

  /// The lessons regrouping [folderPath] would make, or null when it can't
  /// be regrouped ([canRegroup]).
  List<RegroupLesson>? regroupPlan(List<String> folderPath) {
    if (!canRegroup(folderPath)) return null;
    final lessons = _lessonsInFolder(folderPath);
    final language = lessons.first.languageKey;
    final support = LanguageSupport.of(lessons.first.targetLanguage);
    return LessonRegroup.plan(
      [for (final lesson in lessons) ...lesson.vocabularies],
      piecesOf: (word) => _piecesOf(word, support),
      known: _knownPiecesOf(language),
      sentencePiecesOf: (word) => _sentencePiecesOf(word, support),
      isReviewed: (word) => word.isReviewed,
      isInSeenSentence: _inSeenSentencesOf(language),
      useOf: _useOf(language),
      piecesName: support.someWordsLackPieces
          ? null
          : regroupPiecesName(folderPath),
    );
  }

  /// What the pieces the regroup of [folderPath] sorts by are called
  /// (`characters`; `LanguageSupport.knownPiecesName`), or null when none
  /// of its words has any.
  String? regroupPiecesName(List<String> folderPath) {
    final lessons = _lessonsInFolder(folderPath);
    return _havePieces(lessons)
        ? LanguageSupport.of(lessons.first.targetLanguage).knownPiecesName
        : null;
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
    final before = (
      lessons: [
        for (final lesson in old)
          (
            json: lesson.toJsonWithWords(const []),
            markdown: lesson.markdownContent,
            words: [for (final word in lesson.vocabularies) word.id],
          ),
      ],
      sentences: {
        for (final sentence in _sentences)
          if (oldIds.contains(sentence.lessonId))
            sentence.id: sentence.lessonId!,
      },
      order: {
        for (final id in oldIds)
          'lesson:$id': ?_lessonHierarchyOrder['lesson:$id'],
      },
      newCardLesson: _newCardLessons[template.languageKey],
    );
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
    _lastRegroup = RegroupUndo._(
      folder: folderPath.last,
      language: language,
      at: DateTime.now(),
      created: [for (final lesson in created) lesson.id],
      lessons: before.lessons,
      sentences: before.sentences,
      order: before.order,
      newCardLesson: before.newCardLesson,
    );
    await StorageService.saveLessonHierarchyOrder(_lessonHierarchyOrder);
    await StorageService.saveNewCardLessons(_newCardLessons);
    await saveState();
    return created;
  }

  /// The newest regroup of the language shown, while it can still be
  /// undone ([undoRegroup]): its lessons are all there, with the words the
  /// folder had, and no other regrouped lesson (*Added*, by an import) was
  /// made beside them. Kept until the app closes, and only the newest one.
  RegroupUndo? get lastRegroup {
    final undo = _lastRegroup;
    if (undo == null || undo.language != activeLanguage) return null;
    return _regroupedLessons(undo) == null ? null : undo;
  }

  /// [undo]'s lessons as they are now, or null when it can't be undone.
  List<Lesson>? _regroupedLessons(RegroupUndo undo) {
    final byId = {for (final lesson in _lessons) lesson.id: lesson};
    final created = [for (final id in undo.created) ?byId[id]];
    if (created.length != undo.created.length) return null;
    final now = [
      for (final lesson in created)
        for (final word in lesson.vocabularies) word.id,
    ];
    final before = {for (final lesson in undo.lessons) ...lesson.words};
    if (now.length != before.length || !before.containsAll(now)) return null;
    final folder = created.first.folderPath;
    final createdIds = undo.created.toSet();
    final others = _lessons.any(
      (lesson) =>
          lesson.regroup != null &&
          !createdIds.contains(lesson.id) &&
          lesson.languageKey == undo.language &&
          isSameHierarchyPath(lesson.folderPath, folder),
    );
    return others ? null : created;
  }

  /// Puts back the lessons [lastRegroup] replaced, with the words as they
  /// are now (their progress since included), their text, their place in
  /// the list, their sentences, the details they gave their words and
  /// where new cards went on from. Returns false when there is nothing to
  /// undo. Only once: the regroup is then forgotten.
  Future<bool> undoRegroup() async {
    final undo = lastRegroup;
    if (undo == null) return false;
    final created = _regroupedLessons(undo)!;
    final createdIds = undo.created.toSet();
    final current = {
      for (final lesson in created)
        for (final word in lesson.vocabularies) word.id: word,
    };
    final placed = <String>{};
    final restored = [
      for (final before in undo.lessons)
        Lesson.fromJson(before.json)
          ..markdownContent = before.markdown
          ..vocabularies = [
            for (final id in before.words)
              if (placed.add(id))
                current[id]!
              else
                // A word in two of the old lessons: an entry of its own in
                // each, sharing its details and progress.
                VocabItem.fromJson(current[id]!.toJson())
                  ..shared = current[id]!.shared,
          ],
    ];
    final newLessonOf = <String, String>{
      for (final lesson in created)
        for (final word in lesson.vocabularies) word.id: lesson.id,
    };
    for (final lesson in restored) {
      for (final word in lesson.vocabularies) {
        final from = newLessonOf[word.id];
        if (from != null) word.shared.moveLessonOwner(from, lesson.id);
      }
    }
    final lessonOfSentence = <String, String>{};
    for (final lesson in restored) {
      for (final word in lesson.vocabularies) {
        for (final id in word.sentenceIds) {
          lessonOfSentence.putIfAbsent(id, () => lesson.id);
        }
      }
    }
    for (final sentence in _sentences) {
      if (createdIds.contains(sentence.lessonId)) {
        sentence.lessonId =
            undo.sentences[sentence.id] ??
            lessonOfSentence[sentence.id] ??
            restored.first.id;
      }
    }
    final at = _lessons.indexWhere((lesson) => createdIds.contains(lesson.id));
    _lessons
      ..removeWhere((lesson) => createdIds.contains(lesson.id))
      ..insertAll(at, restored);
    _lessonHierarchyOrder = {
      for (final entry in _lessonHierarchyOrder.entries)
        if (!createdIds.any((id) => entry.key == 'lesson:$id'))
          entry.key: entry.value,
      ...undo.order,
    };
    if (_selectedLessonId != null && createdIds.contains(_selectedLessonId)) {
      _selectedLessonId = restored.first.id;
    }
    if (createdIds.contains(_newCardLessons[undo.language]?.lessonId)) {
      final before = undo.newCardLesson;
      _newCardLessons = {
        ..._newCardLessons,
        undo.language: NewCardLesson(
          before?.lessonId ?? restored.first.id,
          // Now: of two devices, the later record wins.
          DateTime.now(),
        ),
      };
    }
    _lastRegroup = null;
    await StorageService.saveLessonHierarchyOrder(_lessonHierarchyOrder);
    await StorageService.saveNewCardLessons(_newCardLessons);
    await saveState();
    return true;
  }
}

/// What [AppProvider.undoRegroup] needs to put a folder back as it was
/// before its newest regroup: the old lessons, without their words' data
/// (the words are taken as they are when undone), their sentences, their
/// places in the list and where new cards went on from. Per device, kept
/// in memory only.
class RegroupUndo {
  /// The name of the folder regrouped, and its language (`Lesson.languageKey`).
  final String folder;
  final String language;

  /// When it was regrouped: Undo on the lesson list takes back the newest
  /// of this, a review left and a merge.
  final DateTime at;

  /// The ids of the lessons the regroup made.
  final List<String> created;

  /// Each old lesson: its saved form without words, its text, and its
  /// words' ids in order.
  final List<({Map<String, dynamic> json, String markdown, List<String> words})>
  lessons;

  /// The old lesson of each sentence that had one.
  final Map<String, String> sentences;

  /// The old lessons' places in the list (`lesson:<id>` ranks).
  final Map<String, int> order;

  /// Where new cards of the language went on from before.
  final NewCardLesson? newCardLesson;

  const RegroupUndo._({
    required this.folder,
    required this.language,
    required this.at,
    required this.created,
    required this.lessons,
    required this.sentences,
    required this.order,
    required this.newCardLesson,
  });
}

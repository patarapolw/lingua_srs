part of '../app_provider.dart';

/// Deleting, moving and renaming lessons and folders; saving the hierarchy.
mixin _LessonsArea on _AppProviderState {
  /// Deletes the lesson [lessonId]. Its sentences and AI chats stay unless
  /// [removeSentences] or [removeChats] says to remove those it leaves
  /// behind ([leftoversOfLessons]).
  Future<void> deleteLesson(
    String lessonId, {
    bool removeSentences = false,
    bool removeChats = false,
  }) => _deleteLessons(
    {lessonId},
    removeSentences: removeSentences,
    removeChats: removeChats,
  );

  /// Deletes the lessons the list shows in [folderPath], as [deleteLesson].
  Future<void> deleteLessonGroup(
    List<String> folderPath, {
    bool removeSentences = false,
    bool removeChats = false,
  }) async {
    final deletedIds = _lessonIdsInGroup(folderPath);
    if (deletedIds.isEmpty) return;
    await _deleteLessons(
      deletedIds,
      removeSentences: removeSentences,
      removeChats: removeChats,
    );
  }

  /// The lessons [deleteLessonGroup] deletes.
  @override
  Set<String> _lessonIdsInGroup(List<String> folderPath) =>
      // Only what the list shows: a folder can also hold lessons of another
      // language, which stay.
      activeLessons
          .where(
            (lesson) => isHierarchyPathWithin(lesson.folderPath, folderPath),
          )
          .map((lesson) => lesson.id)
          .toSet();

  Future<void> _deleteLessons(
    Set<String> deletedIds, {
    required bool removeSentences,
    required bool removeChats,
  }) async {
    final leftovers = removeSentences || removeChats
        ? _leftoversOf(deletedLessonIds: deletedIds)
        : Leftovers.none;
    _keepLanguageOfSentences(deletedIds);
    _lessons.removeWhere((lesson) => deletedIds.contains(lesson.id));
    if (_selectedLessonId != null && deletedIds.contains(_selectedLessonId)) {
      _selectedLessonId = _lessons.isNotEmpty ? _lessons.first.id : null;
    }
    await _removeLeftovers(
      leftovers,
      sentences: removeSentences,
      chats: removeChats,
    );
    await saveState();
  }

  Future<void> moveLessonToFolder(
    String lessonId,
    List<String> folderPath,
  ) async {
    final lesson = _lessons.firstWhere(
      (candidate) => candidate.id == lessonId,
      orElse: () => throw StateError('Cannot move missing lesson $lessonId.'),
    );
    if (isSameHierarchyPath(lesson.folderPath, folderPath)) return;

    lesson.moveToFolder(folderPath);
    await saveState();
  }

  Future<void> renameLesson(String lessonId, String name) async {
    final trimmedName = composeHangul(name.trim());
    if (trimmedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Must not be empty.');
    }
    if (trimmedName.contains(hierarchySeparator)) {
      throw ArgumentError.value(
        name,
        'name',
        'Must not contain "$hierarchySeparator".',
      );
    }
    final lesson = _lessons.firstWhere(
      (candidate) => candidate.id == lessonId,
      orElse: () => throw StateError('Cannot rename missing lesson $lessonId.'),
    );
    if (lesson.displayTitle == trimmedName) return;
    if (activeLessons.any(
      (other) =>
          !identical(other, lesson) &&
          isSameHierarchyPath(other.folderPath, lesson.folderPath) &&
          other.displayTitle.trim().toLowerCase() == trimmedName.toLowerCase(),
    )) {
      throw StateError(
        'A lesson named "$trimmedName" already exists in this folder.',
      );
    }

    _rename(lesson, trimmedName);
    await saveState();
  }

  Future<void> renameLessonGroup(List<String> folderPath, String name) async {
    if (folderPath.isEmpty) {
      throw ArgumentError.value(folderPath, 'folderPath', 'Must not be empty.');
    }
    final trimmedName = composeHangul(name.trim());
    if (trimmedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Must not be empty.');
    }
    if (trimmedName.contains(hierarchySeparator)) {
      throw ArgumentError.value(
        name,
        'name',
        'Must not contain "$hierarchySeparator".',
      );
    }
    if (folderPath.last == trimmedName) return;

    final renamedPath = [
      ...folderPath.take(folderPath.length - 1),
      trimmedName,
    ];
    final affectedLessons = activeLessons
        .where((lesson) => isHierarchyPathWithin(lesson.folderPath, folderPath))
        .toList();
    if (affectedLessons.isEmpty) {
      throw StateError(
        'Cannot rename missing lesson folder "${formatHierarchyPath(folderPath)}".',
      );
    }
    if (activeLessons.any(
      (lesson) =>
          !affectedLessons.contains(lesson) &&
          isHierarchyPathWithin(lesson.folderPath, renamedPath),
    )) {
      throw StateError(
        'A folder already exists at "${formatHierarchyPath(renamedPath)}".',
      );
    }

    for (final lesson in affectedLessons) {
      final suffix = lesson.folderPath.skip(folderPath.length);
      lesson.moveToFolder([...renamedPath, ...suffix]);
    }

    final oldKeyPrefix = hierarchyFolderKey(folderPath);
    final newKeyPrefix = hierarchyFolderKey(renamedPath);
    _lessonHierarchyOrder = _replaceFolderKeyPrefix(
      _lessonHierarchyOrder,
      oldKeyPrefix,
      newKeyPrefix,
    );
    _lessonFolderExpansion = _replaceFolderKeyPrefix(
      _lessonFolderExpansion,
      oldKeyPrefix,
      newKeyPrefix,
    );

    await StorageService.saveLessons(_lessons);
    await StorageService.saveLessonHierarchyOrder(_lessonHierarchyOrder);
    await StorageService.saveLessonFolderExpansion(_lessonFolderExpansion);
    notifyListeners();
  }

  Future<void> moveLessonGroup(
    List<String> folderPath,
    List<String> destinationParentPath,
  ) async {
    if (folderPath.isEmpty) {
      throw ArgumentError.value(folderPath, 'folderPath', 'Must not be empty.');
    }
    if (isHierarchyPathWithin(destinationParentPath, folderPath)) {
      throw ArgumentError(
        'A folder cannot be moved into itself or one of its descendants.',
      );
    }

    final affectedLessons = activeLessons
        .where((lesson) => isHierarchyPathWithin(lesson.folderPath, folderPath))
        .toList();
    if (affectedLessons.isEmpty) {
      throw StateError(
        'Cannot move missing lesson folder "${formatHierarchyPath(folderPath)}".',
      );
    }

    final newFolderPath = [...destinationParentPath, folderPath.last];
    if (isSameHierarchyPath(newFolderPath, folderPath)) return;

    final movesIntoExistingFolder = _lessons.any(
      (lesson) =>
          !affectedLessons.contains(lesson) &&
          isHierarchyPathWithin(lesson.folderPath, newFolderPath),
    );
    if (movesIntoExistingFolder) {
      throw StateError(
        'A folder already exists at "${formatHierarchyPath(newFolderPath)}".',
      );
    }

    for (final lesson in affectedLessons) {
      final suffix = lesson.folderPath.skip(folderPath.length);
      lesson.moveToFolder([...newFolderPath, ...suffix]);
    }

    final oldKeyPrefix = hierarchyFolderKey(folderPath);
    final newKeyPrefix = hierarchyFolderKey(newFolderPath);
    _lessonHierarchyOrder = _replaceFolderKeyPrefix(
      _lessonHierarchyOrder,
      oldKeyPrefix,
      newKeyPrefix,
      omitExact: true,
    );
    _lessonFolderExpansion = _replaceFolderKeyPrefix(
      _lessonFolderExpansion,
      oldKeyPrefix,
      newKeyPrefix,
    );

    await StorageService.saveLessons(_lessons);
    await StorageService.saveLessonHierarchyOrder(_lessonHierarchyOrder);
    await StorageService.saveLessonFolderExpansion(_lessonFolderExpansion);
    notifyListeners();
  }

  Future<void> updateLessonMarkdown(String lessonId, String markdown) async {
    final index = _lessons.indexWhere((lesson) => lesson.id == lessonId);
    if (index == -1) {
      throw StateError('Cannot update Markdown for missing lesson $lessonId.');
    }
    _lessons[index].markdownContent = markdown;
    await StorageService.saveLessons(_lessons);
    notifyListeners();
  }

  Future<void> saveLessonHierarchyOrder(List<String> siblingKeys) async {
    final updatedOrder = Map<String, int>.from(_lessonHierarchyOrder);
    for (var index = 0; index < siblingKeys.length; index++) {
      updatedOrder[siblingKeys[index]] = index;
    }
    _lessonHierarchyOrder = updatedOrder;
    // Before the write: a dropped row's list rebuilds at once, and would show
    // the old order until the write finished (#406).
    notifyListeners();
    await StorageService.saveLessonHierarchyOrder(updatedOrder);
  }

  Future<void> setLessonFolderExpanded(String folderKey, bool expanded) async {
    final updatedExpansion = Map<String, bool>.from(_lessonFolderExpansion)
      ..[folderKey] = expanded;
    _lessonFolderExpansion = updatedExpansion;
    notifyListeners();
    await StorageService.saveLessonFolderExpansion(updatedExpansion);
  }
}

Map<String, T> _replaceFolderKeyPrefix<T>(
  Map<String, T> values,
  String oldPrefix,
  String newPrefix, {
  bool omitExact = false,
}) {
  final updated = <String, T>{};
  for (final entry in values.entries) {
    if (entry.key == oldPrefix) {
      if (!omitExact) updated[newPrefix] = entry.value;
    } else if (entry.key.startsWith('$oldPrefix$hierarchySeparator')) {
      updated['$newPrefix${entry.key.substring(oldPrefix.length)}'] =
          entry.value;
    } else {
      updated[entry.key] = entry.value;
    }
  }
  return updated;
}

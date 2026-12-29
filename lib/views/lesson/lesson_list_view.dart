import 'dart:async';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/lesson.dart';
import '../../models/vocab_merge_record.dart';
import '../../providers/app_provider.dart';
import '../../services/docs_site.dart';
import '../../services/lesson/lesson_export_service.dart';
import '../../services/web_demo.dart';
import '../../widgets/lesson/delete_with_leftovers_dialog.dart';
import '../../widgets/lesson/folder_picker_dialog.dart';
import '../../widgets/lesson/lesson_clash_dialog.dart';
import '../../widgets/language_selector.dart';
import '../../widgets/lesson/lesson_hierarchy_view.dart';
import '../../widgets/lesson/regroup_dialog.dart';
import '../../widgets/review_notes_editor.dart' show isEditingText;
import '../../widgets/watch_while_shown.dart';
import '../activity_heatmap_view.dart';
import 'backup_reminder_banner.dart';
import 'web_demo_app_banner.dart';
import 'lesson_detail_view.dart';
import 'lesson_reader_view.dart';
import '../study_view.dart';
import '../settings_view.dart';
import '../vocab/vocab_merge_dialogs.dart';
import '../yaml_import_view.dart';

/// The size of a lesson, shown beside its Due and New badges.
String lessonWordsLabel(int words) => '$words ${words == 1 ? 'word' : 'words'}';

/// What Undo on the lesson list takes back: the newest of the review last
/// left ([review], reopened as it was; the label names its kind, such as
/// Recent Mistakes), the newest merge ([merge]) and the newest regroup
/// ([regroup]).
typedef LessonListUndo = ({
  String label,
  LeftReview? review,
  VocabMergeRecord? merge,
  RegroupUndo? regroup,
});

/// The newest action Undo on the lesson list can take back, or null when
/// there is none.
LessonListUndo? lessonListUndo(AppProvider provider) {
  final review = provider.leftReview;
  // All are of the language shown: another language's are its own.
  final merge = provider.lastMerge;
  final regroup = provider.lastRegroup;
  final reviewLeftAt = provider.lastReviewLeftAt;
  if (regroup != null &&
      (reviewLeftAt == null || regroup.at.isAfter(reviewLeftAt)) &&
      (merge == null || regroup.at.isAfter(merge.createdAt))) {
    return (
      label: 'Undo regroup: ${regroup.folder}',
      review: null,
      merge: null,
      regroup: regroup,
    );
  }
  if (review != null &&
      (merge == null || !merge.createdAt.isAfter(review.leftAt))) {
    return (
      label: 'Undo: back to ${review.kind}',
      review: review,
      merge: null,
      regroup: null,
    );
  }
  // A review left after the merge, even one that can no longer be reopened
  // (the app restarted, or its cards changed), was the last action, so the
  // merge is not offered.
  if (merge != null &&
      (reviewLeftAt == null || merge.createdAt.isAfter(reviewLeftAt))) {
    return (
      label: 'Undo merge: ${merge.label}',
      review: null,
      merge: merge,
      regroup: null,
    );
  }
  return null;
}

/// Takes back the newest action ([lessonListUndo]): reopens the review last
/// left, or undoes the newest merge.
Future<void> undoOnLessonList(BuildContext context) async {
  final provider = context.read<AppProvider>();
  final undo = lessonListUndo(provider);
  if (undo == null) return;
  if (undo.review case final LeftStudySession review) {
    // Leaving it again keeps it anew, as it then is.
    provider.leftReview = null;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => StudyView.reopen(review)),
    );
    return;
  }
  if (undo.regroup case final regroup?) {
    final messenger = ScaffoldMessenger.of(context);
    if (await provider.undoRegroup()) {
      messenger.showSnackBar(
        SnackBar(content: Text('Regroup of "${regroup.folder}" undone.')),
      );
    }
    return;
  }
  final merge = undo.merge;
  if (merge == null) return;
  final messenger = ScaffoldMessenger.of(context);
  final result = await provider.undoMerge(merge.id);
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        result.missing == 0
            ? 'Merge undone.'
            : 'Restored ${result.restored}; '
                  '${result.missing} entries were deleted or changed.',
      ),
    ),
  );
}

class LessonListView extends StatelessWidget {
  final VoidCallback? onToggleTheme;
  final bool isDarkMode;

  /// Whether the ⋮ menu offers Study activity. Off where the navigation has
  /// a tab for it (see AdaptiveScaffold).
  final bool showStudyActivity;

  /// Opens Study activity from the ⋮ menu. Without it, the screen is pushed
  /// over this one. AdaptiveScaffold opens it in place instead, so it turns
  /// into the rail's tab when the window widens or the device is rotated.
  final VoidCallback? onOpenStudyActivity;

  const LessonListView({
    super.key,
    this.onToggleTheme,
    this.isDarkMode = false,
    this.showStudyActivity = true,
    this.onOpenStudyActivity,
  });

  void _confirmResetLesson(BuildContext context, Lesson lesson) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Reset SRS Progress for "${lesson.displayTitle}"?'),
        content: const Text(
          'This will reset all vocabulary card repetitions, intervals, and review dates in this lesson back to New. Are you sure?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.orange.shade800,
            ),
            onPressed: () {
              context.read<AppProvider>().resetLessonSrs(lesson.id);
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Reset SRS progress for "${lesson.displayTitle}".',
                  ),
                ),
              );
            },
            child: const Text('Reset to New'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmResetLessonGroup(
    BuildContext context,
    AppProvider provider,
    List<String> folderPath,
    int lessonCount,
  ) async {
    final folderTitle = formatHierarchyPath(folderPath);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Reset SRS Progress for "$folderTitle"?'),
        content: Text(
          'This will reset all vocabulary cards in these $lessonCount lessons, including lessons in nested sections, back to New. Are you sure?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.orange.shade800,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Reset to New'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;
    try {
      await provider.resetLessonGroupSrs(folderPath);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Reset SRS progress for "$folderTitle".')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not reset SRS progress: $error')),
      );
    }
  }

  Future<void> _regroupLessonGroup(
    BuildContext context,
    AppProvider provider,
    List<String> folderPath,
  ) async {
    final plan = provider.regroupPlan(folderPath);
    if (plan == null) return;
    final confirmed = await showRegroupDialog(
      context,
      folderPath: folderPath,
      plan: plan,
      lessonCount: provider.lessonsInFolderCount(folderPath),
      lessonsWithText: provider.lessonsWithTextIn(folderPath).length,
      piecesName: provider.regroupPiecesName(folderPath),
    );
    if (!confirmed || !context.mounted) return;
    // Saving a big folder's new lessons takes a moment.
    final navigator = Navigator.of(context);
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const PopScope(
          canPop: false,
          child: AlertDialog(
            content: Row(
              children: [
                SizedBox.square(
                  dimension: 24,
                  child: CircularProgressIndicator(strokeWidth: 3),
                ),
                SizedBox(width: 16),
                Text('Regrouping...'),
              ],
            ),
          ),
        ),
      ),
    );
    final List<Lesson> created;
    try {
      created = await provider.regroupFolder(folderPath);
    } finally {
      navigator.pop();
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Regrouped "${folderPath.last}" into ${created.length} '
          '${created.length == 1 ? 'lesson' : 'lessons'}.',
        ),
        // Also in the ⋮ menu's Undo, while the app is open.
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => unawaited(undoOnLessonList(context)),
        ),
      ),
    );
  }

  static String _limitText(int? limit) =>
      limit == null ? 'no limit' : 'limit $limit';

  Future<String?> _promptForName(
    BuildContext context, {
    required String title,
    required String currentName,
  }) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(title: title, currentName: currentName),
    );
    final trimmedName = name?.trim();
    return trimmedName == null || trimmedName.isEmpty ? null : trimmedName;
  }

  Future<void> _renameLesson(
    BuildContext context,
    AppProvider provider,
    Lesson lesson,
  ) async {
    final name = await _promptForName(
      context,
      title: 'Rename lesson',
      currentName: lesson.displayTitle,
    );
    if (name == null || !context.mounted) return;
    try {
      await provider.renameLesson(lesson.id, name);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not rename lesson: $error')),
      );
    }
  }

  Future<void> _renameLessonGroup(
    BuildContext context,
    AppProvider provider,
    List<String> folderPath,
  ) async {
    final name = await _promptForName(
      context,
      title: 'Rename folder',
      currentName: folderPath.last,
    );
    if (name == null || !context.mounted) return;
    try {
      await provider.renameLessonGroup(folderPath, name);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not rename folder: $error')),
      );
    }
  }

  void _showLimitReachedDialog(BuildContext context, AppProvider provider) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Daily 24h Limit Reached'),
        content: Text(
          'In the last 24 hours you reviewed ${provider.reviewsOfSeenCardsInLast24Hours} cards (${_limitText(provider.maxReviews24h)}) '
          'and started ${provider.newCardsIntroducedLast24h} new cards (${_limitText(provider.maxNewCards24h)}). '
          'New cards refill 16 hours after a batch, and average out to the '
          'limit per day.\n\n'
          'You can adjust your limits in Settings, or cram the cards you have '
          'already seen: practice only, or update their schedules as a '
          'review would. Cram Mode ignores the review limit and never '
          'starts new cards.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              SettingsView.show(context);
            },
            child: const Text('Open Settings'),
          ),
          for (final mode in cramChoicesAfterSession(lessonCram: false))
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => StudyView(cramMode: mode)),
                );
              },
              child: Text(cramButtonLabel(mode)),
            ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteLessonGroup(
    BuildContext context,
    AppProvider provider,
    List<String> folderPath,
    int lessonCount,
  ) async {
    final label = formatHierarchyPath(folderPath);
    final choice = await showDeleteWithLeftoversDialog(
      context,
      title: 'Delete "$label" and its lessons?',
      message:
          'This will delete $lessonCount '
          '${lessonCount == 1 ? 'lesson' : 'lessons'} in this section and all '
          'vocabulary inside them. This cannot be undone.',
      confirmLabel: 'Delete section',
      owner: lessonCount == 1 ? 'this lesson' : 'these lessons',
      leftovers: provider.leftoversOfLessonGroup(folderPath),
    );
    if (choice == null || !context.mounted) return;
    await provider.deleteLessonGroup(
      folderPath,
      removeSentences: choice.removeSentences,
      removeChats: choice.removeChats,
    );
  }

  Future<void> _confirmDeleteLesson(
    BuildContext context,
    AppProvider provider,
    Lesson lesson,
  ) async {
    final count = lesson.vocabularies.length;
    final choice = await showDeleteWithLeftoversDialog(
      context,
      title: 'Delete "${lesson.displayTitle}"?',
      message:
          'This will delete the lesson and its $count '
          '${count == 1 ? 'word' : 'words'}. This cannot be undone.',
      confirmLabel: 'Delete lesson',
      owner: 'this lesson',
      leftovers: provider.leftoversOfLessons({lesson.id}),
    );
    if (choice == null || !context.mounted) return;
    await provider.deleteLesson(
      lesson.id,
      removeSentences: choice.removeSentences,
      removeChats: choice.removeChats,
    );
  }

  List<List<String>> _folderPaths(AppProvider provider) {
    final pathsByKey = <String, List<String>>{};
    for (final lesson in provider.activeLessons) {
      final parts = lesson.folderPath;
      for (var index = 0; index < parts.length; index++) {
        final path = parts.take(index + 1).toList();
        pathsByKey.putIfAbsent(hierarchyFolderKey(path), () => path);
      }
    }
    return pathsByKey.values.toList();
  }

  Future<void> _moveLessonToFolder(
    BuildContext context,
    AppProvider provider,
    Lesson lesson,
  ) async {
    final destination = await showFolderPickerDialog(
      context,
      title: 'Move "${lesson.displayTitle}" to folder',
      folderPaths: _folderPaths(provider),
    );
    if (destination == null || !context.mounted) return;
    try {
      await provider.moveLessonToFolder(lesson.id, destination);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not move lesson: $error')));
    }
  }

  Future<void> _moveLessonGroup(
    BuildContext context,
    AppProvider provider,
    List<String> folderPath,
  ) async {
    final destinations = _folderPaths(provider)
        .where((path) => !isHierarchyPathWithin(path, folderPath))
        .toList();
    final destinationParent = await showFolderPickerDialog(
      context,
      title: 'Move "${formatHierarchyPath(folderPath)}" under folder',
      folderPaths: destinations,
    );
    if (destinationParent == null || !context.mounted) return;
    try {
      await provider.moveLessonGroup(folderPath, destinationParent);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not move folder: $error')));
    }
  }

  Future<void> _saveHierarchyOrder(
    BuildContext context,
    AppProvider provider,
    List<String> keys,
  ) async {
    try {
      await provider.saveLessonHierarchyOrder(keys);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save lesson order: $error')),
      );
    }
  }

  Future<void> _saveFolderExpansion(
    BuildContext context,
    AppProvider provider,
    String folderKey,
    bool expanded,
  ) async {
    try {
      await provider.setLessonFolderExpanded(folderKey, expanded);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save folder expansion: $error')),
      );
    }
  }

  Future<void> _exportLessons(
    BuildContext context,
    AppProvider provider,
    List<Lesson> lessons,
    String fileName,
  ) async {
    try {
      final bytes = LessonExportService.createZip(lessons, provider.sentences);
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Export lessons as ZIP',
        fileName: LessonExportService.fileName(fileName),
        bytes: Uint8List.fromList(bytes),
      );
      if (saved != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Lessons exported as ZIP.')),
        );
      }
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not export lessons: $error')),
      );
    }
  }

  Future<void> _exportLessonGroup(
    BuildContext context,
    AppProvider provider,
    List<String> folderPath,
  ) => _exportLessons(
    context,
    provider,
    provider.activeLessons
        .where((lesson) => isHierarchyPathWithin(lesson.folderPath, folderPath))
        .toList(),
    folderPath.last,
  );

  Widget _buildLessonCard(
    BuildContext context,
    AppProvider provider,
    ThemeData theme,
    Lesson lesson,
    LessonOrderActions orderActions, {
    required int newCardsLeft,
  }) {
    final due = lesson.reviewCardsCount(remainingNewCards: newCardsLeft);
    final newCards = lesson.newCardsCount;
    final active = lesson.activeCardsCount;
    void openStudy() => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => StudyView(lessonId: lesson.id)),
    );
    void openLesson() => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => LessonDetailView(lessonId: lesson.id)),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        // On narrow screens the leading/trailing widgets would squeeze the title.
        final compact = constraints.maxWidth < 560;
        return Card(
          margin: const EdgeInsets.symmetric(vertical: 6),
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          child: ListTile(
            contentPadding: EdgeInsets.symmetric(
              horizontal: compact ? 12 : 20,
              vertical: 10,
            ),
            leading: compact
                ? null
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.drag_handle, color: theme.colorScheme.outline),
                    ],
                  ),
            title: Text(
              lesson.displayTitle,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(lessonWordsLabel(lesson.vocabularies.length)),
                  if (due > 0)
                    Badge(
                      label: Text('$due Due'),
                      backgroundColor: Colors.amber.shade800,
                    ),
                  if (newCards > 0)
                    Badge(
                      label: Text('$newCards New'),
                      backgroundColor: theme.colorScheme.tertiary,
                    ),
                ],
              ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (active > 0 && compact)
                  IconButton.filledTonal(
                    icon: const Icon(Icons.play_arrow),
                    tooltip: 'Study',
                    onPressed: openStudy,
                  ),
                if (active > 0 && !compact) ...[
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.play_arrow, size: 18),
                    label: const Text('Study'),
                    onPressed: openStudy,
                  ),
                  const SizedBox(width: 8),
                ],
                if (!compact)
                  IconButton(
                    icon: const Icon(Icons.arrow_forward_ios, size: 16),
                    tooltip: 'View Vocabulary',
                    onPressed: openLesson,
                  ),
                PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'vocabulary') {
                      openLesson();
                    } else if (value == 'export') {
                      _exportLessons(context, provider, [
                        lesson,
                      ], lesson.displayTitle);
                    } else if (value == 'move_up') {
                      orderActions.moveUp();
                    } else if (value == 'move_down') {
                      orderActions.moveDown();
                    } else if (value == 'reset_srs') {
                      _confirmResetLesson(context, lesson);
                    } else if (value == 'rename') {
                      _renameLesson(context, provider, lesson);
                    } else if (value == 'move') {
                      _moveLessonToFolder(context, provider, lesson);
                    } else if (value == 'delete') {
                      _confirmDeleteLesson(context, provider, lesson);
                    }
                  },
                  itemBuilder: (context) => [
                    if (compact) ...[
                      const PopupMenuItem(
                        value: 'vocabulary',
                        child: Row(
                          children: [
                            Icon(Icons.list_alt, size: 18),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'View Vocabulary',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const PopupMenuDivider(),
                    ],
                    const PopupMenuItem(
                      value: 'export',
                      child: Row(
                        children: [
                          Icon(Icons.archive_outlined, size: 18),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Export as ZIP',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const PopupMenuDivider(),
                    PopupMenuItem(
                      value: 'move_up',
                      enabled: orderActions.canMoveUp,
                      child: const Row(
                        children: [
                          Icon(Icons.arrow_upward, size: 18),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Move up',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'move_down',
                      enabled: orderActions.canMoveDown,
                      child: const Row(
                        children: [
                          Icon(Icons.arrow_downward, size: 18),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Move down',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const PopupMenuDivider(),
                    const PopupMenuItem(
                      value: 'rename',
                      child: Row(
                        children: [
                          Icon(Icons.drive_file_rename_outline, size: 18),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Rename Lesson',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'reset_srs',
                      child: Row(
                        children: [
                          const Icon(
                            Icons.restart_alt,
                            color: Colors.orange,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Reset SRS Progress',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'move',
                      child: Row(
                        children: [
                          Icon(Icons.drive_file_move_outline, size: 18),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Move to Folder...',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete, color: Colors.red, size: 18),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Delete Lesson',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: Colors.red),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => LessonReaderView(lessonId: lesson.id),
              ),
            ),
          ),
        );
      },
    );
  }

  PopupMenuItem<String> _undoMenuItem(LessonListUndo? undo) => PopupMenuItem(
    value: 'undo',
    enabled: undo != null,
    child: ListTile(
      leading: const Icon(Icons.undo),
      title: Text(undo?.label ?? 'Undo', overflow: TextOverflow.ellipsis),
      contentPadding: EdgeInsets.zero,
    ),
  );

  /// Ctrl+Z, or Cmd+Z, is Undo ([undoOnLessonList]), except in a text field,
  /// which undoes its own typing.
  KeyEventResult _onKeyEvent(BuildContext context, KeyEvent event) {
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.keyZ) {
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance;
    if (!(keys.isControlPressed || keys.isMetaPressed) ||
        keys.isShiftPressed ||
        keys.isAltPressed ||
        isEditingText()) {
      return KeyEventResult.ignored;
    }
    unawaited(undoOnLessonList(context));
    return KeyEventResult.handled;
  }

  // Kept as it is while a study session or another screen covers it (#392).
  @override
  Widget build(BuildContext context) =>
      WatchWhileShown<AppProvider>(builder: _buildShown);

  Widget _buildShown(BuildContext context) {
    final provider = context.read<AppProvider>();
    final theme = Theme.of(context);

    int totalDue = 0;
    int totalShortDue = 0;
    var totalEarly = 0;
    var totalShortEarly = 0;
    int totalNew = 0;
    final dueCardIds = <String>{};
    final earlyCardIds = <String>{};
    final newCardIds = <String>{};
    final tomorrowCardIds = <String>{};
    var dueTomorrow = 0;
    final now = DateTime.now();
    final tomorrowStart = DateTime(now.year, now.month, now.day + 1);
    final dayAfterTomorrowStart = DateTime(now.year, now.month, now.day + 2);
    final mistakeCardIds = <String>{};
    var totalRecentMistakes = 0;
    // Counts, and the lessons listed, are of the language shown.
    for (final l in provider.activeLessons) {
      for (final vocab in l.vocabularies) {
        for (final card in vocab.cards) {
          if (!card.isActive) continue;
          if (card.isNewCard) {
            if (newCardIds.add(card.id)) totalNew++;
          } else if (card.isDue) {
            if (dueCardIds.add(card.id)) {
              totalDue++;
              if (card.isShortInterval) totalShortDue++;
            }
          } else {
            if (card.canReviewEarly(now) && earlyCardIds.add(card.id)) {
              totalEarly++;
              if (card.isShortInterval) totalShortEarly++;
            }
            if (!card.dueDate.isBefore(tomorrowStart) &&
                card.dueDate.isBefore(dayAfterTomorrowStart) &&
                tomorrowCardIds.add(card.id)) {
              dueTomorrow++;
            }
          }
          if (card.hasRecentMistake && mistakeCardIds.add(card.id)) {
            totalRecentMistakes++;
          }
        }
      }
    }

    // Sub-24h (1 h / 12 h) cards ignore the review limit.
    final reviewsLeft = provider.remainingReviews24h;
    final longDue = min(totalDue - totalShortDue, reviewsLeft);
    final dueNow = totalShortDue + longDue;
    final newCardsLeft = provider.remainingNewCards24h;
    final availableNew = min(totalNew, newCardsLeft);
    // Cards about to come due count only when a due or new card brings them
    // into a review, as in its queue (#666).
    final availableDue = dueNow == 0 && availableNew == 0
        ? 0
        : dueNow +
              totalShortEarly +
              min(totalEarly - totalShortEarly, reviewsLeft - longDue);
    final availableTotal = availableDue + availableNew;
    final isDailyLimitReached =
        availableTotal == 0 && (totalDue > 0 || totalNew > 0);
    final studyLabel = availableTotal > 0 ? 'Study ($availableTotal)' : 'Study';

    final dueNoticeParts = <String>[];
    if (provider.reviewsInLast24Hours > 0) {
      dueNoticeParts.add('${provider.reviewsInLast24Hours} studied today');
    }
    if (totalRecentMistakes > 1) {
      dueNoticeParts.add('$totalRecentMistakes forgotten');
    }
    if (availableDue > 0) dueNoticeParts.add('$availableDue due');
    if (availableNew > 0) dueNoticeParts.add('$availableNew new');
    if (availableTotal == 0) dueNoticeParts.add('$dueTomorrow due tomorrow');
    if (totalDue > dueNow) {
      dueNoticeParts.add('$totalDue remaining');
    }

    // On a phone the two halves of the banner would each get ~150px, too
    // narrow for the buttons, so the text sits above them instead.
    final narrowBanner = MediaQuery.sizeOf(context).width < 560;
    Widget bannerSlot(Widget child) =>
        narrowBanner ? child : Expanded(child: child);

    return Focus(
      autofocus: true,
      onKeyEvent: (_, event) => _onKeyEvent(context, event),
      child: Scaffold(
        appBar: AppBar(
          title: MediaQuery.sizeOf(context).width < 700
              ? const Text('LinguaSRS')
              : const Row(
                  children: [
                    Icon(Icons.auto_stories_rounded),
                    SizedBox(width: 10),
                    Flexible(
                      child: Text('LinguaSRS', overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
          actions: [
            const LanguageSelector(),
            Consumer<AppProvider>(
              builder: (context, provider, _) {
                return PopupMenuButton<String>(
                  tooltip: 'More options',
                  icon: const Icon(Icons.more_vert),
                  // Wide enough that short labels don't squeeze it.
                  constraints: const BoxConstraints(minWidth: 240),
                  onSelected: (action) {
                    if (action == 'merge') {
                      unawaited(showSuggestMerges(context));
                    }
                    if (action == 'undo') unawaited(undoOnLessonList(context));
                    if (action == 'help') {
                      unawaited(DocsSite.open(DocsSite.home));
                    }
                    if (action == 'activity' && onOpenStudyActivity != null) {
                      onOpenStudyActivity!();
                    } else if (action == 'activity') {
                      Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => const ActivityHeatmapView(),
                        ),
                      );
                    }
                  },
                  itemBuilder: (_) => [
                    _undoMenuItem(lessonListUndo(provider)),
                    const PopupMenuItem(
                      value: 'merge',
                      child: ListTile(
                        leading: Icon(Icons.merge_type),
                        title: Text('Find duplicates'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    if (showStudyActivity)
                      const PopupMenuItem(
                        value: 'activity',
                        child: ListTile(
                          leading: Icon(Icons.calendar_month_outlined),
                          title: Text('Study activity'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    const PopupMenuItem(
                      value: 'help',
                      child: ListTile(
                        leading: Icon(Icons.help_outline),
                        title: Text('Help'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ],
                );
              },
            ),
            IconButton(
              // A dot while a newer version, not yet shown in Settings, is
              // on GitHub (#355).
              icon: Badge(
                isLabelVisible: provider.updateBadgeShown,
                child: const Icon(Icons.settings_outlined),
              ),
              tooltip: provider.updateBadgeShown
                  ? 'Settings: a new version is available'
                  : 'Settings',
              onPressed: () => SettingsView.show(
                context,
                isDarkMode: isDarkMode,
                onToggleTheme: onToggleTheme,
              ),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: provider.isLoading
            ? const Center(child: CircularProgressIndicator())
            : CustomScrollView(
                slivers: [
                  if (provider.lessonNameClashes.isNotEmpty)
                    SliverToBoxAdapter(
                      child: LessonNameClashBanner(
                        count: provider.lessonNameClashes.length,
                      ),
                    ),
                  if (provider.backupReminderDue)
                    SliverToBoxAdapter(
                      child: BackupReminderBanner(
                        onOpenBackup: () => SettingsView.show(
                          context,
                          isDarkMode: isDarkMode,
                          onToggleTheme: onToggleTheme,
                          showBackup: true,
                        ),
                      ),
                    ),
                  if (WebDemo.enabled)
                    const SliverToBoxAdapter(child: WebDemoAppBanner()),
                  // Top Statistics Banner
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Card(
                        elevation: 2,
                        color: theme.colorScheme.primaryContainer,
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Flex(
                            direction: narrowBanner
                                ? Axis.vertical
                                : Axis.horizontal,
                            crossAxisAlignment: narrowBanner
                                ? CrossAxisAlignment.stretch
                                : CrossAxisAlignment.center,
                            children: [
                              bannerSlot(
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Daily Review Queue',
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                            color: theme
                                                .colorScheme
                                                .onPrimaryContainer,
                                          ),
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      children: [
                                        for (
                                          int i = 0;
                                          i < dueNoticeParts.length;
                                          i++
                                        )
                                          Text(
                                            i < dueNoticeParts.length - 1
                                                ? '${dueNoticeParts[i]} • '
                                                : dueNoticeParts[i],
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                  color: theme
                                                      .colorScheme
                                                      .onPrimaryContainer
                                                      .withValues(alpha: 0.8),
                                                ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              if (narrowBanner) const SizedBox(height: 14),
                              bannerSlot(
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 8,
                                  alignment: narrowBanner
                                      ? WrapAlignment.start
                                      : WrapAlignment.end,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (totalRecentMistakes > 0)
                                      FilledButton.tonal(
                                        style: FilledButton.styleFrom(
                                          backgroundColor:
                                              theme.colorScheme.errorContainer,
                                          foregroundColor: theme
                                              .colorScheme
                                              .onErrorContainer,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 14,
                                          ),
                                        ),
                                        child: Text(
                                          'Recent Mistakes ($totalRecentMistakes)',
                                        ),
                                        onPressed: () {
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) => const StudyView(
                                                recentMistakesOnly: true,
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: isDailyLimitReached
                                            ? Colors.grey.shade700
                                            : theme.colorScheme.primary,
                                        foregroundColor:
                                            theme.colorScheme.onPrimary,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 14,
                                        ),
                                      ),
                                      icon: Icon(
                                        isDailyLimitReached
                                            ? Icons.check_circle_outline
                                            : Icons.bolt_rounded,
                                      ),
                                      label: Text(
                                        isDailyLimitReached
                                            ? 'Daily Limit'
                                            : studyLabel,
                                      ),
                                      onPressed: availableTotal == 0
                                          ? (isDailyLimitReached
                                                ? () => _showLimitReachedDialog(
                                                    context,
                                                    provider,
                                                  )
                                                : null)
                                          : () {
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (_) =>
                                                      const StudyView(),
                                                ),
                                              );
                                            },
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Lessons Section Header
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Lessons',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (MediaQuery.sizeOf(context).width < 700)
                            IconButton.filledTonal(
                              icon: const Icon(Icons.post_add_outlined),
                              tooltip: 'Add Lessons',
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const YamlImportView(),
                                ),
                              ),
                            )
                          else
                            FilledButton.tonalIcon(
                              icon: const Icon(Icons.post_add_outlined),
                              label: const Text('Add Lessons'),
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const YamlImportView(),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                  // Lessons Grid / List
                  if (provider.lessons.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.library_books_outlined,
                              size: 64,
                              color: theme.colorScheme.outline,
                            ),
                            const SizedBox(height: 12),
                            const Text('No lessons found.'),
                            const SizedBox(height: 4),
                            const Text(
                              'Import from markdown/YAML or create one!',
                            ),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              icon: const Icon(Icons.code),
                              label: const Text('Import a new lesson'),
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const YamlImportView(),
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 8),
                            TextButton.icon(
                              icon: const Icon(Icons.open_in_new),
                              label: const Text('Getting started'),
                              onPressed: () =>
                                  DocsSite.open(DocsSite.gettingStarted),
                            ),
                          ],
                        ),
                      ),
                    )
                  else ...[
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      sliver: LessonHierarchyView(
                        lessons: provider.activeLessons,
                        order: provider.lessonHierarchyOrder,
                        folderExpansion: provider.lessonFolderExpansion,
                        lessonBuilder: (context, lesson, orderActions) =>
                            _buildLessonCard(
                              context,
                              provider,
                              theme,
                              lesson,
                              orderActions,
                              newCardsLeft: newCardsLeft,
                            ),
                        onOrderChanged: (keys) =>
                            _saveHierarchyOrder(context, provider, keys),
                        onFolderExpansionChanged: (key, expanded) =>
                            _saveFolderExpansion(
                              context,
                              provider,
                              key,
                              expanded,
                            ),
                        onRenameFolder: (path) =>
                            _renameLessonGroup(context, provider, path),
                        onMoveFolder: (path) =>
                            _moveLessonGroup(context, provider, path),
                        onResetFolder: (path, count) =>
                            _confirmResetLessonGroup(
                              context,
                              provider,
                              path,
                              count,
                            ),
                        onDeleteFolder: (path, count) =>
                            _confirmDeleteLessonGroup(
                              context,
                              provider,
                              path,
                              count,
                            ),
                        onExportFolder: (path) =>
                            _exportLessonGroup(context, provider, path),
                        canRegroupFolder: provider.canRegroup,
                        onRegroupFolder: (path) =>
                            _regroupLessonGroup(context, provider, path),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

class _RenameDialog extends StatefulWidget {
  final String title;
  final String currentName;

  const _RenameDialog({required this.title, required this.currentName});

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _controller,
      autofocus: true,
      textCapitalization: TextCapitalization.sentences,
      onSubmitted: (value) => Navigator.pop(context, value),
      decoration: const InputDecoration(labelText: 'Name'),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _controller.text),
        child: const Text('Save'),
      ),
    ],
  );
}

/// Says that saved lessons share a name or a file with another in their
/// folder (as sync or a restore can bring), and asks which of each pair is
/// primary.
class LessonNameClashBanner extends StatelessWidget {
  final int count;

  const LessonNameClashBanner({super.key, required this.count});

  Future<void> _resolve(BuildContext context) async {
    final provider = context.read<AppProvider>();
    LessonClashChoice? forRest;
    while (true) {
      final clashes = provider.lessonNameClashes;
      if (clashes.isEmpty) return;
      final clash = clashes.first;
      var choice = forRest;
      if (choice == null) {
        if (!context.mounted) return;
        final answer = await showLessonClashDialog(
          context,
          clash,
          importing: false,
          remaining: clashes.length - 1,
        );
        if (answer == null) return;
        choice = answer.choice;
        if (answer.forRest) forRest = choice;
      }
      await provider.resolveLessonNameClash(clash, choice);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Card(
        color: theme.colorScheme.errorContainer,
        child: ListTile(
          leading: Icon(
            Icons.warning_amber_rounded,
            color: theme.colorScheme.onErrorContainer,
          ),
          title: Text(
            count == 1
                ? 'A lesson has the same name or file as another in its '
                      'folder.'
                : '$count lessons have the same name or file as another in '
                      'their folder.',
            style: TextStyle(color: theme.colorScheme.onErrorContainer),
          ),
          trailing: TextButton(
            onPressed: () => _resolve(context),
            child: const Text('Sort out'),
          ),
        ),
      ),
    );
  }
}

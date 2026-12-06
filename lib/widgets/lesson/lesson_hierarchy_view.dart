/// Lesson folder tree with reordering.
library;

import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../../models/lesson.dart';

class LessonHierarchyRow {
  final String key;
  final String parentKey;
  final int depth;
  final List<String>? folderPath;
  final Lesson? lesson;
  final int lessonCount;

  /// The keys of the visible rows under [parentKey], this one included, in
  /// order. Shared by those rows.
  late final List<String> siblingKeys;

  /// This row's position in [siblingKeys].
  late final int siblingIndex;

  LessonHierarchyRow._({
    required this.key,
    required this.parentKey,
    required this.depth,
    this.folderPath,
    this.lesson,
    this.lessonCount = 0,
  });

  bool get isFolder => folderPath != null;
}

/// The visible rows of the lesson tree, folders before their contents.
///
/// Siblings are sorted by their saved rank in [order]; those without one
/// follow the highest saved rank, in the order of [lessons]. The children
/// of a folder collapsed in [folderExpansion] are left out. Each rank and
/// each row's [LessonHierarchyRow.siblingIndex] are worked out once, so a
/// build costs about as much as sorting the lessons.
List<LessonHierarchyRow> buildLessonHierarchyRows({
  required List<Lesson> lessons,
  required Map<String, int> order,
  required Map<String, bool> folderExpansion,
}) {
  final roots = _buildTree(lessons, order);
  final rows = <LessonHierarchyRow>[];
  _appendVisibleRows(roots, rows, 'root', 0, folderExpansion);
  final siblingKeysByParent = <String, List<String>>{};
  for (final row in rows) {
    final siblingKeys = siblingKeysByParent.putIfAbsent(
      row.parentKey,
      () => [],
    );
    row
      ..siblingKeys = siblingKeys
      ..siblingIndex = siblingKeys.length;
    siblingKeys.add(row.key);
  }
  return rows;
}

List<_HierarchyNode> _buildTree(List<Lesson> lessons, Map<String, int> order) {
  final roots = <_HierarchyNode>[];
  final nodes = <_HierarchyNode>[];
  final foldersByPath = <String, _HierarchyNode>{};
  for (var lessonIndex = 0; lessonIndex < lessons.length; lessonIndex++) {
    final lesson = lessons[lessonIndex];
    final folders = lesson.folderPath;
    var siblings = roots;
    final parentPath = <String>[];
    for (final folder in folders) {
      parentPath.add(folder);
      final folderKey = hierarchyFolderKey(parentPath);
      var node = foldersByPath[folderKey];
      if (node == null) {
        node = _HierarchyNode.folder(
          key: folderKey,
          path: List.unmodifiable(parentPath),
          originOrder: lessonIndex,
        );
        foldersByPath[folderKey] = node;
        nodes.add(node);
        siblings.add(node);
      } else if (lessonIndex < node.originOrder) {
        node.originOrder = lessonIndex;
      }
      siblings = node.children;
    }
    final node = _HierarchyNode.lesson(
      key: 'lesson:${lesson.id}',
      lesson: lesson,
      originOrder: lessonIndex,
    );
    nodes.add(node);
    siblings.add(node);
  }

  // Rows without a saved rank go after every saved one, in lesson order.
  final lastSavedRank = order.values.fold<int>(
    -1,
    (maximum, rank) => rank > maximum ? rank : maximum,
  );
  for (final node in nodes) {
    node.rank = order[node.key] ?? lastSavedRank + node.originOrder + 1;
  }

  void sortNodes(List<_HierarchyNode> nodes) {
    nodes.sort((first, second) => first.rank.compareTo(second.rank));
    for (final node in nodes) {
      sortNodes(node.children);
    }
  }

  sortNodes(roots);
  return roots;
}

void _appendVisibleRows(
  List<_HierarchyNode> nodes,
  List<LessonHierarchyRow> rows,
  String parentKey,
  int depth,
  Map<String, bool> folderExpansion,
) {
  for (final node in nodes) {
    if (node.isFolder) {
      rows.add(
        LessonHierarchyRow._(
          key: node.key,
          parentKey: parentKey,
          depth: depth,
          folderPath: node.path,
          lessonCount: node.lessonCount,
        ),
      );
      if (folderExpansion[node.key] ?? true) {
        _appendVisibleRows(
          node.children,
          rows,
          node.key,
          depth + 1,
          folderExpansion,
        );
      }
    } else {
      rows.add(
        LessonHierarchyRow._(
          key: node.key,
          parentKey: parentKey,
          depth: depth,
          lesson: node.lesson,
        ),
      );
    }
  }
}

class LessonOrderActions {
  final bool canMoveUp;
  final bool canMoveDown;
  final VoidCallback moveUp;
  final VoidCallback moveDown;

  const LessonOrderActions({
    required this.canMoveUp,
    required this.canMoveDown,
    required this.moveUp,
    required this.moveDown,
  });
}

/// The lesson tree as a sliver, for a [CustomScrollView].
///
/// Rows are built lazily, so only the folders and lessons on screen are built
/// on each rebuild, however large the library (#396). Rows are dragged with a
/// delayed press, and the list scrolls when a drag reaches its edge.
class LessonHierarchyView extends StatelessWidget {
  final List<Lesson> lessons;
  final Map<String, int> order;
  final Map<String, bool> folderExpansion;
  final Widget Function(
    BuildContext context,
    Lesson lesson,
    LessonOrderActions orderActions,
  )
  lessonBuilder;
  final Future<void> Function(List<String> siblingKeys) onOrderChanged;
  final Future<void> Function(String folderKey, bool expanded)
  onFolderExpansionChanged;
  final void Function(List<String> folderPath) onMoveFolder;
  final void Function(List<String> folderPath)? onRenameFolder;
  final void Function(List<String> folderPath, int lessonCount) onResetFolder;
  final void Function(List<String> folderPath, int lessonCount) onDeleteFolder;
  final void Function(List<String> folderPath)? onExportFolder;

  static const double _indentPerLevel = 24;

  const LessonHierarchyView({
    super.key,
    required this.lessons,
    required this.order,
    required this.folderExpansion,
    required this.lessonBuilder,
    required this.onOrderChanged,
    required this.onFolderExpansionChanged,
    required this.onMoveFolder,
    this.onRenameFolder,
    required this.onResetFolder,
    required this.onDeleteFolder,
    this.onExportFolder,
  });

  @override
  Widget build(BuildContext context) {
    final rows = buildLessonHierarchyRows(
      lessons: lessons,
      order: order,
      folderExpansion: folderExpansion,
    );

    return SliverReorderableList(
      proxyDecorator: _proxyDecorator,
      itemCount: rows.length,
      onReorderItem: (oldIndex, newIndex) {
        if (oldIndex == newIndex || oldIndex < 0 || oldIndex >= rows.length) {
          return;
        }
        final reordered = [...rows];
        final moved = reordered.removeAt(oldIndex);
        var insertionIndex = newIndex.clamp(0, reordered.length).toInt();
        var descendantCount = 0;
        if (moved.isFolder) {
          while (oldIndex + descendantCount < reordered.length &&
              reordered[oldIndex + descendantCount].depth > moved.depth) {
            descendantCount++;
          }
          insertionIndex -= (insertionIndex - oldIndex)
              .clamp(0, descendantCount)
              .toInt();
          reordered.removeRange(oldIndex, oldIndex + descendantCount);
        }
        final validSiblingGaps = <int>{};
        for (var index = 0; index < reordered.length; index++) {
          final sibling = reordered[index];
          if (sibling.parentKey != moved.parentKey) continue;
          var subtreeEnd = index + 1;
          if (sibling.isFolder) {
            while (subtreeEnd < reordered.length &&
                reordered[subtreeEnd].depth > sibling.depth) {
              subtreeEnd++;
            }
          }
          for (var gap = index; gap <= subtreeEnd; gap++) {
            validSiblingGaps.add(gap);
          }
        }
        if (!validSiblingGaps.contains(insertionIndex)) return;
        reordered.insert(insertionIndex, moved);
        final siblingKeys = reordered
            .where((row) => row.parentKey == moved.parentKey)
            .map((row) => row.key)
            .toList();
        onOrderChanged(siblingKeys);
      },
      itemBuilder: (context, index) {
        final row = rows[index];
        final child = row.isFolder
            ? _folderRow(context, row, index)
            : ReorderableDelayedDragStartListener(
                index: index,
                child: Padding(
                  padding: EdgeInsets.only(
                    left: _indentPerLevel * row.depth,
                    right: 6,
                  ),
                  child: lessonBuilder(
                    context,
                    row.lesson!,
                    _orderActions(row),
                  ),
                ),
              );
        return KeyedSubtree(key: ValueKey(row.key), child: child);
      },
    );
  }

  /// Lifts the dragged row's card (#404).
  ///
  /// [ReorderableListView]'s default puts the row on a raised [Material] of
  /// the canvas type: an opaque square over the whole row, the card's
  /// margins and the row's padding included. Its edges showed past the
  /// card's rounded corners and covered the card next to it. Here the
  /// [Material] is transparent, and the card itself rises: it reads
  /// [LessonDragLift.elevationOf], so its shadow keeps its rounded shape.
  static Widget _proxyDecorator(
    Widget child,
    int index,
    Animation<double> animation,
  ) => AnimatedBuilder(
    animation: animation,
    builder: (context, child) => LessonDragLift(
      elevation: lerpDouble(1, 6, Curves.easeInOut.transform(animation.value))!,
      child: child!,
    ),
    child: Material(type: MaterialType.transparency, child: child),
  );

  LessonOrderActions _orderActions(LessonHierarchyRow row) {
    final siblingKeys = row.siblingKeys;
    final siblingIndex = row.siblingIndex;
    return LessonOrderActions(
      canMoveUp: siblingIndex > 0,
      canMoveDown: siblingIndex < siblingKeys.length - 1,
      moveUp: () => _moveRow(siblingKeys, siblingIndex, -1),
      moveDown: () => _moveRow(siblingKeys, siblingIndex, 1),
    );
  }

  void _moveRow(List<String> siblingKeys, int siblingIndex, int offset) {
    final targetIndex = siblingIndex + offset;
    if (targetIndex < 0 || targetIndex >= siblingKeys.length) return;
    final reorderedKeys = [...siblingKeys];
    final movedKey = reorderedKeys.removeAt(siblingIndex);
    reorderedKeys.insert(targetIndex, movedKey);
    onOrderChanged(reorderedKeys);
  }

  Widget _folderRow(BuildContext context, LessonHierarchyRow row, int index) {
    final theme = Theme.of(context);
    final expanded = folderExpansion[row.key] ?? true;
    final orderActions = _orderActions(row);
    // A Builder, so the card reads the lift where it is: in the dragged
    // copy, under _proxyDecorator.
    return Builder(
      builder: (context) => Card(
        elevation: LessonDragLift.elevationOf(context),
        margin: EdgeInsets.fromLTRB(4 + _indentPerLevel * row.depth, 12, 4, 2),
        child: ReorderableDelayedDragStartListener(
          index: index,
          child: ListTile(
            dense: true,
            leading: Icon(Icons.drag_handle, color: theme.colorScheme.outline),
            title: Text(
              row.folderPath!.last,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
            subtitle: Text(
              '${row.lessonCount} ${row.lessonCount == 1 ? 'lesson' : 'lessons'}',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                PopupMenuButton<String>(
                  tooltip: 'Manage ${formatHierarchyPath(row.folderPath!)}',
                  onSelected: (action) {
                    if (action == 'rename') {
                      onRenameFolder?.call(row.folderPath!);
                    } else if (action == 'move') {
                      onMoveFolder(row.folderPath!);
                    } else if (action == 'move_up') {
                      orderActions.moveUp();
                    } else if (action == 'move_down') {
                      orderActions.moveDown();
                    } else if (action == 'reset_srs') {
                      onResetFolder(row.folderPath!, row.lessonCount);
                    } else if (action == 'export') {
                      onExportFolder?.call(row.folderPath!);
                    } else if (action == 'delete') {
                      onDeleteFolder(row.folderPath!, row.lessonCount);
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'move_up',
                      enabled: orderActions.canMoveUp,
                      child: const Row(
                        children: [
                          Icon(Icons.arrow_upward, size: 18),
                          SizedBox(width: 8),
                          Text('Move up'),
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
                          Text('Move down'),
                        ],
                      ),
                    ),
                    const PopupMenuDivider(),
                    if (onExportFolder != null)
                      const PopupMenuItem(
                        value: 'export',
                        child: Row(
                          children: [
                            Icon(Icons.archive_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('Export as ZIP'),
                          ],
                        ),
                      ),
                    if (onExportFolder != null) const PopupMenuDivider(),
                    if (onRenameFolder != null)
                      const PopupMenuItem(
                        value: 'rename',
                        child: Row(
                          children: [
                            Icon(Icons.drive_file_rename_outline, size: 18),
                            SizedBox(width: 8),
                            Text('Rename folder'),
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
                          Text('Move folder...'),
                        ],
                      ),
                    ),
                    const PopupMenuDivider(),
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(
                            Icons.delete_outline,
                            color: theme.colorScheme.error,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Delete folder',
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Icon(expanded ? Icons.expand_less : Icons.expand_more),
              ],
            ),
            onTap: () => onFolderExpansionChanged(row.key, !expanded),
          ),
        ),
      ),
    );
  }
}

/// How far a lesson row's card is raised while it is dragged.
///
/// [LessonHierarchyView] puts it above the dragged copy of a row. A card in
/// a row gives [elevationOf] as its elevation, so the dragged card itself
/// rises, with a shadow of its own shape.
class LessonDragLift extends InheritedWidget {
  const LessonDragLift({
    super.key,
    required this.elevation,
    required super.child,
  });

  final double elevation;

  /// The elevation for a row's card: raised in the dragged copy, otherwise
  /// null, for the card's usual elevation.
  static double? elevationOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LessonDragLift>()?.elevation;

  @override
  bool updateShouldNotify(LessonDragLift oldWidget) =>
      elevation != oldWidget.elevation;
}

class _HierarchyNode {
  final String key;
  final List<String>? path;
  final Lesson? lesson;
  final List<_HierarchyNode> children = [];
  int originOrder;

  /// Where the node sorts among its siblings; set once the tree is built.
  int rank = 0;

  /// The lessons in this folder and its subfolders, or 1 for a lesson.
  int get lessonCount => isFolder
      ? children.fold(0, (count, child) => count + child.lessonCount)
      : 1;

  _HierarchyNode._({
    required this.key,
    required this.originOrder,
    this.path,
    this.lesson,
  });

  factory _HierarchyNode.folder({
    required String key,
    required List<String> path,
    required int originOrder,
  }) => _HierarchyNode._(key: key, path: path, originOrder: originOrder);

  factory _HierarchyNode.lesson({
    required String key,
    required Lesson lesson,
    required int originOrder,
  }) => _HierarchyNode._(key: key, lesson: lesson, originOrder: originOrder);

  bool get isFolder => path != null;
}

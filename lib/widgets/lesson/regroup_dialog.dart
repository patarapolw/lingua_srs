/// The dialog *Regroup words…* asks with, saying what a regroup would make.
library;

import 'package:material_ui/material_ui.dart';

import '../../services/lesson/lesson_regroup.dart';

/// Asks whether to regroup the [lessonCount] lessons of [folderPath] into
/// [plan]'s, saying how many words each tier has, in how many lessons, and
/// that the text of [lessonsWithText] of them is not kept. [piecesName]
/// names what is known (`characters`). True to go on.
Future<bool> showRegroupDialog(
  BuildContext context, {
  required List<String> folderPath,
  required List<RegroupLesson> plan,
  required int lessonCount,
  required int lessonsWithText,
  required String piecesName,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialogContext) => RegroupDialog(
        folderPath: folderPath,
        plan: plan,
        lessonCount: lessonCount,
        lessonsWithText: lessonsWithText,
        piecesName: piecesName,
      ),
    ) ??
    false;

class RegroupDialog extends StatelessWidget {
  final List<String> folderPath;
  final List<RegroupLesson> plan;
  final int lessonCount;
  final int lessonsWithText;
  final String piecesName;

  const RegroupDialog({
    super.key,
    required this.folderPath,
    required this.plan,
    required this.lessonCount,
    required this.lessonsWithText,
    required this.piecesName,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tiers = <String, (int words, int lessons)>{};
    for (final lesson in plan) {
      final name = lesson.name.replaceFirst(RegExp(r' \d+$'), '');
      final (words, lessons) = tiers[name] ?? (0, 0);
      tiers[name] = (words + lesson.words.length, lessons + 1);
    }
    final words = plan.fold(0, (sum, lesson) => sum + lesson.words.length);
    String count(int n, String one, String many) => '$n ${n == 1 ? one : many}';
    return AlertDialog(
      title: Text('Regroup words in "${folderPath.last}"?'),
      scrollable: true,
      // Short lines in a wide window.
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sorts the ${count(words, 'word', 'words')} of '
              '${count(lessonCount, 'lesson', 'lessons')} by the $piecesName '
              'you know, into lessons of ${LessonRegroup.minSize} to '
              '${LessonRegroup.maxSize} words. Progress stays with each word. '
              'Regroup again later to sort by what you know then.',
            ),
            const SizedBox(height: 12),
            for (final MapEntry(key: name, value: (words, lessons))
                in tiers.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: name,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      TextSpan(
                        text:
                            ': ${count(words, 'word', 'words')} in '
                            '${count(lessons, 'lesson', 'lessons')}',
                      ),
                    ],
                  ),
                ),
              ),
            if (lessonsWithText > 0) ...[
              const SizedBox(height: 12),
              Text(
                lessonsWithText == lessonCount
                    ? 'The text of the lessons is not kept.'
                    : 'The text of ${count(lessonsWithText, 'lesson', 'lessons')} '
                          'is not kept.',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(
            'Regroup into ${count(plan.length, 'lesson', 'lessons')}',
          ),
        ),
      ],
    );
  }
}

/// The dialog *Regroup words…* asks with, saying what a regroup would make.
library;

import 'package:material_ui/material_ui.dart';

import '../../services/lesson/lesson_regroup.dart';

/// Asks whether to regroup the [lessonCount] lessons of [folderPath] into
/// [plan]'s, saying how many words each tier has, in how many lessons, and
/// that the text of [lessonsWithText] of them is not kept. [piecesName]
/// names what is known (`characters`), and is null for a language that has no
/// such pieces. True to go on.
Future<bool> showRegroupDialog(
  BuildContext context, {
  required List<String> folderPath,
  required List<RegroupLesson> plan,
  required int lessonCount,
  required int lessonsWithText,
  required String? piecesName,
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
  final String? piecesName;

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
      final name = LessonRegroup.tierName(lesson.tier, piecesName);
      final (words, lessons) = tiers[name] ?? (0, 0);
      tiers[name] = (words + lesson.words.length, lessons + 1);
    }
    final words = plan.fold(0, (sum, lesson) => sum + lesson.words.length);
    String count(int n, String one, String many) => '$n ${n == 1 ? one : many}';
    final warning = lessonsWithText == 0
        ? null
        : lessonsWithText == lessonCount
        ? 'The text of the lessons is not kept.'
        : 'The text of ${count(lessonsWithText, 'lesson', 'lessons')} '
              'is not kept.';
    return AlertDialog(
      title: Text('Regroup words in "${folderPath.last}"?'),
      scrollable: true,
      contentPadding: EdgeInsets.fromLTRB(
        24,
        16,
        24,
        warning == null ? 24 : 12,
      ),
      // Short lines in a wide window.
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sorts the ${count(words, 'word', 'words')} of '
              '${count(lessonCount, 'lesson', 'lessons')} into lessons of '
              '${LessonRegroup.minSize} to ${LessonRegroup.maxSize} words: '
              'reviewed words, then new words in sentences you have seen on '
              'review cards, then the rest'
              '${piecesName == null ? '' : ' by the $piecesName you know'}. '
              'Progress stays with each word. Regroup again later to sort by '
              'what you have seen${piecesName == null ? '' : ' and know'} '
              'then.',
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
          ],
        ),
      ),
      actions: [
        // One action, so that the warning stays above the buttons, on screen
        // while the rest scrolls, as it does on a phone.
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (warning != null) ...[
              Text(warning, style: TextStyle(color: theme.colorScheme.error)),
              const SizedBox(height: 24),
            ],
            OverflowBar(
              alignment: MainAxisAlignment.end,
              overflowAlignment: OverflowBarAlignment.end,
              spacing: 8,
              children: [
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
            ),
          ],
        ),
      ],
    );
  }
}

/// Picks which of a dictionary's meanings a word of a lesson being imported
/// gets.
library;

import 'package:material_ui/material_ui.dart';

import '../../services/dictionary/word_fill.dart';

/// Lists [fills], the dictionary's meanings for [word], with the one whose id
/// is [current] marked: a sheet on a phone, a dialog on a wider window.
/// Returns the id of the one tapped, or null.
Future<String?> showWordFillPicker(
  BuildContext context, {
  required String word,
  required List<WordFill> fills,
  required String current,
}) {
  Widget list(BuildContext context, {ScrollController? controller}) =>
      ListView.builder(
        key: const ValueKey('word-fill-list'),
        controller: controller,
        shrinkWrap: controller == null,
        itemCount: fills.length,
        itemBuilder: (context, index) {
          final fill = fills[index];
          final selected = fill.id == current;
          return ListTile(
            selected: selected,
            leading: Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
            ),
            title: Text(fill.meaning),
            subtitle: Text(
              [
                fill.section[0].toUpperCase() + fill.section.substring(1),
                ...fill.forms,
              ].join(' · '),
            ),
            onTap: () => Navigator.of(context).pop(fill.id),
          );
        },
      );

  final title = 'Meaning of $word';
  if (MediaQuery.sizeOf(context).width >= 700) {
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        content: SizedBox(width: 480, child: list(context)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (context, controller) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(title, style: Theme.of(context).textTheme.titleLarge),
            ),
            Expanded(child: list(context, controller: controller)),
          ],
        ),
      ),
    ),
  );
}

/// Undoing a split (#478): the snack bar's Undo right after new words are
/// split off a word, and *Undo split…* in the word editor's ⋮ menu, which
/// asks first and says what goes with the new word.
library;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/vocab_split_record.dart';
import '../../providers/app_provider.dart';
import '../../widgets/dialog_messenger.dart';

/// Shows [text] with an Undo that takes back the splits that made the words
/// [newIds], just saved: they have no reviews yet, so Undo doesn't ask.
void showSplitUndoSnackBar(
  ScaffoldMessengerState messenger,
  AppProvider provider,
  List<String> newIds, {
  required String text,
}) {
  messenger.showSnackBar(
    SnackBar(
      content: Text(text),
      duration: const Duration(seconds: 10),
      // Without this, the action makes it persist and the duration is ignored.
      persist: false,
      action: newIds.isEmpty
          ? null
          : SnackBarAction(
              label: 'Undo',
              onPressed: () async {
                for (final id in newIds) {
                  final record = provider.splitInto(id);
                  if (record != null) await provider.undoSplit(record.id);
                }
              },
            ),
    ),
  );
}

/// *Undo split…* for the word [vocabId]: picks one of its splits when it has
/// several, asks with [SplitUndoDialog], and undoes it. Returns the split
/// undone, or null.
Future<VocabSplitRecord?> pickAndUndoSplit(
  BuildContext context,
  String vocabId,
) async {
  final provider = context.read<AppProvider>();
  final splits = provider.undoableSplitsOf(vocabId);
  if (splits.isEmpty) return null;
  final record = splits.length == 1
      ? splits.single
      : await showDialog<VocabSplitRecord>(
          context: context,
          builder: (_) => SplitPickerDialog(splits: splits),
        );
  if (record == null || !context.mounted) return null;
  final preview = provider.splitUndoPreview(record);
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => SplitUndoDialog(record: record, preview: preview),
  );
  if (ok != true || !context.mounted) return null;
  // The editor may close when its word is the one removed: say so where
  // it was opened.
  final messenger = record.newId == vocabId
      ? DialogMessenger.parentOf(context)
      : ScaffoldMessenger.of(context);
  final done = await provider.undoSplit(record.id);
  // In place of the snack bar of the split, whose Undo is spent.
  messenger
    ..removeCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          done.found
              ? 'Removed "${record.saved.word}", split off '
                    '"${record.original.word}".'
              : '"${record.saved.word}" was already gone.',
        ),
      ),
    );
  return record;
}

/// Lists the splits of a word, to pick the one to undo.
@visibleForTesting
class SplitPickerDialog extends StatelessWidget {
  const SplitPickerDialog({
    super.key,
    required this.splits,
    this.title = 'Undo which split?',
  });

  final List<VocabSplitRecord> splits;
  final String title;

  @override
  Widget build(BuildContext context) {
    return SimpleDialog(
      title: Text(title),
      children: [
        for (final record in splits)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, record),
            child: Text(record.label),
          ),
      ],
    );
  }
}

/// Asks before undoing [record], saying what goes with the new word.
@visibleForTesting
class SplitUndoDialog extends StatelessWidget {
  const SplitUndoDialog({
    super.key,
    required this.record,
    required this.preview,
  });

  final VocabSplitRecord record;
  final VocabSplitUndoPreview preview;

  /// What undoing removes and keeps, a sentence each.
  @visibleForTesting
  static List<String> consequences(
    VocabSplitRecord record,
    VocabSplitUndoPreview preview,
  ) {
    String examples(int n) => n == 1 ? '1 example' : '$n examples';
    return [
      preview.reviews == 0
          ? 'It has no reviews yet.'
          : 'Its progress (${preview.reviews} '
                '${preview.reviews == 1 ? 'review' : 'reviews'}) is lost.',
      if (preview.edited) 'It was edited since the split; the edits go too.',
      if (preview.examplesRemoved > 0)
        '${examples(preview.examplesRemoved)} added with it '
            '${preview.examplesRemoved == 1 ? 'leaves' : 'leave'} the '
            'Sentence Pool.',
      if (preview.examplesKept > 0)
        '${examples(preview.examplesKept)} it got since '
            '${preview.examplesKept == 1 ? 'stays' : 'stay'} in the Sentence '
            'Pool.',
      if (preview.examplesReturned > 0)
        '${examples(preview.examplesReturned)} moved to it '
            '${preview.examplesReturned == 1 ? 'goes' : 'go'} back to '
            '"${record.original.word}".',
      record.originalUpdate == null
          ? '"${record.original.word}" keeps its meaning and examples.'
          : '"${record.original.word}" gets back its meaning and reading '
                'from before the split, unless edited since.',
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      icon: Icon(Icons.undo, color: theme.colorScheme.error),
      title: Text('Remove "${record.saved.word}"?'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Undoing the split removes the new word '
                '"${record.saved.word} — ${record.saved.meaning}" from every '
                'lesson that has it.',
              ),
              const SizedBox(height: 8),
              for (final line in consequences(record, preview))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('• $line'),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: theme.colorScheme.error,
          ),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Undo split'),
        ),
      ],
    );
  }
}

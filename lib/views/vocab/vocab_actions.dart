/// Reset SRS and Delete for one word, each after asking: shared by a
/// lesson's word list and the word editor's ⋮ menu.
library;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/vocab_item.dart';
import '../../providers/app_provider.dart';

/// Asks, then resets both cards of [vocab] to New, with a snack bar saying
/// so. Completes with true when it was reset.
Future<bool> confirmResetVocabSrs(BuildContext context, VocabItem vocab) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Reset SRS for "${vocab.targetWord}"?'),
      content: const Text(
        'Both card directions will return to New. Review history and intervals will be cleared.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Reset vocabulary'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  await context.read<AppProvider>().resetVocabSrs(vocab);
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Reset SRS progress for "${vocab.targetWord}".')),
    );
  }
  return true;
}

/// Asks, then removes [vocab] from the lesson [lessonId]. Completes with
/// true when it was deleted.
Future<bool> confirmDeleteVocab(
  BuildContext context,
  String lessonId,
  VocabItem vocab,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Delete "${vocab.targetWord}"?'),
      content: const Text(
        'This vocabulary entry will be removed. Its SRS progress will be '
        'reset for any other entries sharing the same vocabulary ID.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(ctx).colorScheme.error,
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Delete vocabulary'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  await context.read<AppProvider>().deleteVocab(lessonId, vocab);
  return true;
}

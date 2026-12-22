/// Reset SRS and Delete for one word, each after asking: shared by a
/// lesson's word list and the word editor's ⋮ menu.
library;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/vocab_item.dart';
import '../../providers/app_provider.dart';
import '../../widgets/lesson/delete_with_leftovers_dialog.dart';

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

/// Asks, then removes [vocab] from the lesson [lessonId], with the sentences
/// only it used unless their box is unticked, and its AI chats if theirs is
/// ticked. Completes with true when it was deleted.
Future<bool> confirmDeleteVocab(
  BuildContext context,
  String lessonId,
  VocabItem vocab,
) async {
  final provider = context.read<AppProvider>();
  final choice = await showDeleteWithLeftoversDialog(
    context,
    title: 'Delete "${vocab.targetWord}"?',
    message:
        'This vocabulary entry will be removed. Copies of this word in other '
        'lessons keep their progress.',
    confirmLabel: 'Delete vocabulary',
    owner: 'this word',
    ofWord: true,
    leftovers: provider.leftoversOfVocab(vocab),
  );
  if (choice == null || !context.mounted) return false;
  await provider.deleteVocab(
    lessonId,
    vocab,
    removeSentences: choice.removeSentences,
    removeChats: choice.removeChats,
  );
  return true;
}

import 'package:material_ui/material_ui.dart';

import '../../services/storage/leftover_data.dart';

/// What [showDeleteWithLeftoversDialog] returns once the person confirms:
/// whether to remove the sentences and AI chats the deletion leaves behind.
typedef LeftoverChoice = ({bool removeSentences, bool removeChats});

/// Confirms deleting a lesson, folder, section or word. When the deletion
/// leaves sentences or AI chats behind ([leftovers]), each kind gets a box to
/// remove it too. The sentences' box starts ticked: they came with what is
/// deleted, so they go with it. The chats' box starts unticked, as they are
/// the person's own (#353). Under each box, a line says what will happen
/// to them as it is ticked now. [owner] names what is deleted in those boxes
/// ("this lesson"); [ofWord] words the chats' box for a single word. Returns
/// null if cancelled.
Future<LeftoverChoice?> showDeleteWithLeftoversDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  required String owner,
  required Leftovers leftovers,
  bool ofWord = false,
}) => showDialog<LeftoverChoice>(
  context: context,
  builder: (_) => _DeleteWithLeftoversDialog(
    title: title,
    message: message,
    confirmLabel: confirmLabel,
    owner: owner,
    leftovers: leftovers,
    ofWord: ofWord,
  ),
);

class _DeleteWithLeftoversDialog extends StatefulWidget {
  const _DeleteWithLeftoversDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.owner,
    required this.leftovers,
    required this.ofWord,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String owner;
  final Leftovers leftovers;
  final bool ofWord;

  @override
  State<_DeleteWithLeftoversDialog> createState() =>
      _DeleteWithLeftoversDialogState();
}

class _DeleteWithLeftoversDialogState
    extends State<_DeleteWithLeftoversDialog> {
  late bool _removeSentences = widget.leftovers.sentenceIds.isNotEmpty;
  bool _removeChats = false;

  @override
  Widget build(BuildContext context) {
    final leftovers = widget.leftovers;
    final sentenceCount = leftovers.sentenceIds.length;
    final chatCount = leftovers.discussionIds.length;
    final comeBack = widget.ofWord
        ? 'the word if you import it'
        : 'the words if you import them';
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.message),
            if (!leftovers.isEmpty) ...[
              const SizedBox(height: 12),
              const Text('Also remove:'),
            ],
            if (sentenceCount > 0)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _removeSentences,
                onChanged: (value) =>
                    setState(() => _removeSentences = value ?? false),
                title: Text(
                  '$sentenceCount '
                  '${sentenceCount == 1 ? 'sentence' : 'sentences'} '
                  'used only by ${widget.owner}',
                ),
                subtitle: Text(
                  '${sentenceCount == 1 ? 'It' : 'They'} will '
                  '${_removeSentences ? 'be deleted from' : 'stay in'} '
                  'the Sentence Pool '
                  '(${formatDataSize(leftovers.sentenceBytes)}).',
                ),
              ),
            if (chatCount > 0)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _removeChats,
                onChanged: (value) =>
                    setState(() => _removeChats = value ?? false),
                title: Text(
                  '$chatCount AI ${chatCount == 1 ? 'chat' : 'chats'} '
                  '${widget.ofWord ? 'about this word' : 'on words in no other lesson'}',
                ),
                subtitle: Text(
                  '${chatCount == 1 ? 'It' : 'They'} will '
                  '${_removeChats ? 'be deleted' : 'stay, and come back with $comeBack again'} '
                  '(${formatDataSize(leftovers.discussionBytes)}).',
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: () => Navigator.pop<LeftoverChoice>(context, (
            removeSentences: _removeSentences,
            removeChats: _removeChats,
          )),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

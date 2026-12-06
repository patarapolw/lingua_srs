import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/app_provider.dart';
import '../services/storage/leftover_data.dart';

/// Settings → Storage → Clean up: lists what deleted lessons and words left
/// behind ([AppProvider.orphanedData]) and the other sentences no word uses
/// ([AppProvider.unlinkedSentences]), with counts and sizes, and removes
/// what the person ticks (#353, #418). Those other sentences start unticked:
/// reviews can still show them. Returns a line saying what was removed, or
/// null if nothing was.
Future<String?> showStorageCleanupDialog(BuildContext context) =>
    showDialog<String>(
      context: context,
      builder: (_) => const _StorageCleanupDialog(),
    );

class _StorageCleanupDialog extends StatefulWidget {
  const _StorageCleanupDialog();

  @override
  State<_StorageCleanupDialog> createState() => _StorageCleanupDialogState();
}

class _StorageCleanupDialogState extends State<_StorageCleanupDialog> {
  late final Leftovers _found = context.read<AppProvider>().orphanedData;
  late final UnlinkedSentences _unlinked = context
      .read<AppProvider>()
      .unlinkedSentences;
  bool _sentences = true;
  bool _chats = true;
  bool _ofLessons = false;
  bool _byHand = false;
  bool _removing = false;

  int get _sentenceCount => _found.sentenceIds.length;
  int get _chatCount => _found.discussionIds.length;
  int get _ofLessonsCount => _unlinked.ofLessons.sentenceIds.length;
  int get _byHandCount => _unlinked.byHand.sentenceIds.length;

  bool get _isEmpty => _found.isEmpty && _unlinked.isEmpty;

  bool get _canRemove =>
      !_removing &&
      ((_sentences && _sentenceCount > 0) ||
          (_chats && _chatCount > 0) ||
          (_ofLessons && _ofLessonsCount > 0) ||
          (_byHand && _byHandCount > 0));

  Future<void> _remove() async {
    setState(() => _removing = true);
    final sentences = _sentences && _sentenceCount > 0;
    final chats = _chats && _chatCount > 0;
    final ofLessons = _ofLessons && _ofLessonsCount > 0;
    final byHand = _byHand && _byHandCount > 0;
    await context.read<AppProvider>().removeOrphanedData(
      sentences: sentences,
      chats: chats,
      unlinkedOfLessons: ofLessons,
      unlinkedByHand: byHand,
    );
    if (!mounted) return;
    final sentenceCount =
        (sentences ? _sentenceCount : 0) +
        (ofLessons ? _ofLessonsCount : 0) +
        (byHand ? _byHandCount : 0);
    final parts = [
      if (sentenceCount > 0) _plural(sentenceCount, 'sentence'),
      if (chats) _plural(_chatCount, 'AI chat'),
    ];
    Navigator.pop(context, 'Removed ${parts.join(' and ')}.');
  }

  Widget _row({
    required bool value,
    required ValueChanged<bool> onChanged,
    required String title,
    required String subtitle,
  }) => CheckboxListTile(
    contentPadding: EdgeInsets.zero,
    controlAffinity: ListTileControlAffinity.leading,
    value: value,
    onChanged: _removing
        ? null
        : (value) => setState(() => onChanged(value ?? false)),
    title: Text(title),
    subtitle: Text(subtitle),
  );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Clean up'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_isEmpty)
              const Text(
                'Nothing to clean up: every sentence is used by a word, and '
                'deleted lessons left no AI chats behind.',
              )
            else
              const Text(
                'Sentences no word uses, and AI chats whose word or lesson '
                'is gone. Removing them cannot be undone.',
              ),
            if (_sentenceCount > 0)
              _row(
                value: _sentences,
                onChanged: (value) => _sentences = value,
                title:
                    '${_plural(_sentenceCount, 'sentence')} of deleted '
                    'lessons',
                subtitle:
                    '${formatDataSize(_found.sentenceBytes)}. No word uses '
                    'them.',
              ),
            if (_ofLessonsCount > 0)
              _row(
                value: _ofLessons,
                onChanged: (value) => _ofLessons = value,
                title:
                    '${_plural(_ofLessonsCount, 'unlinked sentence')} of '
                    'current lessons',
                subtitle:
                    '${formatDataSize(_unlinked.ofLessons.sentenceBytes)}. '
                    '$_stillShown',
              ),
            if (_byHandCount > 0)
              _row(
                value: _byHand,
                onChanged: (value) => _byHand = value,
                title:
                    '${_plural(_byHandCount, 'unlinked sentence')} added by '
                    'hand',
                subtitle:
                    '${formatDataSize(_unlinked.byHand.sentenceBytes)}. '
                    '$_stillShown',
              ),
            if (_chatCount > 0)
              _row(
                value: _chats,
                onChanged: (value) => _chats = value,
                title:
                    '${_plural(_chatCount, 'AI chat')} about deleted words '
                    'or lessons',
                subtitle: formatDataSize(_found.discussionBytes),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _removing ? null : () => Navigator.pop(context),
          child: Text(_isEmpty ? 'Close' : 'Cancel'),
        ),
        if (!_isEmpty)
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: _canRemove ? _remove : null,
            child: const Text('Remove selected'),
          ),
      ],
    );
  }
}

const _stillShown =
    'No word uses them, but a review of a word with no sentences of its own '
    'can show one that contains the word.';

String _plural(int count, String noun) =>
    '$count $noun${count == 1 ? '' : 's'}';

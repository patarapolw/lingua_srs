import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/app_provider.dart';
import '../services/storage/leftover_data.dart';

/// Settings → Storage → Clean up: lists what deleted lessons and words left
/// behind ([AppProvider.orphanedData]), with counts and sizes, and removes
/// what the person ticks (#353). Returns a line saying what was removed, or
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
  bool _sentences = true;
  bool _chats = true;
  bool _removing = false;

  int get _sentenceCount => _found.sentenceIds.length;
  int get _chatCount => _found.discussionIds.length;

  bool get _canRemove =>
      !_removing &&
      ((_sentences && _sentenceCount > 0) || (_chats && _chatCount > 0));

  Future<void> _remove() async {
    setState(() => _removing = true);
    final sentences = _sentences && _sentenceCount > 0;
    final chats = _chats && _chatCount > 0;
    await context.read<AppProvider>().removeOrphanedData(
      sentences: sentences,
      chats: chats,
    );
    if (!mounted) return;
    final parts = [
      if (sentences) _plural(_sentenceCount, 'sentence'),
      if (chats) _plural(_chatCount, 'AI chat'),
    ];
    Navigator.pop(context, 'Removed ${parts.join(' and ')}.');
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Clean up'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_found.isEmpty)
              const Text(
                'Nothing to clean up: deleted lessons left no sentences or '
                'AI chats behind.',
              )
            else
              const Text(
                'Deleted lessons and words left these behind. Removing them '
                'cannot be undone.',
              ),
            if (_sentenceCount > 0)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _sentences,
                onChanged: _removing
                    ? null
                    : (value) => setState(() => _sentences = value ?? false),
                title: Text(
                  '${_plural(_sentenceCount, 'sentence')} of deleted lessons',
                ),
                subtitle: Text(
                  '${formatDataSize(_found.sentenceBytes)}. No word uses '
                  'them; sentences added to the pool by hand are not listed.',
                ),
              ),
            if (_chatCount > 0)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _chats,
                onChanged: _removing
                    ? null
                    : (value) => setState(() => _chats = value ?? false),
                title: Text(
                  '${_plural(_chatCount, 'AI chat')} about deleted words or '
                  'lessons',
                ),
                subtitle: Text(formatDataSize(_found.discussionBytes)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _removing ? null : () => Navigator.pop(context),
          child: Text(_found.isEmpty ? 'Close' : 'Cancel'),
        ),
        if (!_found.isEmpty)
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

String _plural(int count, String noun) =>
    '$count $noun${count == 1 ? '' : 's'}';

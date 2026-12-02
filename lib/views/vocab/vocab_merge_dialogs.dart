/// Manual and AI merge flows, merge history and undo.
library;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/vocab_item.dart';
import '../../models/vocab_merge_record.dart';
import '../../providers/app_provider.dart';
import '../../services/ai/vocab_ai_service.dart';
import '../../services/search/vocab_picker_search.dart';

void showMergeUndoSnackBar(
  ScaffoldMessengerState messenger,
  AppProvider provider,
  List<VocabMergeRecord> records, {
  String? text,
}) {
  if (records.isEmpty) return;
  messenger.showSnackBar(
    SnackBar(
      content: Text(text ?? 'Merged ${records.first.label}'),
      duration: const Duration(seconds: 10),
      // Without this, the action makes it persist and the duration is ignored.
      persist: false,
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () async {
          for (final record in records.reversed) {
            await provider.undoMerge(record.id);
          }
        },
      ),
    ),
  );
}

/// Manual flow: pick the other vocabulary, read the warning, confirm.
/// Returns true if a merge happened.
Future<bool> startManualMerge(
  BuildContext context,
  VocabItem vocab, {
  String? note,
}) async {
  final provider = context.read<AppProvider>();
  final messenger = ScaffoldMessenger.of(context);
  final groups = provider.vocabGroups;
  final current = groups.firstWhere((g) => g.id == vocab.id);

  final other = await showDialog<VocabGroup>(
    context: context,
    builder: (_) => MergePickerDialog(current: current, groups: groups),
  );
  if (other == null || !context.mounted) return false;

  final survivorId = await showDialog<String>(
    context: context,
    builder: (_) => ConfirmMergeDialog(a: current, b: other, note: note),
  );
  if (survivorId == null) return false;

  final absorbedId = survivorId == current.id ? other.id : current.id;
  final record = await provider.mergeVocab(
    survivorId: survivorId,
    absorbedIds: [absorbedId],
  );
  if (record == null) return false;
  showMergeUndoSnackBar(messenger, provider, [record]);
  return true;
}

@visibleForTesting
class MergePickerDialog extends StatefulWidget {
  const MergePickerDialog({required this.current, required this.groups});
  final VocabGroup current;
  final List<VocabGroup> groups;

  @override
  State<MergePickerDialog> createState() => _MergePickerDialogState();
}

class _PickerRow {
  const _PickerRow.header(this.header)
    : group = null,
      matches = const <PickerMatch>{};
  const _PickerRow.item(
    VocabGroup this.group, [
    this.matches = const <PickerMatch>{},
  ]) : header = null;
  final String? header;
  final VocabGroup? group;
  final Set<PickerMatch> matches;
}

String _matchBadge(Set<PickerMatch> matches) {
  const names = {
    PickerMatch.sameKorean: 'same word',
    PickerMatch.similarKorean: 'similar Korean',
    PickerMatch.sameMeaning: 'same meaning',
    PickerMatch.similarMeaning: 'similar meaning',
  };
  return [
    for (final kind in PickerMatch.values)
      if (matches.contains(kind)) names[kind]!,
  ].join(', ');
}

class _MergePickerDialogState extends State<MergePickerDialog> {
  String _query = '';
  late final List<PickerHit> _suggestions = VocabPickerSearch.suggest(
    widget.current,
    widget.groups,
  );

  List<_PickerRow> _rows() {
    if (_query.isNotEmpty) {
      return [
        for (final hit in VocabPickerSearch.search(
          _query,
          widget.current,
          widget.groups,
        ))
          _PickerRow.item(hit.group, hit.matches),
      ];
    }
    final suggested = {for (final h in _suggestions) h.group.id};
    final rest =
        widget.groups
            .where(
              (g) => g.id != widget.current.id && !suggested.contains(g.id),
            )
            .toList()
          ..sort((a, b) => a.label.compareTo(b.label));
    return [
      if (_suggestions.isNotEmpty) const _PickerRow.header('Suggestions'),
      for (final h in _suggestions) _PickerRow.item(h.group, h.matches),
      if (_suggestions.isNotEmpty && rest.isNotEmpty)
        const _PickerRow.header('All other words'),
      for (final g in rest) _PickerRow.item(g),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows();
    return AlertDialog(
      title: Text('Merge "${widget.current.label}" with…'),
      content: SizedBox(
        width: 480,
        height: 420,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search words or meanings',
              ),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: rows.isEmpty
                  ? const Center(child: Text('No matching vocabulary.'))
                  : ListView.builder(
                      itemCount: rows.length,
                      itemBuilder: (_, i) {
                        final row = rows[i];
                        if (row.header != null) {
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                            child: Text(
                              row.header!,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          );
                        }
                        final g = row.group!;
                        final badge = _matchBadge(row.matches);
                        return ListTile(
                          title: Text(g.label),
                          subtitle: Text(
                            '${g.entry.pos} • ${g.lessonTitles.join(', ')} • '
                            '${g.reviews} reviews'
                            '${badge.isEmpty ? '' : ' • $badge'}',
                          ),
                          onTap: () => Navigator.pop(context, g),
                        );
                      },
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
      ],
    );
  }
}

@visibleForTesting
class ConfirmMergeDialog extends StatefulWidget {
  const ConfirmMergeDialog({required this.a, required this.b, this.note});
  final VocabGroup a;
  final VocabGroup b;
  final String? note;

  @override
  State<ConfirmMergeDialog> createState() => _ConfirmMergeDialogState();
}

class _ConfirmMergeDialogState extends State<ConfirmMergeDialog> {
  late String _survivorId = widget.b.reviews > widget.a.reviews
      ? widget.b.id
      : widget.a.id;
  bool _understood = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget option(VocabGroup g) => RadioListTile<String>(
      value: g.id,
      title: Text('Keep progress of ${g.label}'),
      subtitle: Text('${g.reviews} reviews • ${g.lessonTitles.join(', ')}'),
    );
    return AlertDialog(
      icon: Icon(Icons.warning_amber_rounded, color: theme.colorScheme.error),
      title: const Text('Merge these vocabularies?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'They become one vocabulary in every lesson: shared SRS progress, '
              'audio, notes and front hint. Each lesson keeps its own wording.',
            ),
            if (widget.note != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  widget.note!,
                  style: TextStyle(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            const SizedBox(height: 8),
            RadioGroup<String>(
              groupValue: _survivorId,
              onChanged: (v) => setState(() => _survivorId = v ?? _survivorId),
              child: Column(children: [option(widget.a), option(widget.b)]),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _understood,
              onChanged: (v) => setState(() => _understood = v ?? false),
              title: const Text(
                'I understand the other one’s SRS progress and card hints will be discarded '
                '(Undo brings them back).',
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
            backgroundColor: theme.colorScheme.error,
          ),
          onPressed: _understood
              ? () => Navigator.pop(context, _survivorId)
              : null,
          child: const Text('Merge'),
        ),
      ],
    );
  }
}

/// Returns true if something was merged. [scope] limits the suggestions to
/// words spelled like that vocab.
Future<bool?> showAiMergeSuggestions(
  BuildContext context, {
  VocabItem? scope,
}) => showDialog<bool>(
  context: context,
  builder: (_) => _AiMergeDialog(scope: scope),
);

class _AiMergeDialog extends StatefulWidget {
  const _AiMergeDialog({this.scope});
  final VocabItem? scope;
  @override
  State<_AiMergeDialog> createState() => _AiMergeDialogState();
}

class _AiMergeDialogState extends State<_AiMergeDialog> {
  List<VocabMergeSuggestion>? _suggestions;
  final _selected = <int>{};
  String? _error;
  bool _merging = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    final provider = context.read<AppProvider>();
    setState(() {
      _suggestions = null;
      _error = null;
      _selected.clear();
    });
    try {
      final result = widget.scope == null
          ? await provider.suggestVocabMerges()
          : await provider.suggestMergesForVocab(widget.scope!);
      if (mounted) setState(() => _suggestions = result);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  Future<void> _mergeSelected() async {
    final provider = context.read<AppProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final chosen = [
      for (final i in _selected.toList()..sort()) _suggestions![i],
    ];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(
          Icons.warning_amber_rounded,
          color: Theme.of(ctx).colorScheme.error,
        ),
        title: Text('Merge ${chosen.length} vocabulary group(s)?'),
        content: const Text(
          'Merged words share SRS progress, audio, notes and hint. The progress '
          'of the entries merged away is discarded. You can undo from the merge '
          'history.',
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
            child: Text('Merge ${chosen.length}'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _merging = true);
    final records = <VocabMergeRecord>[];
    for (final s in chosen) {
      final record = await provider.mergeVocab(
        survivorId: s.keepId,
        absorbedIds: s.mergeIds,
        source: 'ai',
        reason: s.reason,
      );
      if (record != null) records.add(record);
    }
    navigator.pop(true);
    showMergeUndoSnackBar(
      messenger,
      provider,
      records,
      text: 'Merged ${records.length} group(s).',
    );
  }

  @override
  Widget build(BuildContext context) {
    final byId = {
      for (final g in context.read<AppProvider>().vocabGroups) g.id: g,
    };
    String label(String id) => byId[id]?.label ?? id;
    final suggestions = _suggestions;

    Widget body;
    if (_error != null) {
      body = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          TextButton(onPressed: _load, child: const Text('Retry')),
        ],
      );
    } else if (suggestions == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (suggestions.isEmpty) {
      body = const Center(child: Text('No duplicate vocabulary found.'));
    } else {
      body = ListView.builder(
        itemCount: suggestions.length,
        itemBuilder: (_, i) {
          final s = suggestions[i];
          return CheckboxListTile(
            value: _selected.contains(i),
            onChanged: _merging
                ? null
                : (v) => setState(
                    () => v == true ? _selected.add(i) : _selected.remove(i),
                  ),
            title: Text('Keep ${label(s.keepId)}'),
            subtitle: Text(
              'Merge: ${s.mergeIds.map(label).join('; ')}'
              '${s.reason.isEmpty ? '' : '\n${s.reason}'}',
            ),
          );
        },
      );
    }

    return AlertDialog(
      title: Text(
        widget.scope == null
            ? 'AI merge suggestions'
            : 'AI merge suggestions for ${widget.scope!.targetWord}',
      ),
      content: SizedBox(width: 520, height: 420, child: body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Close'),
        ),
        FilledButton(
          onPressed: _selected.isEmpty || _merging ? null : _mergeSelected,
          child: Text('Merge selected (${_selected.length})'),
        ),
      ],
    );
  }
}

/// What was picked from Find duplicates' own ⋮ menu.
enum _MoreMergeChoice { undo, ai }

/// Find duplicates, from the lessons screen's ⋮ menu (named like the
/// dialog it opens): pick a likely pair, or search for a word and pick what to
/// merge it with; then confirm, as when merging from a word's editor. Its
/// own ⋮ menu offers Undo last merge and Suggest merges with AI.
/// Returns true if something was merged.
Future<bool> showSuggestMerges(BuildContext context) async {
  final provider = context.read<AppProvider>();
  final picked = await showDialog<Object>(
    context: context,
    builder: (_) => DuplicateMergesDialog(groups: provider.vocabGroups),
  );
  if (picked == null || !context.mounted) return false;
  final messenger = ScaffoldMessenger.of(context);
  if (picked == _MoreMergeChoice.undo) {
    final merge = provider.lastMerge;
    if (merge == null) return false;
    final result = await provider.undoMerge(merge.id);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          result.missing == 0
              ? 'Merge undone: ${merge.label}'
              : 'Restored ${result.restored}; '
                    '${result.missing} entries were deleted or changed.',
        ),
      ),
    );
    return false;
  }
  if (picked == _MoreMergeChoice.ai) {
    return await showAiMergeSuggestions(context) ?? false;
  }
  if (picked is VocabGroup) return startManualMerge(context, picked.entry);
  if (picked is! DuplicatePair) return false;

  final survivorId = await showDialog<String>(
    context: context,
    builder: (_) => ConfirmMergeDialog(a: picked.a, b: picked.b),
  );
  if (survivorId == null) return false;
  final absorbedId = survivorId == picked.a.id ? picked.b.id : picked.a.id;
  final record = await provider.mergeVocab(
    survivorId: survivorId,
    absorbedIds: [absorbedId],
  );
  if (record == null) return false;
  showMergeUndoSnackBar(messenger, provider, [record]);
  return true;
}

/// Likely duplicate pairs across the collection; typing searches every word
/// instead. Pops with the [DuplicatePair] or the [VocabGroup] picked, or
/// with what was picked from its ⋮ menu.
@visibleForTesting
class DuplicateMergesDialog extends StatefulWidget {
  const DuplicateMergesDialog({super.key, required this.groups});
  final List<VocabGroup> groups;

  @override
  State<DuplicateMergesDialog> createState() => _DuplicateMergesDialogState();
}

class _DuplicateMergesDialogState extends State<DuplicateMergesDialog> {
  String _query = '';
  List<DuplicatePair>? _pairs;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _findPairs();
  }

  Future<void> _findPairs() async {
    setState(() => _error = null);
    try {
      final pairs = await VocabPickerSearch.likelyDuplicatesInBackground(
        widget.groups,
      );
      if (mounted) setState(() => _pairs = pairs);
    } catch (error) {
      // Never leave the spinner turning: say so, and offer to try again.
      if (mounted) setState(() => _error = error);
    }
  }

  Widget _pairList() {
    final pairs = _pairs;
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Could not look for duplicates: $_error',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
              textAlign: TextAlign.center,
            ),
            TextButton(onPressed: _findPairs, child: const Text('Retry')),
          ],
        ),
      );
    }
    if (pairs == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (pairs.isEmpty) {
      return const Center(
        child: Text('No likely duplicates. Search for a word instead.'),
      );
    }
    return ListView.builder(
      itemCount: pairs.length,
      itemBuilder: (_, i) {
        final pair = pairs[i];
        return ListTile(
          title: Text(pair.a.label),
          subtitle: Text('${pair.b.label}\n${_matchBadge(pair.matches)}'),
          isThreeLine: true,
          trailing: const Icon(Icons.merge_type),
          onTap: () => Navigator.pop(context, pair),
        );
      },
    );
  }

  Widget _searchList() {
    final hits = VocabPickerSearch.searchAll(_query, widget.groups);
    if (hits.isEmpty) {
      return const Center(child: Text('No matching vocabulary.'));
    }
    return ListView.builder(
      itemCount: hits.length,
      itemBuilder: (_, i) {
        final g = hits[i];
        return ListTile(
          title: Text(g.label),
          subtitle: Text(
            '${g.entry.pos} • ${g.lessonTitles.join(', ')} • '
            '${g.reviews} reviews',
          ),
          onTap: () => Navigator.pop(context, g),
        );
      },
    );
  }

  /// Undo last merge and Suggest merges with AI. The dialog pops with the
  /// pick, for [showSuggestMerges] to act on.
  Widget _moreMenu() {
    final provider = context.watch<AppProvider>();
    final lastMerge = provider.lastMerge;
    // Titles only: the undo snack bar names the merge, and a disabled AI
    // item matches the other AI buttons without a key.
    return PopupMenuButton<_MoreMergeChoice>(
      tooltip: 'More merge options',
      icon: const Icon(Icons.more_vert),
      onSelected: (choice) => Navigator.pop(context, choice),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: _MoreMergeChoice.undo,
          enabled: lastMerge != null,
          child: ListTile(
            leading: const Icon(Icons.undo),
            title: const Text('Undo last merge'),
            enabled: lastMerge != null,
            contentPadding: EdgeInsets.zero,
          ),
        ),
        // Hidden with the other AI features when they are turned off.
        if (provider.showAi)
          PopupMenuItem(
            value: _MoreMergeChoice.ai,
            enabled: provider.canUseAi,
            child: ListTile(
              leading: const Icon(Icons.auto_awesome),
              title: const Text('Suggest with AI'),
              enabled: provider.canUseAi,
              contentPadding: EdgeInsets.zero,
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // On a phone, use most of the screen, and don't pop the keyboard up
    // over the likely pairs before anyone asks to search.
    final compact = MediaQuery.sizeOf(context).width < 600;
    return AlertDialog(
      insetPadding: compact
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 24)
          : null,
      contentPadding: compact ? const EdgeInsets.fromLTRB(16, 12, 16, 0) : null,
      titlePadding: compact ? const EdgeInsets.fromLTRB(24, 16, 8, 0) : null,
      title: Row(
        children: [
          const Expanded(child: Text('Find duplicates')),
          _moreMenu(),
        ],
      ),
      content: SizedBox(
        width: compact ? double.maxFinite : 520,
        // AlertDialog shrinks this to what fits, keyboard included.
        height: compact ? double.maxFinite : 440,
        child: Column(
          children: [
            TextField(
              autofocus: !compact,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search words or meanings',
              ),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
            const SizedBox(height: 8),
            Expanded(child: _query.isEmpty ? _pairList() : _searchList()),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}

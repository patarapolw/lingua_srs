/// Manual and AI merge flows, merge history and undo.
library;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/vocab_item.dart';
import '../../models/vocab_merge_record.dart';
import '../../models/vocab_merge_set.dart';
import '../../providers/app_provider.dart';
import '../../services/ai/vocab_ai_service.dart';
import '../../services/lesson/import_duplicates.dart';
import '../../services/search/vocab_picker_search.dart';
import '../../widgets/dialog_messenger.dart';
import '../ai/ai_error_notice.dart';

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

/// Manual flow: tick the other vocabularies, read the warning, confirm.
/// Returns true if a merge happened.
Future<bool> startManualMerge(
  BuildContext context,
  VocabItem vocab, {
  String? note,
}) async {
  final provider = context.read<AppProvider>();
  final groups = provider.vocabGroups;
  final current = groups.firstWhere((g) => g.id == vocab.id);

  final others = await showDialog<List<VocabGroup>>(
    context: context,
    builder: (_) => MergePickerDialog(current: current, groups: groups),
  );
  if (others == null || others.isEmpty || !context.mounted) return false;
  return confirmAndMerge(context, [
    VocabMergeSet([current, ...others]),
  ], note: note);
}

/// Asks [ConfirmMergeDialog] which word of each set survives, merges every
/// set, and offers one Undo for them all. Returns true if anything merged.
@visibleForTesting
Future<bool> confirmAndMerge(
  BuildContext context,
  List<VocabMergeSet> sets, {
  String? note,
}) async {
  if (sets.isEmpty) return false;
  final provider = context.read<AppProvider>();
  // Opened from the word editor, which closes after a merge: the Undo goes
  // where the editor was opened.
  final messenger = DialogMessenger.parentOf(context);
  final survivors = await showDialog<List<String>>(
    context: context,
    builder: (_) => ConfirmMergeDialog(sets: sets, note: note),
  );
  if (survivors == null) return false;

  final records = <VocabMergeRecord>[];
  for (var i = 0; i < sets.length; i++) {
    final record = await provider.mergeVocab(
      survivorId: survivors[i],
      absorbedIds: sets[i].absorbedIds(survivors[i]),
    );
    if (record != null) records.add(record);
  }
  if (records.isEmpty) return false;
  showMergeUndoSnackBar(
    messenger,
    provider,
    records,
    text: records.length == 1 ? null : 'Merged ${records.length} groups.',
  );
  return true;
}

/// Picks the words to merge into [current]: tick any number, then
/// Merge selected. Pops with the ticked [VocabGroup]s, in the order ticked.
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
    PickerMatch.sameWord: 'same word',
    PickerMatch.similarWord: 'similar word',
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

  /// Ticked words by id, in the order ticked. Kept while the search changes.
  final _picked = <String, VocabGroup>{};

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

  void _toggle(VocabGroup g, bool? on) => setState(() {
    if (on ?? false) {
      _picked[g.id] = g;
    } else {
      _picked.remove(g.id);
    }
  });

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
                        return CheckboxListTile(
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _picked.containsKey(g.id),
                          onChanged: (on) => _toggle(g, on),
                          title: Text(g.label),
                          subtitle: Text(
                            '${g.entry.pos} • ${g.lessonTitles.join(', ')} • '
                            '${g.reviews} reviews'
                            '${badge.isEmpty ? '' : ' • $badge'}',
                          ),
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
        FilledButton(
          onPressed: _picked.isEmpty
              ? null
              : () => Navigator.pop(context, _picked.values.toList()),
          child: Text('Merge selected (${_picked.length})'),
        ),
      ],
    );
  }
}

/// The warning before a merge, for one set of words or a batch of them.
/// Pops with the id of the survivor of each set, in order.
///
/// A set only asks whose progress to keep when two or more of its words
/// have reviews; otherwise it says which one is kept. With two or more such
/// choices, "Resolve the rest automatically" keeps the most reviewed word
/// in every set whose choice wasn't touched, and hides those choices.
@visibleForTesting
class ConfirmMergeDialog extends StatefulWidget {
  const ConfirmMergeDialog({super.key, required this.sets, this.note});

  ConfirmMergeDialog.pair({
    super.key,
    required VocabGroup a,
    required VocabGroup b,
    this.note,
  }) : sets = [
         VocabMergeSet([a, b]),
       ];

  final List<VocabMergeSet> sets;
  final String? note;

  @override
  State<ConfirmMergeDialog> createState() => _ConfirmMergeDialogState();
}

class _ConfirmMergeDialogState extends State<ConfirmMergeDialog> {
  late final List<String> _survivors = [
    for (final set in widget.sets) set.defaultSurvivor.id,
  ];

  /// Sets whose survivor was picked by hand.
  final _touched = <int>{};
  bool _autoResolve = false;
  bool _understood = false;

  int get _choices => widget.sets.where((s) => s.needsChoice).length;

  /// Whether set [i] shows its radio list.
  bool _asks(int i) =>
      widget.sets[i].needsChoice && (!_autoResolve || _touched.contains(i));

  String _survivorOf(int i) => _asks(i) || !widget.sets[i].needsChoice
      ? _survivors[i]
      : widget.sets[i].defaultSurvivor.id;

  Widget _choice(int i) {
    final set = widget.sets[i];
    final unreviewed = [
      for (final word in set.words)
        if (word.reviews == 0) word.label,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RadioGroup<String>(
          groupValue: _survivors[i],
          onChanged: (v) => setState(() {
            _survivors[i] = v ?? _survivors[i];
            _touched.add(i);
          }),
          child: Column(
            children: [
              for (final g in set.reviewed)
                RadioListTile<String>(
                  value: g.id,
                  title: Text('Keep progress of ${g.label}'),
                  subtitle: Text(
                    '${g.reviews} reviews • ${g.lessonTitles.join(', ')}',
                  ),
                ),
            ],
          ),
        ),
        if (unreviewed.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'Also merged, no reviews: ${unreviewed.join('; ')}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }

  /// What happens to set [i] when nobody has to choose.
  Widget _summary(int i) {
    final set = widget.sets[i];
    final survivorId = _survivorOf(i);
    final survivor = set.words.firstWhere((w) => w.id == survivorId);
    return ListTile(
      leading: const Icon(Icons.merge_type),
      title: Text('Keep progress of ${survivor.label}'),
      subtitle: Text(
        '${survivor.reviews} reviews • '
        'merges ${set.words.where((w) => w.id != survivorId).map((w) => w.label).join('; ')}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sets = widget.sets;
    final single = sets.length == 1;
    final others = single && sets.single.words.length == 2
        ? 'the other one’s'
        : 'the others’';
    return AlertDialog(
      icon: Icon(Icons.warning_amber_rounded, color: theme.colorScheme.error),
      title: Text(
        single ? 'Merge these vocabularies?' : 'Merge ${sets.length} groups?',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${single ? 'They become' : 'Each group becomes'} one '
              'vocabulary in every lesson: shared SRS progress, audio, notes '
              'and front hint. Each lesson keeps its own wording.',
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
            if (_choices >= 2)
              CheckboxListTile(
                key: const ValueKey('merge-auto-resolve'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _autoResolve,
                onChanged: (v) => setState(() => _autoResolve = v ?? false),
                title: const Text(
                  'Resolve the rest automatically (keep the one with most '
                  'reviews)',
                ),
              ),
            for (var i = 0; i < sets.length; i++) ...[
              if (i > 0) const Divider(),
              _asks(i) ? _choice(i) : _summary(i),
            ],
            CheckboxListTile(
              key: const ValueKey('merge-understood'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _understood,
              onChanged: (v) => setState(() => _understood = v ?? false),
              title: Text(
                'I understand $others SRS progress and card hints will be '
                'discarded (Undo brings them back).',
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
              ? () => Navigator.pop(context, [
                  for (var i = 0; i < sets.length; i++) _survivorOf(i),
                ])
              : null,
          child: Text(single ? 'Merge' : 'Merge ${sets.length}'),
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
  Object? _error;
  bool _merging = false;

  /// What the search could not check, and why: listed with the suggestions
  /// it did find, with a Retry that asks only about these words.
  VocabMergeSearch _left = const VocabMergeSearch();
  bool _checkingRest = false;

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
      _left = const VocabMergeSearch();
      _selected.clear();
    });
    try {
      final result = switch (widget.scope) {
        final scope? => VocabMergeSearch(
          suggestions: await provider.suggestMergesForVocab(scope),
        ),
        null => await provider.suggestVocabMerges(),
      };
      if (!mounted) return;
      setState(() {
        _suggestions = result.suggestions;
        _left = result;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  /// Asks about the words left unchecked, and adds what it finds after the
  /// suggestions already listed, whose ticks stay.
  Future<void> _checkRest() async {
    final left = _left.unchecked;
    setState(() => _checkingRest = true);
    var result = _left;
    try {
      result = await context.read<AppProvider>().suggestVocabMerges(only: left);
      if (mounted) _suggestions = [..._suggestions!, ...result.suggestions];
    } catch (error) {
      result = VocabMergeSearch(unchecked: left, error: error);
    }
    if (!mounted) return;
    setState(() {
      _left = result;
      _checkingRest = false;
    });
  }

  /// Says how many words were not checked, above the suggestions.
  Widget _leftNotice(Object error) {
    final words = _left.uncheckedWords;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: _checkingRest
          ? const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          : AiErrorNotice(
              prefix: '$words words could not be checked: ',
              error: error,
              onRetry: _merging ? null : _checkRest,
            ),
    );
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
    if (_error case final error?) {
      body = AiErrorNotice(error: error, onRetry: _load);
    } else if (suggestions == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (suggestions.isEmpty && _left.error == null) {
      body = const Center(child: Text('No duplicate vocabulary found.'));
    } else {
      final notice = switch (_left.error) {
        final error? => _leftNotice(error),
        null => null,
      };
      final before = notice == null ? 0 : 1;
      body = ListView.builder(
        itemCount: suggestions.length + before,
        itemBuilder: (_, index) {
          if (notice != null && index == 0) return notice;
          final i = index - before;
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
/// dialog it opens): tick likely pairs, or search for a word and pick what to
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
  if (picked is! List<DuplicatePair>) return false;
  return confirmAndMerge(
    context,
    VocabMergeSet.fromPairs([for (final pair in picked) (pair.a, pair.b)]),
  );
}

/// Before an import, shows the words to import that are words already
/// there ([AppProvider.duplicatesBeforeImport], #501), every pair ticked:
/// the ticked pairs are merged once imported. Each set keeps the progress
/// of its word with reviews, or of the word there before when neither has
/// any; only when two words have reviews does [ConfirmMergeDialog] ask
/// whose to keep, as Find duplicates does, and Cancel there goes back to
/// the list, ticks kept. Returns the merges to make once imported: none
/// when [pairs] is empty or nothing is ticked, or null to go back without
/// importing.
Future<List<({String survivorId, List<String> absorbedIds})>?>
askImportDuplicates(BuildContext context, List<ImportDuplicate> pairs) async {
  if (pairs.isEmpty) return const [];
  Set<int>? ticked;
  while (true) {
    final picked = await showDialog<Set<int>>(
      context: context,
      builder: (_) => ImportDuplicatesDialog(pairs: pairs, ticked: ticked),
    );
    if (picked == null || !context.mounted) return null;
    if (picked.isEmpty) return const [];
    ticked = picked;
    // The word there before first: when neither has reviews, the first is
    // kept, and a saved word keeps its id, its links and its chats.
    final sets = VocabMergeSet.fromPairs([
      for (final i in picked.toList()..sort())
        (pairs[i].other, pairs[i].incoming),
    ]);
    final List<String> survivors;
    if (sets.any((set) => set.needsChoice)) {
      final chosen = await showDialog<List<String>>(
        context: context,
        builder: (_) => ConfirmMergeDialog(
          sets: sets,
          note: 'Nothing is saved yet: the words are merged once imported.',
        ),
      );
      if (!context.mounted) return null;
      if (chosen == null) continue;
      survivors = chosen;
    } else {
      survivors = [for (final set in sets) set.defaultSurvivor.id];
    }
    return [
      for (var i = 0; i < sets.length; i++)
        (
          survivorId: survivors[i],
          absorbedIds: sets[i].absorbedIds(survivors[i]),
        ),
    ];
  }
}

/// The words about to be imported that are words already there, or each
/// other: the same word, reading and meaning. Each is listed over the word
/// it is, ticked to merge them as they are imported. Pops with the indexes
/// of the ticked pairs (empty to import every word as a word of its own),
/// or null to go back without importing.
@visibleForTesting
class ImportDuplicatesDialog extends StatefulWidget {
  const ImportDuplicatesDialog({super.key, required this.pairs, this.ticked});

  final List<ImportDuplicate> pairs;

  /// The pairs ticked when it opens: all of them when null.
  final Set<int>? ticked;

  @override
  State<ImportDuplicatesDialog> createState() => _ImportDuplicatesDialogState();
}

class _ImportDuplicatesDialogState extends State<ImportDuplicatesDialog> {
  late final _selected = {
    ...widget.ticked ?? {for (var i = 0; i < widget.pairs.length; i++) i},
  };

  @override
  Widget build(BuildContext context) {
    final pairs = widget.pairs;
    final words = {for (final pair in pairs) pair.incoming.id}.length;
    final compact = MediaQuery.sizeOf(context).width < 600;
    return AlertDialog(
      insetPadding: compact
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 24)
          : null,
      contentPadding: compact ? const EdgeInsets.fromLTRB(16, 12, 16, 0) : null,
      title: const Text('Duplicate words'),
      content: SizedBox(
        width: compact ? double.maxFinite : 520,
        height: compact ? double.maxFinite : 440,
        // The text scrolls with the pairs, so a phone's large text still
        // leaves room for them.
        child: ListView.builder(
          itemCount: pairs.length + 1,
          itemBuilder: (_, index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  '${words == 1 ? 'A word to import has' : '$words words to '
                            'import have'} the same word, reading and meaning '
                  'as a word you have, or as another word to import. Each '
                  'ticked pair becomes one word, with one card, as it is '
                  'imported. Untick a pair to keep both.',
                ),
              );
            }
            final i = index - 1;
            final pair = pairs[i];
            return CheckboxListTile(
              controlAffinity: ListTileControlAffinity.leading,
              value: _selected.contains(i),
              onChanged: (on) => setState(
                () => on ?? false ? _selected.add(i) : _selected.remove(i),
              ),
              title: Text(_wordLabel(pair.incoming)),
              subtitle: Text(
                'Same as ${_wordLabel(pair.other)}\n'
                'in ${pair.other.lessonTitles.join(', ')}',
              ),
              isThreeLine: true,
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Back'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, {..._selected}),
          child: Text(
            _selected.isEmpty
                ? 'Import'
                : 'Import and merge (${_selected.length})',
          ),
        ),
      ],
    );
  }
}

/// [group]'s word, with its reading when it has one, and its meaning.
String _wordLabel(VocabGroup group) {
  final entry = group.entry;
  final reading = entry.reading.trim();
  return '${entry.targetWord}${reading.isEmpty ? '' : ' ($reading)'}'
      ' — ${entry.translation}';
}

/// Likely duplicate pairs across the collection; typing searches every word
/// instead. Pops with the ticked [DuplicatePair]s, the [VocabGroup]
/// searched and tapped, or what was picked from its ⋮ menu.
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

  /// Ticked pairs, by index in [_pairs]. Kept while searching.
  final _selected = <int>{};

  @override
  void initState() {
    super.initState();
    _findPairs();
  }

  Future<void> _findPairs() async {
    setState(() {
      _error = null;
      _selected.clear();
    });
    try {
      final pairs = await VocabPickerSearch.likelyDuplicatesInBackground(
        widget.groups,
      );
      if (!mounted) return;
      // Words split apart (#478) are not offered to merge back.
      final provider = context.read<AppProvider>();
      setState(
        () => _pairs = [
          for (final pair in pairs)
            if (!provider.isSplitPair(pair.a.id, pair.b.id)) pair,
        ],
      );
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
        return CheckboxListTile(
          controlAffinity: ListTileControlAffinity.leading,
          value: _selected.contains(i),
          onChanged: (on) => setState(
            () => on ?? false ? _selected.add(i) : _selected.remove(i),
          ),
          title: Text(pair.a.label),
          subtitle: Text('${pair.b.label}\n${_matchBadge(pair.matches)}'),
          isThreeLine: true,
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
        FilledButton(
          onPressed: _selected.isEmpty
              ? null
              : () => Navigator.pop(context, <DuplicatePair>[
                  for (final i in _selected.toList()..sort()) _pairs![i],
                ]),
          child: Text('Merge selected (${_selected.length})'),
        ),
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../widgets/card_direction_chip.dart';
import '../../widgets/language_selector.dart';
import '../../widgets/lesson/delete_with_leftovers_dialog.dart';
import '../../models/lesson.dart';
import '../../models/vocab_merge_record.dart';
import '../../providers/app_provider.dart';
import '../../services/search/vocab_pool_search.dart';
import '../../widgets/swipe_actions.dart';
import 'vocab_edit_dialog.dart';

/// Every distinct vocabulary across all lessons, searchable in Korean and
/// English. Words shared by several lessons show once.
class VocabPoolView extends StatefulWidget {
  const VocabPoolView({super.key});

  @override
  State<VocabPoolView> createState() => _VocabPoolViewState();
}

class _VocabPoolViewState extends State<VocabPoolView> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _filter = '';
  String? _pos;

  /// Only words with a suspended card, the latest suspended first.
  bool _suspendedOnly = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  /// The lesson [group]'s entry is in.
  Lesson? _lessonOf(AppProvider provider, VocabGroup group) {
    for (final lesson in provider.lessons) {
      if (lesson.vocabularies.contains(group.entry)) return lesson;
    }
    return null;
  }

  void _edit(AppProvider provider, VocabGroup group) {
    VocabEditDialog.show(
      context,
      group.entry,
      lessonId: _lessonOf(provider, group)?.id,
    );
  }

  Future<void> _confirmDelete(AppProvider provider, VocabGroup group) async {
    final vocab = group.entry;
    final titles = group.lessonTitles;
    final choice = await showDeleteWithLeftoversDialog(
      context,
      title: 'Delete "${vocab.targetWord}"?',
      message:
          'It will be removed from '
          '${titles.length == 1 ? 'this lesson' : 'all of these lessons'}'
          ' and its SRS progress lost:\n\n'
          '${titles.map((title) => '• $title').join('\n')}',
      confirmLabel: 'Delete',
      owner: 'this word',
      ofWord: true,
      leftovers: provider.leftoversOfVocabEverywhere(vocab),
    );
    if (choice == null) return;
    await provider.deleteVocabEverywhere(
      vocab,
      removeSentences: choice.removeSentences,
      removeChats: choice.removeChats,
    );
  }

  Widget _directionChips(AppProvider provider, VocabGroup group) {
    final lesson = _lessonOf(provider, group);
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final card in group.entry.cards)
          CardDirectionChip(
            vocab: group.entry,
            direction: card.direction,
            name: Lesson.cardLabelOf(lesson, card.direction),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final theme = Theme.of(context);

    final groups = provider.vocabGroups;
    final posOptions = VocabPoolSearch.posOptions(groups);
    // The selected part of speech can disappear after an edit or a merge.
    final selectedPos = posOptions.contains(_pos) ? _pos : null;
    final suspendedCount = groups.where(VocabPoolSearch.isSuspended).length;
    // Unsuspending the last card leaves the filter on, showing none, until
    // it is turned off.
    final filtered = VocabPoolSearch.search(
      _filter,
      groups,
      pos: selectedPos,
      suspendedOnly: _suspendedOnly,
    );
    final isFiltered =
        _filter.isNotEmpty || selectedPos != null || _suspendedOnly;

    // On a narrow screen the search box takes the whole width, so its hint is
    // never cut, and the count becomes a caption line under it.
    final narrow = MediaQuery.sizeOf(context).width < 700;
    final searchField = TextField(
      controller: _searchCtrl,
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.search),
        hintText: 'Search words or meanings',
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 10,
        ),
        suffixIcon: _filter.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.clear),
                tooltip: 'Clear search',
                onPressed: () {
                  _searchCtrl.clear();
                  setState(() => _filter = '');
                },
              )
            : null,
      ),
      onChanged: (val) => setState(() => _filter = val.trim()),
    );
    final countLabel =
        '${isFiltered ? '${filtered.length} of ' : ''}'
        '${groups.length} ${groups.length == 1 ? 'word' : 'words'}';
    final countChip = Chip(
      avatar: const Icon(Icons.translate, size: 18),
      label: Text(countLabel),
    );

    final posChips = [
      if (suspendedCount > 0 || _suspendedOnly)
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: FilterChip(
            avatar: const Icon(Icons.pause_circle_outline, size: 18),
            label: Text('Suspended ($suspendedCount)'),
            tooltip: 'Words with a suspended card, the latest first',
            selected: _suspendedOnly,
            onSelected: (on) => setState(() => _suspendedOnly = on),
          ),
        ),
      if (posOptions.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: FilterChip(
            label: const Text('All'),
            selected: selectedPos == null,
            onSelected: (_) => setState(() => _pos = null),
          ),
        ),
      for (final pos in posOptions)
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: FilterChip(
            label: Text(
              VocabPoolSearch.posLabel(
                pos,
                language: groups.isEmpty ? '' : groups.first.language,
              ),
            ),
            selected: selectedPos == pos,
            onSelected: (_) => setState(() => _pos = pos),
          ),
        ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Vocab Pool'),
        actions: const [LanguageSelector()],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: narrow
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      searchField,
                      Padding(
                        padding: const EdgeInsets.only(top: 6, left: 4),
                        child: Text(
                          countLabel,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.outline,
                          ),
                        ),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(child: searchField),
                      const SizedBox(width: 16),
                      countChip,
                    ],
                  ),
          ),
          if (posChips.isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: posChips,
              ),
            ),
          const Divider(),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.translate,
                          size: 64,
                          color: theme.colorScheme.outline,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          groups.isEmpty
                              ? 'The Vocab Pool is currently empty.'
                              : _suspendedOnly && suspendedCount == 0
                              ? 'No card is suspended.'
                              : 'No vocabulary matched your query.',
                          style: theme.textTheme.titleMedium,
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    itemCount: filtered.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final group = filtered[index];
                      final entry = group.entry;
                      final actions = [
                        SwipeAction(
                          label: 'Delete',
                          icon: Icons.delete_outline,
                          semanticLabel: 'Delete word',
                          onPressed: () => _confirmDelete(provider, group),
                        ),
                      ];
                      return SwipeActions(
                        key: ValueKey('vocab-pool-swipe-${group.id}'),
                        margin: const EdgeInsets.all(4),
                        actions: actions,
                        child: Card(
                          key: ValueKey('vocab-pool-${group.id}'),
                          elevation: 1,
                          clipBehavior: Clip.antiAlias,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: InkWell(
                                  onTap: () => _edit(provider, group),
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          entry.targetWord,
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          entry.translation,
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                color: theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 4,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            if (entry.pos.trim().isNotEmpty)
                                              Badge(
                                                label: Text(
                                                  VocabPoolSearch.posLabel(
                                                    entry.pos,
                                                    language: group.language,
                                                  ),
                                                ),
                                                backgroundColor: theme
                                                    .colorScheme
                                                    .secondaryContainer,
                                                textColor: theme
                                                    .colorScheme
                                                    .onSecondaryContainer,
                                              ),
                                            Text(
                                              group.lessonTitles.join(' · '),
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color: theme
                                                        .colorScheme
                                                        .outline,
                                                  ),
                                            ),
                                          ],
                                        ),
                                        // Which cards are suspended, and a
                                        // tap to unsuspend them.
                                        if (_suspendedOnly) ...[
                                          const SizedBox(height: 8),
                                          _directionChips(provider, group),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(
                                  top: 4,
                                  right: 4,
                                ),
                                child: SwipeActionsMenu(actions: actions),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

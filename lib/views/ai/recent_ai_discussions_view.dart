/// Recent Discussions tab, with search.
library;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../widgets/language_selector.dart';
import '../../providers/app_provider.dart';
import '../../services/ai/ai_discussion_search.dart';
import '../../widgets/emphasis_text.dart';
import '../../widgets/swipe_actions.dart';
import 'ai_discussion_dialog.dart';

class RecentAiDiscussionsView extends StatefulWidget {
  const RecentAiDiscussionsView({super.key});

  @override
  State<RecentAiDiscussionsView> createState() =>
      _RecentAiDiscussionsViewState();
}

class _RecentAiDiscussionsViewState extends State<RecentAiDiscussionsView> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _setQuery(String query) => setState(() => _query = query);

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final saved = provider.activeAiDiscussionSummaries;
    final discussions = AiDiscussionSearch.search(_query, saved);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Recent Discussions'),
        actions: const [LanguageSelector()],
      ),
      body: provider.isLoading
          ? const Center(child: CircularProgressIndicator())
          : saved.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.forum_outlined,
                      size: 48,
                      color: Theme.of(context).colorScheme.outline,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No discussions yet',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Ask AI about a vocabulary word while studying to start a discussion.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: TextField(
                    controller: _searchController,
                    onChanged: _setQuery,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Search vocab, sentences or answers',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _searchController.clear();
                                _setQuery('');
                              },
                            ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: discussions.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'No discussions match "${_query.trim()}".',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: discussions.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final discussion = discussions[index];
                            return _DiscussionCard(
                              discussion: discussion,
                              onDelete: () =>
                                  _deleteDiscussion(context, discussion),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }

  Future<void> _deleteDiscussion(
    BuildContext context,
    AiDiscussionSummary discussion,
  ) async {
    try {
      await context.read<AppProvider>().deleteAiDiscussion(discussion.id);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete discussion: $error')),
      );
    }
  }
}

class _DiscussionCard extends StatelessWidget {
  const _DiscussionCard({required this.discussion, required this.onDelete});

  final AiDiscussionSummary discussion;
  final Future<void> Function() onDelete;

  Future<void> _confirmDelete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this discussion?'),
        content: Text(
          'The saved AI conversation about "${discussion.title}" '
          'will be permanently deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) await onDelete();
  }

  @override
  Widget build(BuildContext context) {
    final actions = [
      SwipeAction(
        label: 'Delete',
        icon: Icons.delete_outline,
        semanticLabel: 'Delete discussion',
        onPressed: () => _confirmDelete(context),
      ),
    ];
    return SwipeActions(
      margin: const EdgeInsets.all(4),
      actions: actions,
      child: Card(
        child: ListTile(
          // The date sits beside the title: ListTile limits its trailing widget
          // to 56px, which a date that wraps would exceed.
          title: Row(
            children: [
              Expanded(
                child: Text(
                  discussion.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _formatUpdatedAt(discussion.updatedAt),
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (discussion.vocab?.translation case final translation
                  when translation != null && translation.trim().isNotEmpty)
                Text(translation, maxLines: 1, overflow: TextOverflow.ellipsis),
              if (discussion.sentence?.targetText.trim() case final s?
                  when s.isNotEmpty)
                Padding(
                  padding: const EdgeInsetsGeometry.only(top: 2, bottom: 2),
                  child: EmphasisText(
                    s,
                    style: const TextStyle(fontStyle: FontStyle.italic),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        width: 3,
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.outlineVariant,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          discussion.preview,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          // On a desktop, where nobody would discover the swipe, the same
          // actions are in a ⋮ menu. Nothing shows on narrow screens.
          trailing: SwipeActionsMenu.isShown(context)
              ? SwipeActionsMenu(actions: actions)
              : null,
          onTap: () => showAiDiscussion(context, discussion),
        ),
      ),
    );
  }

  String _formatUpdatedAt(DateTime? updatedAt) {
    if (updatedAt == null) return 'Saved';
    final date = updatedAt.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dateDay = DateTime(date.year, date.month, date.day);
    final dayDifference = today.difference(dateDay).inDays;
    if (dayDifference == 0) {
      return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    }
    if (dayDifference == 1) return 'Yesterday';
    return '${date.month}/${date.day}/${date.year}';
  }
}

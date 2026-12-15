/// Global & lesson sentence pool browser.
library;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../widgets/language_selector.dart';
import '../models/lesson.dart';
import '../models/sentence.dart';
import '../models/vocab_item.dart';
import '../providers/app_provider.dart';
import '../services/audio/tts_text.dart';
import '../widgets/audio/audio_edit_fields.dart';
import '../widgets/dialog_save_shortcuts.dart';
import '../widgets/emphasis_text.dart';
import '../widgets/markdown/markdown_content.dart';
import '../widgets/markdown/markdown_notes_field.dart';
import '../widgets/swipe_actions.dart';
import 'vocab/vocab_edit_dialog.dart';

const _emphasisError =
    'Emphasis is set per word. Mark it in the word\'s own editor.';

class SentencePoolView extends StatefulWidget {
  const SentencePoolView({super.key});

  @override
  State<SentencePoolView> createState() => _SentencePoolViewState();
}

class _SentencePoolViewState extends State<SentencePoolView> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _filter = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  /// The words that list [sentence] as an example, each with its lesson, in
  /// every language's lessons, in lesson order.
  List<({VocabItem vocab, Lesson lesson})> _usersOf(
    AppProvider provider,
    Sentence sentence,
  ) => [
    for (final lesson in provider.lessons)
      for (final vocab in lesson.vocabularies)
        if (vocab.sentenceIds.contains(sentence.id))
          (vocab: vocab, lesson: lesson),
  ];

  /// How many words list [sentence] as an example.
  int _usageCount(AppProvider provider, Sentence sentence) =>
      _usersOf(provider, sentence).length;

  /// The sentence editor's *Used by N words* button: it opens a menu under
  /// it with an item for each word that uses [sentence], opening the word in
  /// the word editor on top of this one (#526). The items are worked out
  /// when it opens, so a word unlinked from the sentence in its editor is
  /// gone from the menu the next time. [afterEdit] runs when a word editor
  /// opened from it closes.
  Widget _usersButton(
    BuildContext context,
    Sentence sentence,
    int usage, {
    required VoidCallback afterEdit,
  }) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;
    return PopupMenuButton<int>(
      key: const ValueKey('sentence-users-button'),
      tooltip: 'Open a word that uses this sentence',
      position: PopupMenuPosition.under,
      itemBuilder: (_) {
        final users = _usersOf(this.context.read<AppProvider>(), sentence);
        return [
          for (final (index, user) in users.indexed)
            PopupMenuItem<int>(
              value: index,
              onTap: () async {
                await VocabEditDialog.show(
                  this.context,
                  user.vocab,
                  lessonId: user.lesson.id,
                );
                afterEdit();
              },
              child: _WordMenuLabel(
                word: user.vocab.targetWord,
                lessonTitle: user.lesson.displayTitle,
              ),
            ),
        ];
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                'Used by $usage ${usage == 1 ? 'word' : 'words'}',
                style: theme.textTheme.labelLarge?.copyWith(color: color),
              ),
            ),
            Icon(Icons.arrow_drop_down, color: color),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(AppProvider provider, Sentence sentence) async {
    final usage = _usageCount(provider, sentence);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this sentence?'),
        content: Text(
          '"${Sentence.stripEmphasis(sentence.targetText)}" will be deleted'
          '${usage == 0 ? '.' : ' and removed as an example from $usage '
                    '${usage == 1 ? 'word' : 'words'}.'}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await provider.deleteSentenceFromPool(sentence);
  }

  void _showAddEditDialog({Sentence? sentence}) {
    // How many words use it: updated when a word editor opened from the
    // More menu closes, since that word may no longer use it.
    var usage = sentence == null
        ? 0
        : _usageCount(context.read<AppProvider>(), sentence);
    final targetCtrl = TextEditingController(
      text: Sentence.stripEmphasis(sentence?.targetText ?? ''),
    );
    final transCtrl = TextEditingController(
      text: Sentence.stripEmphasis(sentence?.translationText ?? ''),
    );
    final audioCtrl = TextEditingController(text: sentence?.audioUrl ?? '');
    final ttsCtrl = TextEditingController(text: sentence?.ttsText ?? '');
    var useAudio = sentence?.useAudio ?? true;
    final notesCtrl = TextEditingController(text: sentence?.notes ?? '');
    StateSetter? setFieldsState;

    // The fields as last loaded from the pool, to tell which ones were
    // edited here.
    var loaded = (
      target: targetCtrl.text,
      translation: transCtrl.text,
      audioUrl: audioCtrl.text,
      ttsText: ttsCtrl.text,
      notes: notesCtrl.text,
      useAudio: useAudio,
    );

    // A word editor opened from the More menu can change the sentence's
    // text, audio and notes too (#526). Fields not edited here take the
    // pool's values, so Save doesn't put back the old ones; fields edited
    // here keep the edit.
    void reloadFromPool(BuildContext dialogContext) {
      final saved = context.read<AppProvider>().getSentenceById(sentence!.id);
      if (saved == null) {
        // Deleted, or joined to a sentence with the same text.
        if (dialogContext.mounted) Navigator.pop(dialogContext);
        return;
      }
      final now = (
        target: Sentence.stripEmphasis(saved.targetText),
        translation: Sentence.stripEmphasis(saved.translationText),
        audioUrl: saved.audioUrl ?? '',
        ttsText: saved.ttsText ?? '',
        notes: saved.notes,
        useAudio: saved.useAudio,
      );
      void reload(TextEditingController ctrl, String was, String value) {
        if (ctrl.text == was) ctrl.text = value;
      }

      reload(targetCtrl, loaded.target, now.target);
      reload(transCtrl, loaded.translation, now.translation);
      reload(audioCtrl, loaded.audioUrl, now.audioUrl);
      reload(ttsCtrl, loaded.ttsText, now.ttsText);
      reload(notesCtrl, loaded.notes, now.notes);
      if (useAudio == loaded.useAudio) useAudio = now.useAudio;
      loaded = now;
      usage = _usageCount(context.read<AppProvider>(), saved);
      setFieldsState?.call(() {});
    }

    showDialog(
      context: context,
      builder: (ctx) {
        Future<void> save() async {
          if (targetCtrl.text.contains('**') || transCtrl.text.contains('**')) {
            return;
          }
          if (targetCtrl.text.trim().isNotEmpty) {
            final provider = context.read<AppProvider>();
            if (sentence == null) {
              final newSentence = Sentence(
                targetText: targetCtrl.text.trim(),
                translationText: transCtrl.text.trim(),
                audioUrl: audioCtrl.text.trim().isEmpty
                    ? null
                    : audioCtrl.text.trim(),
                useAudio: useAudio,
                ttsText: TtsText.clean(ttsCtrl.text),
                notes: notesCtrl.text.trim(),
              );
              await provider.addSentenceToPool(newSentence);
            } else {
              sentence.targetText = targetCtrl.text.trim();
              sentence.translationText = transCtrl.text.trim();
              sentence.audioUrl = audioCtrl.text.trim().isEmpty
                  ? null
                  : audioCtrl.text.trim();
              sentence.useAudio = useAudio;
              sentence.ttsText = TtsText.clean(ttsCtrl.text);
              sentence.notes = notesCtrl.text.trim();
              await provider.updateSentenceInPool(sentence);
            }
            if (!ctx.mounted) return;
            Navigator.pop(ctx);
          }
        }

        return DialogSaveShortcuts(
          onSave: save,
          // Adding a sentence starts in its first field instead.
          autofocus: sentence != null,
          child: AlertDialog(
            title: Text(
              sentence == null ? 'Add Sentence to Pool' : 'Edit Sentence',
            ),
            content: StatefulBuilder(
              builder: (ctx, setDialogState) {
                setFieldsState = setDialogState;
                return SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Plain text: the `**` emphasis belongs to each word that
                      // uses the sentence and is edited from that word.
                      TextField(
                        controller: targetCtrl,
                        autofocus: sentence == null,
                        onChanged: (_) => setDialogState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Target Sentence',
                          hintText: 'e.g. 저는 아줌마를 위해 문을 열었어요',
                          errorText: targetCtrl.text.contains('**')
                              ? _emphasisError
                              : null,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: transCtrl,
                        onChanged: (_) => setDialogState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Translation',
                          hintText: 'e.g. I opened the door for an older lady',
                          errorText: transCtrl.text.contains('**')
                              ? _emphasisError
                              : null,
                        ),
                      ),
                      if (usage > 0) ...[
                        const SizedBox(height: 4),
                        // The words that use it, to open (#526).
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: _usersButton(
                            ctx,
                            sentence!,
                            usage,
                            afterEdit: () => reloadFromPool(ctx),
                          ),
                        ),
                        // Starts at the edge, like the button above it.
                        SizedBox(
                          width: double.infinity,
                          child: Text(
                            'Changing the text changes it for all of them.',
                            style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                              color: Theme.of(ctx).colorScheme.error,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      AudioEditFields(
                        audioUrl: audioCtrl,
                        audioUrlLabel: 'Audio URL (Optional)',
                        useAudio: useAudio,
                        onUseAudioChanged: (value) =>
                            setDialogState(() => useAudio = value),
                        ttsText: ttsCtrl,
                        spokenFallback: targetCtrl,
                      ),
                      const SizedBox(height: 8),
                      MarkdownNotesField(
                        label: 'Sentence notes',
                        addLabel: 'Add sentence note',
                        controller: notesCtrl,
                      ),
                    ],
                  ),
                );
              },
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(onPressed: save, child: const Text('Save')),
            ],
          ),
        );
      },
    ).whenComplete(() {
      // The route's exit animation still rebuilds the fields after the future
      // completes, so the controllers must outlive it.
      Future<void>.delayed(const Duration(seconds: 1), () {
        targetCtrl.dispose();
        transCtrl.dispose();
        audioCtrl.dispose();
        ttsCtrl.dispose();
        notesCtrl.dispose();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final theme = Theme.of(context);

    // Working out each sentence's language takes a pass over every lesson,
    // so read the list once.
    final sentences = provider.activeSentences;
    final filtered = sentences.where((s) {
      if (_filter.isEmpty) return true;
      final query = _filter.toLowerCase();
      return s.targetText.toLowerCase().contains(query) ||
          s.translationText.toLowerCase().contains(query) ||
          s.notes.toLowerCase().contains(query);
    }).toList();

    // On a narrow screen the search box takes the whole width, so its hint is
    // never cut, and the count becomes a caption line under it.
    final count = sentences.length;
    final countLabel = '$count ${count == 1 ? 'sentence' : 'sentences'}';
    final narrow = MediaQuery.sizeOf(context).width < 700;
    final searchField = TextField(
      controller: _searchCtrl,
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.search),
        hintText: 'Search sentences',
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
    final countChip = Chip(
      avatar: const Icon(Icons.format_quote_rounded, size: 18),
      label: Text(countLabel),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sentence Pool'),
        actions: [
          const LanguageSelector(),
          if (MediaQuery.sizeOf(context).width < 700)
            IconButton(
              icon: const Icon(Icons.add_comment_outlined),
              tooltip: 'Add Sentence',
              onPressed: () => _showAddEditDialog(),
            )
          else
            FilledButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Add Sentence'),
              onPressed: () => _showAddEditDialog(),
            ),
          SizedBox(width: MediaQuery.sizeOf(context).width < 700 ? 8 : 16),
        ],
      ),
      body: Column(
        children: [
          // Search & stats header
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
          const Divider(),

          // Sentence List
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.format_quote_outlined,
                          size: 64,
                          color: theme.colorScheme.outline,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _filter.isEmpty
                              ? 'The Sentence Pool is currently empty.'
                              : 'No sentences matched your query.',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        if (_filter.isEmpty)
                          FilledButton.tonal(
                            onPressed: () => _showAddEditDialog(),
                            child: const Text('Add the first sentence'),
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
                      final item = filtered[index];

                      final vocabUsageCount = _usageCount(provider, item);
                      final usageLabel = vocabUsageCount == 1
                          ? '1 vocab'
                          : '$vocabUsageCount vocabs';

                      final actions = [
                        SwipeAction(
                          label: 'Delete',
                          icon: Icons.delete_outline,
                          semanticLabel: 'Delete sentence',
                          onPressed: () => _confirmDelete(provider, item),
                        ),
                      ];
                      return SwipeActions(
                        key: ValueKey('sentence-pool-swipe-${item.id}'),
                        margin: const EdgeInsets.all(4),
                        actions: actions,
                        child: Card(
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
                                  onTap: () =>
                                      _showAddEditDialog(sentence: item),
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        EmphasisText(
                                          item.targetText,
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                        const SizedBox(height: 6),
                                        EmphasisText(
                                          item.translationText,
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                color: theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                        if (item.notes.trim().isNotEmpty) ...[
                                          const SizedBox(height: 8),
                                          DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: theme
                                                  .colorScheme
                                                  .secondaryContainer
                                                  .withValues(alpha: 0.3),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Padding(
                                              padding: const EdgeInsets.all(10),
                                              child: MarkdownContent(
                                                content: item.notes,
                                                // A tap on the card opens
                                                // the sentence to edit.
                                                selectable: false,
                                                style:
                                                    theme.textTheme.bodySmall,
                                              ),
                                            ),
                                          ),
                                        ],
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 4,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Badge(
                                              label: Text(usageLabel),
                                              backgroundColor: theme
                                                  .colorScheme
                                                  .secondaryContainer,
                                              textColor: theme
                                                  .colorScheme
                                                  .onSecondaryContainer,
                                            ),
                                          ],
                                        ),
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

/// A word in the sentence editor's *Used by N words* menu: the word, with the lesson it
/// is in under it, since the same word can be in several lessons.
class _WordMenuLabel extends StatelessWidget {
  final String word;
  final String lessonTitle;

  const _WordMenuLabel({required this.word, required this.lessonTitle});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // No icon: every item is a word.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(word, overflow: TextOverflow.ellipsis),
        Text(
          lessonTitle,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

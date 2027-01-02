import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/lesson.dart';
import '../../models/vocab_item.dart';
import '../../models/srs_card.dart';
import '../../languages/language_support.dart';
import '../../languages/note_formats.dart';
import '../../providers/app_provider.dart';
import '../../services/search/vocab_pool_search.dart';
import '../../services/search/accents.dart';
import '../../services/study/card_preview.dart';
import '../../widgets/audio/audio_button.dart';
import '../../widgets/card_direction_chip.dart';
import '../../widgets/emphasis_text.dart';
import '../../widgets/lesson/delete_with_leftovers_dialog.dart';
import '../../widgets/markdown/markdown_content.dart';
import '../../widgets/vocab_forms.dart';
import '../../widgets/word_with_gender.dart';
import '../../widgets/watch_while_shown.dart';
import '../vocab/vocab_actions.dart';
import '../vocab/vocab_edit_dialog.dart';
import '../study_view.dart';
import '../yaml_import_view.dart';
import 'lesson_reader_view.dart';

/// Label of a lesson's Study button: how many cards the session will hold.
/// Only as many new cards as the daily limit still allows are counted.
String lessonStudyLabel({
  required int due,
  required int newCards,
  required int remainingNewCards,
}) {
  final fresh = newCards < remainingNewCards ? newCards : remainingNewCards;
  return due + fresh > 0 ? 'Study (${due + fresh})' : 'Study';
}

/// The part-of-speech filter after the chip for [category] is tapped, as
/// lowercase names; empty means All. A plain tap selects only [category],
/// or goes back to All when it was the only one selected. With [add]
/// (long-press, or Ctrl, Cmd or Shift with the click) it is added to the
/// selection, or taken out when it was in it.
Set<String> nextCategorySelection(
  Set<String> selected,
  String category, {
  bool add = false,
}) {
  final key = category.toLowerCase();
  if (add) {
    return selected.contains(key)
        ? ({...selected}..remove(key))
        : {...selected, key};
  }
  return selected.length == 1 && selected.contains(key) ? {} : {key};
}

/// Whether a click should add to the selection instead of replacing it.
bool _addsToSelection() {
  final keyboard = HardwareKeyboard.instance;
  return keyboard.isControlPressed ||
      keyboard.isMetaPressed ||
      keyboard.isShiftPressed;
}

class LessonDetailView extends StatefulWidget {
  final String lessonId;

  /// The id of a word to scroll to and highlight once the list is shown,
  /// as when it is opened from the word's editor (#527). Null opens the
  /// list at its top.
  final String? focusVocabId;

  /// Whether the list was opened from the lesson's reader (its *View
  /// Vocabulary*). Tapping the title to read the lesson (#539) then goes
  /// back to that reader instead of opening another on top.
  final bool openedFromReader;

  const LessonDetailView({
    super.key,
    required this.lessonId,
    this.focusVocabId,
    this.openedFromReader = false,
  });

  /// Opens the lesson [lessonId] scrolled to the word [vocabId], which is
  /// highlighted for a moment: what a lesson chip in the word editor does.
  static void openAt(BuildContext context, String lessonId, String vocabId) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            LessonDetailView(lessonId: lessonId, focusVocabId: vocabId),
      ),
    );
  }

  /// How long the word scrolled to stays highlighted.
  static const focusHighlight = Duration(seconds: 3);

  @override
  State<LessonDetailView> createState() => _LessonDetailViewState();
}

class _SectionNode {
  final String name;
  final Map<String, _SectionNode> children = {};
  final List<VocabItem> vocabularies = [];

  _SectionNode(this.name);

  int get vocabularyCount =>
      vocabularies.length +
      children.values.fold(0, (count, child) => count + child.vocabularyCount);
}

class _SectionRow {
  final List<String> path;
  final int depth;
  final int vocabularyCount;

  _SectionRow(this.path, this.depth, this.vocabularyCount);

  String get key => path.join('\u0000');
  String get parentLabel => path.length < 2
      ? ''
      : '${formatHierarchyPath(path.sublist(0, path.length - 1))} · ';
  String get subtitle =>
      '$parentLabel$vocabularyCount vocabulary ${vocabularyCount == 1 ? 'item' : 'items'}';
}

class _LessonDetailViewState extends State<LessonDetailView> {
  // Lowercase root sections shown; empty shows all of them.
  Set<String> _selectedCategories = {};
  String _searchQuery = '';
  bool _searchOpen = false;
  final TextEditingController _searchCtrl = TextEditingController();
  final Set<String> _collapsedSections = {};

  // Words whose reading cards are open in their row, by id (#470). For as
  // long as the list is open.
  final Set<String> _openReadingCards = {};
  final ScrollController _listController = ScrollController();

  /// The word to scroll to after the next build.
  String? _pendingFocusId;

  /// The row of the word being scrolled to, which gets [_focusKey].
  int? _focusRow;
  final GlobalKey _focusKey = GlobalKey();

  /// The word drawn highlighted, until [_highlightTimer] ends.
  String? _highlightedId;
  Timer? _highlightTimer;

  /// The first and last rows built since the list last jumped, which tell
  /// the scroll to a row not yet built which way to go.
  int? _firstBuiltRow;
  int? _lastBuiltRow;

  @override
  void initState() {
    super.initState();
    _pendingFocusId = widget.focusVocabId;
    _highlightedId = widget.focusVocabId;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _listController.dispose();
    _highlightTimer?.cancel();
    super.dispose();
  }

  /// Scrolls to the word [vocabId] in this list, if it isn't on screen,
  /// and highlights it: a chip of this lesson in the editor of a word
  /// opened from here (#527).
  void _focusWord(String vocabId) {
    if (!mounted) return;
    setState(() {
      _pendingFocusId = vocabId;
      _highlightedId = vocabId;
      _highlightTimer?.cancel();
    });
  }

  /// Opens the word editor on [vocab]. Its chip of this lesson shows the
  /// word here instead of opening the lesson again over this screen.
  Future<bool?> _editVocab(Lesson lesson, VocabItem vocab) {
    return VocabEditDialog.show(
      context,
      vocab,
      lessonId: lesson.id,
      openLesson: (context, lessonId, vocabId) => lessonId == lesson.id
          ? _focusWord(vocabId)
          : LessonDetailView.openAt(context, lessonId, vocabId),
    );
  }

  /// Scrolls the list to [row] of [rowCount], then highlights its word for
  /// [LessonDetailView.focusHighlight]. Rows are built only near the
  /// screen, so it jumps to where the row should be, then a screen at a
  /// time toward it until it is built, then shows it whole.
  Future<void> _scrollToRow(int row, int rowCount) async {
    var down = true;
    for (var attempt = 0; attempt < 60; attempt++) {
      if (!mounted || !_listController.hasClients) break;
      final target = _focusKey.currentContext;
      if (target != null && target.mounted) {
        await Scrollable.ensureVisible(
          target,
          alignment: 0.1,
          duration: const Duration(milliseconds: 300),
        );
        break;
      }
      final position = _listController.position;
      final double offset;
      if (attempt == 0) {
        offset = position.maxScrollExtent * row / rowCount;
      } else {
        if (_lastBuiltRow != null && row > _lastBuiltRow!) down = true;
        if (_firstBuiltRow != null && row < _firstBuiltRow!) down = false;
        offset =
            position.pixels +
            (down ? position.viewportDimension : -position.viewportDimension);
      }
      _firstBuiltRow = null;
      _lastBuiltRow = null;
      position.jumpTo(
        offset.clamp(position.minScrollExtent, position.maxScrollExtent),
      );
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted) return;
    _focusRow = null;
    _highlightTimer?.cancel();
    _highlightTimer = Timer(LessonDetailView.focusHighlight, () {
      if (mounted) setState(() => _highlightedId = null);
    });
  }

  Future<void> _confirmResetLesson(Lesson lesson) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Reset SRS progress for "${lesson.displayTitle}"?'),
        content: const Text(
          'All vocabulary cards in this lesson will return to New. Review history and intervals will be cleared.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reset lesson'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    await context.read<AppProvider>().resetLessonSrs(lesson.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Reset SRS progress for "${lesson.displayTitle}".'),
      ),
    );
  }

  Future<void> _confirmDeleteSection(Lesson lesson, _SectionRow section) async {
    final sectionName = LanguageSupport.of(lesson.targetLanguage)
        .sectionTitle(section.path.last);
    final provider = context.read<AppProvider>();
    final choice = await showDeleteWithLeftoversDialog(
      context,
      title: 'Delete section "$sectionName"?',
      message:
          'This will delete the section and all ${section.vocabularyCount} '
          'vocabulary entries inside it, including nested sections.',
      confirmLabel: 'Delete section',
      owner: 'this section',
      leftovers: provider.leftoversOfSection(lesson.id, section.path),
    );
    if (choice == null || !mounted) return;
    await provider.deleteSection(
      lesson.id,
      section.path,
      removeSentences: choice.removeSentences,
      removeChats: choice.removeChats,
    );
    if (!mounted) return;
    setState(() {
      _collapsedSections.removeWhere(
        (key) => key == section.key || key.startsWith('${section.key}\u0000'),
      );
    });
  }

  /// Opens the YAML import prefilled with this lesson's name. Importing under
  /// an existing lesson name adds to it and keeps existing vocabulary.
  void _showAddFromYaml(Lesson lesson) {
    final name = joinHierarchyPath([...lesson.folderPath, lesson.displayTitle]);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => YamlImportView(
          initialLessonName: name,
          initialYaml:
              'vocabulary:\n'
              '  nouns:\n'
              '    - target: ""\n'
              '      meaning: ""\n',
          vocabularyOnly: true,
        ),
      ),
    );
  }

  /// The reading cards [vocab] can have in [lesson]'s language (#470).
  Map<CardDirection, ({String front, String answer})> _readingPromptsOf(
    Lesson lesson,
    VocabItem vocab,
  ) => vocab.readingPrompts(LanguageSupport.of(lesson.targetLanguage));

  /// Opens and closes [vocab]'s reading cards in its row, saying how many
  /// are on. Null for a word with no reading to ask, so most rows keep only
  /// their two chips.
  Widget? _readingCardsToggle(Lesson lesson, VocabItem vocab) {
    final offered = _readingPromptsOf(lesson, vocab);
    if (offered.isEmpty) return null;
    final open = _openReadingCards.contains(vocab.id);
    final on = offered.keys
        .where((direction) => vocab.cardOf(direction)?.isActive ?? false)
        .length;
    return TextButton.icon(
      key: ValueKey('reading-cards-${vocab.id}'),
      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
      icon: Icon(open ? Icons.expand_less : Icons.expand_more, size: 18),
      label: Text(on == 0 ? 'Reading cards' : 'Reading cards ($on on)'),
      onPressed: () => setState(() {
        if (!_openReadingCards.remove(vocab.id)) {
          _openReadingCards.add(vocab.id);
        }
      }),
    );
  }

  /// [vocab]'s reading cards' chips, while they are open in its row: one
  /// for each the word can have, on or off.
  List<Widget> _readingCardChips(Lesson lesson, VocabItem vocab) {
    if (!_openReadingCards.contains(vocab.id)) return const [];
    final offered = _readingPromptsOf(lesson, vocab);
    if (offered.isEmpty) return const [];
    return [
      const SizedBox(height: 8),
      Wrap(
        spacing: 16,
        runSpacing: 8,
        children: [
          for (final direction in offered.keys)
            CardDirectionChip(
              vocab: vocab,
              direction: direction,
              name: lesson.cardLabel(direction),
            ),
        ],
      ),
    ];
  }

  /// Warns when an enabled card has the same front prompt as another card.
  /// Uses the same check as the edit dialog; tapping opens it to add a hint.
  List<Widget> _duplicateFrontNotices(
    AppProvider provider,
    Lesson lesson,
    VocabItem vocab,
    ThemeData theme,
  ) {
    final notices = <Widget>[];
    // One notice per kind of front: a reading card shows the same front
    // as the card that asks for the meaning or the word.
    final fronts = <CardFront>{};
    for (final card in vocab.cards) {
      final direction = card.direction;
      if (!card.isActive || !fronts.add(direction.front)) continue;
      final duplicates = provider.getDuplicateFrontVocabularies(
        vocab,
        direction,
        language: lesson.targetLanguage,
      );
      if (duplicates.isEmpty) continue;

      final others = duplicates
          .map((other) => '${other.targetWord} — ${other.translation}')
          .join('; ');
      notices.add(
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: InkWell(
            key: ValueKey('duplicate-front-${vocab.id}-${direction.name}'),
            borderRadius: BorderRadius.circular(6),
            onTap: () => _editVocab(lesson, vocab),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: theme.colorScheme.error,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${lesson.cardLabel(direction)} card has the same '
                    'front as $others. Tap to add a front hint.',
                    style: TextStyle(
                      color: theme.colorScheme.error,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return notices;
  }

  void _showAddVocabDialog(Lesson lesson) {
    final vocab = VocabItem(targetWord: '', translation: '', pos: '');
    VocabEditDialog.show(context, vocab, lessonId: lesson.id, isNew: true).then(
      (_) {
        if (!mounted) return;
        if (vocab.targetWord.isNotEmpty) {
          context.read<AppProvider>().addVocabToLesson(lesson.id, vocab);
        }
      },
    );
  }

  /// Opens [lesson]'s text in the reader on top of this list, or goes back
  /// to the reader this list was opened from (#539).
  void _openReader(Lesson lesson) {
    if (widget.openedFromReader) {
      Navigator.pop(context);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            LessonReaderView(lessonId: lesson.id, openedFromWordList: true),
      ),
    );
  }

  // Kept as it is while a study session or another screen covers it (#392).
  @override
  Widget build(BuildContext context) =>
      WatchWhileShown<AppProvider>(builder: _buildShown);

  Widget _buildShown(BuildContext context) {
    final provider = context.read<AppProvider>();
    final theme = Theme.of(context);

    final Lesson lesson;
    try {
      lesson = provider.lessons.firstWhere((l) => l.id == widget.lessonId);
    } catch (_) {
      return Scaffold(
        appBar: AppBar(title: const Text('Lesson Not Found')),
        body: const Center(child: Text('This lesson could not be found.')),
      );
    }

    // Root vocabulary sections are the lesson's filter categories.
    final categories =
        <String>{
            ...lesson.vocabularies.map(
              (vocab) => vocab.effectiveSectionPath.isEmpty
                  ? vocab.pos
                  : vocab.effectiveSectionPath.first,
            ),
          }.toList()
          ..sort(
            (first, second) =>
                first.toLowerCase().compareTo(second.toLowerCase()),
          )
          ..insert(0, 'All');
    // A selected section can disappear after an edit or a delete.
    final selected = _selectedCategories.intersection({
      for (final category in categories.skip(1)) category.toLowerCase(),
    });
    final selectedLabel = selected.isEmpty
        ? null
        : categories
              .skip(1)
              .where((category) => selected.contains(category.toLowerCase()))
              .map((category) => category.toUpperCase())
              .toSet()
              .join(' + ');

    // Filter items
    final filtered = lesson.vocabularies.where((v) {
      final sectionPath = v.effectiveSectionPath;
      final rootSection = sectionPath.isEmpty ? v.pos : sectionPath.first;
      if (selected.isNotEmpty &&
          !selected.contains(rootSection.toLowerCase())) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        return [
          v.targetWord,
          v.translation,
          NoteFormats.searchable(v.notes),
        ].any((text) => Accents.contains(text, _searchQuery));
      }
      return true;
    }).toList();

    final rootSection = _SectionNode('');
    for (final vocab in filtered) {
      final path = vocab.effectiveSectionPath.isEmpty
          ? [vocab.pos]
          : vocab.effectiveSectionPath;
      var current = rootSection;
      for (final name in path) {
        current = current.children.putIfAbsent(name, () => _SectionNode(name));
      }
      current.vocabularies.add(vocab);
    }

    void sortSections(_SectionNode node) {
      node.vocabularies.sort(
        (first, second) => first.targetWord.toLowerCase().compareTo(
          second.targetWord.toLowerCase(),
        ),
      );
      final children = node.children.entries.toList()
        ..sort(
          (first, second) =>
              first.key.toLowerCase().compareTo(second.key.toLowerCase()),
        );
      node.children
        ..clear()
        ..addEntries(children);
      for (final child in node.children.values) {
        sortSections(child);
      }
    }

    sortSections(rootSection);

    // The new cards of the filtered words, in list order, collapsed sections
    // included.
    final orderedVocab = <VocabItem>[];
    void collectVocab(_SectionNode section) {
      for (final child in section.children.values) {
        orderedVocab.addAll(child.vocabularies);
        collectVocab(child);
      }
    }

    collectVocab(rootSection);
    final previewCards = previewNewCards(orderedVocab);

    final displayRows = <Object>[];
    void flattenSections(
      _SectionNode section,
      List<String> parentPath,
      int depth,
    ) {
      for (final entry in section.children.entries) {
        final path = [...parentPath, entry.key];
        final row = _SectionRow(path, depth, entry.value.vocabularyCount);
        displayRows.add(row);
        final child = entry.value;
        final key = row.key;
        if (_collapsedSections.contains(key)) continue;
        displayRows.addAll(child.vocabularies);
        flattenSections(child, path, depth + 1);
      }
    }

    flattenSections(rootSection, const [], 0);

    // The word to scroll to, once this frame has laid out the list. A
    // freshly opened lesson has no filter or collapsed section to hide it.
    if (_pendingFocusId != null) {
      final row = displayRows.indexWhere(
        (row) => row is VocabItem && row.id == _pendingFocusId,
      );
      _pendingFocusId = null;
      if (row >= 0) {
        _focusRow = row;
        final rowCount = displayRows.length;
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _scrollToRow(row, rowCount),
        );
      } else {
        _highlightedId = null;
      }
    }

    final compact = MediaQuery.sizeOf(context).width < 700;
    // Each count builds the lesson's mistakes queue, so count once.
    final mistakesCount = provider.getRecentMistakesCount(lessonId: lesson.id);

    final previewTooltip = previewCards.isEmpty
        ? 'No new cards to preview'
        : 'Preview ${previewCards.length} new '
              '${previewCards.length == 1 ? 'card' : 'cards'} '
              'without adding them to reviews';
    final VoidCallback? openPreview = previewCards.isEmpty
        ? null
        : () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => StudyView(
                lessonId: lesson.id,
                previewCards: [
                  for (final preview in previewCards)
                    StudyCardItem(
                      vocab: preview.vocab,
                      card: preview.card,
                      lesson: lesson,
                      sentenceResolver: () =>
                          provider.getRandomSentenceForVocab(preview.vocab),
                    ),
                ],
                previewLabel: selectedLabel,
              ),
            ),
          );

    // The lesson's language has the limit to itself.
    final remainingNewCards = context
        .watch<AppProvider>()
        .remainingNewCards24hOf(lesson.languageKey);

    return Scaffold(
      appBar: AppBar(
        title: _LessonTitle(
          lesson: lesson,
          compact: compact,
          onRead: () => _openReader(lesson),
        ),
        actions: [
          if (!compact)
            IconButton(
              icon: const Icon(Icons.restart_alt),
              tooltip: 'Reset all SRS progress in this lesson',
              onPressed: () => _confirmResetLesson(lesson),
            ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.add_circle_outline),
            tooltip: 'Add vocabulary',
            onSelected: (value) {
              if (value == 'word') _showAddVocabDialog(lesson);
              if (value == 'yaml') _showAddFromYaml(lesson);
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'word', child: Text('Add manually')),
              PopupMenuItem(value: 'yaml', child: Text('Add from YAML')),
            ],
          ),
          if (mistakesCount > 0) ...[
            if (compact)
              IconButton(
                icon: Badge(
                  label: Text('$mistakesCount'),
                  backgroundColor: theme.colorScheme.error,
                  child: const Icon(Icons.history_edu_rounded),
                ),
                tooltip: 'Review recent mistakes',
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => StudyView(
                        lessonId: lesson.id,
                        recentMistakesOnly: true,
                      ),
                    ),
                  );
                },
              )
            else
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: theme.colorScheme.errorContainer,
                  foregroundColor: theme.colorScheme.onErrorContainer,
                ),
                icon: const Icon(Icons.history_edu_rounded),
                label: Text('Mistakes ($mistakesCount)'),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => StudyView(
                        lessonId: lesson.id,
                        recentMistakesOnly: true,
                      ),
                    ),
                  );
                },
              ),
            const SizedBox(width: 8),
          ],
          FilledButton.icon(
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(
              lessonStudyLabel(
                due: lesson.reviewCardsCount(
                  remainingNewCards: remainingNewCards,
                ),
                newCards: lesson.newCardsCount,
                remainingNewCards: remainingNewCards,
              ),
            ),
            onPressed: lesson.activeCardsCount == 0
                ? null
                : () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => StudyView(lessonId: lesson.id),
                      ),
                    );
                  },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          // Header summary bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: theme.colorScheme.surfaceContainerHighest.withValues(
              alpha: 0.3,
            ),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final (index, cat) in categories.indexed)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: index == 0
                                ? FilterChip(
                                    label: Text(cat.toUpperCase()),
                                    // Not on the other chips: a tooltip
                                    // would take their long-press.
                                    tooltip:
                                        'Long-press or Ctrl-click a part of '
                                        'speech to select several',
                                    selected: selected.isEmpty,
                                    onSelected: (_) => setState(
                                      () => _selectedCategories = {},
                                    ),
                                  )
                                : GestureDetector(
                                    onLongPress: () => setState(
                                      () => _selectedCategories =
                                          nextCategorySelection(
                                            selected,
                                            cat,
                                            add: true,
                                          ),
                                    ),
                                    child: FilterChip(
                                      label: Text(cat.toUpperCase()),
                                      selected: selected.contains(
                                        cat.toLowerCase(),
                                      ),
                                      onSelected: (_) => setState(
                                        () => _selectedCategories =
                                            nextCategorySelection(
                                              selected,
                                              cat,
                                              add: _addsToSelection(),
                                            ),
                                      ),
                                    ),
                                  ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                if (compact)
                  IconButton(
                    icon: Badge(
                      isLabelVisible: previewCards.isNotEmpty,
                      label: Text('${previewCards.length}'),
                      child: const Icon(Icons.preview_outlined),
                    ),
                    tooltip: previewTooltip,
                    onPressed: openPreview,
                  )
                else
                  Tooltip(
                    message: previewTooltip,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.preview_outlined),
                      label: Text(
                        previewCards.isEmpty
                            ? 'Preview'
                            : 'Preview (${previewCards.length})',
                      ),
                      onPressed: openPreview,
                    ),
                  ),
                SizedBox(width: compact ? 4 : 12),
                if (MediaQuery.sizeOf(context).width >= 700)
                  SizedBox(
                    width: 220,
                    height: 40,
                    child: TextField(
                      controller: _searchCtrl,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search, size: 20),
                        hintText: 'Search vocab',
                        contentPadding: EdgeInsets.zero,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      onChanged: (val) =>
                          setState(() => _searchQuery = val.trim()),
                    ),
                  )
                else if (_searchOpen || _searchQuery.isNotEmpty)
                  SizedBox(
                    width: 150,
                    height: 40,
                    child: TextField(
                      controller: _searchCtrl,
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: 'Search',
                        contentPadding: const EdgeInsets.only(left: 14),
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          tooltip: 'Close search',
                          onPressed: () => setState(() {
                            _searchOpen = false;
                            _searchQuery = '';
                            _searchCtrl.clear();
                          }),
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      onChanged: (val) =>
                          setState(() => _searchQuery = val.trim()),
                    ),
                  )
                else
                  IconButton(
                    icon: const Icon(Icons.search),
                    tooltip: 'Search vocab',
                    onPressed: () => setState(() => _searchOpen = true),
                  ),
              ],
            ),
          ),

          // List of vocabularies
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
                          lesson.vocabularies.isEmpty
                              ? 'No vocabulary items in this lesson yet.'
                              : 'No words matched your filter.',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        if (lesson.vocabularies.isEmpty)
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: [
                              FilledButton.tonalIcon(
                                icon: const Icon(Icons.add),
                                label: const Text('Add vocabulary'),
                                onPressed: () => _showAddVocabDialog(lesson),
                              ),
                              OutlinedButton.icon(
                                icon: const Icon(Icons.code),
                                label: const Text('Add from YAML'),
                                onPressed: () => _showAddFromYaml(lesson),
                              ),
                            ],
                          ),
                      ],
                    ),
                  )
                : ListView.builder(
                    controller: _listController,
                    padding: const EdgeInsets.all(16),
                    itemCount: displayRows.length,
                    itemBuilder: (context, idx) {
                      if (_firstBuiltRow == null || idx < _firstBuiltRow!) {
                        _firstBuiltRow = idx;
                      }
                      if (_lastBuiltRow == null || idx > _lastBuiltRow!) {
                        _lastBuiltRow = idx;
                      }
                      final row = displayRows[idx];
                      if (row is _SectionRow) {
                        final isCollapsed = _collapsedSections.contains(
                          row.key,
                        );
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Card(
                            margin: EdgeInsets.only(left: row.depth * 20.0),
                            color: theme.colorScheme.surfaceContainerHighest
                                .withValues(alpha: row.depth == 0 ? 0.75 : 0.4),
                            child: ListTile(
                              leading: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    isCollapsed
                                        ? Icons.chevron_right
                                        : Icons.expand_more,
                                  ),
                                  Icon(
                                    isCollapsed
                                        ? Icons.folder_outlined
                                        : Icons.folder_open_outlined,
                                    color: theme.colorScheme.primary,
                                  ),
                                ],
                              ),
                              title: Text(
                                LanguageSupport.of(lesson.targetLanguage)
                                    .sectionTitle(row.path.last),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(row.subtitle),
                              trailing: IconButton(
                                icon: Icon(
                                  Icons.delete_outline,
                                  color: theme.colorScheme.error,
                                ),
                                tooltip: 'Delete section and its vocabulary',
                                onPressed: () =>
                                    _confirmDeleteSection(lesson, row),
                              ),
                              onTap: () => setState(() {
                                if (isCollapsed) {
                                  _collapsedSections.remove(row.key);
                                } else {
                                  _collapsedSections.add(row.key);
                                }
                              }),
                            ),
                          ),
                        );
                      }
                      final vocab = row as VocabItem;
                      final sentences = provider.getSentencesForVocab(vocab);
                      final highlighted = vocab.id == _highlightedId;

                      return Padding(
                        key: idx == _focusRow ? _focusKey : null,
                        padding: EdgeInsets.fromLTRB(
                          vocab.effectiveSectionPath.length * 20.0,
                          4,
                          0,
                          4,
                        ),
                        child: Card(
                          key: highlighted
                              ? ValueKey('focused-word-${vocab.id}')
                              : null,
                          elevation: 1,
                          // The word opened from its editor stands out for
                          // a moment (#527).
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: highlighted
                                ? BorderSide(
                                    color: theme.colorScheme.primary,
                                    width: 3,
                                  )
                                : BorderSide.none,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Word header
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Wrap(
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            spacing: 10,
                                            children: [
                                              CharacterZoom.tappable(
                                                context: context,
                                                vocab: vocab,
                                                language: lesson.targetLanguage,
                                                child: WordWithGender(
                                                  vocab: vocab,
                                                  style: theme
                                                      .textTheme
                                                      .headlineSmall
                                                      ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        color: theme
                                                            .colorScheme
                                                            .primary,
                                                      ),
                                                ),
                                              ),
                                              Chip(
                                                label: Text(
                                                  VocabPoolSearch.posLabel(
                                                    vocab.pos,
                                                    language:
                                                        lesson.targetLanguage,
                                                  ),
                                                ),
                                                visualDensity:
                                                    VisualDensity.compact,
                                                backgroundColor: theme
                                                    .colorScheme
                                                    .secondaryContainer,
                                              ),
                                              AudioButton(
                                                audioUrl:
                                                    vocab.playableAudioUrl,
                                                fallbackText: vocab.speechText,
                                                language: lesson.targetLanguage,
                                                compact: true,
                                              ),
                                            ],
                                          ),
                                          VocabForms(
                                            vocab: vocab,
                                            language: lesson.targetLanguage,
                                            alignment: WrapAlignment.start,
                                            readingStyle:
                                                theme.textTheme.bodyLarge,
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            vocab.translation,
                                            style: theme.textTheme.titleMedium,
                                          ),
                                          ..._duplicateFrontNotices(
                                            provider,
                                            lesson,
                                            vocab,
                                            theme,
                                          ),
                                        ],
                                      ),
                                    ),
                                    PopupMenuButton<String>(
                                      tooltip: 'More actions',
                                      onSelected: (action) {
                                        switch (action) {
                                          case 'edit':
                                            _editVocab(lesson, vocab);
                                          case 'reset':
                                            confirmResetVocabSrs(
                                              context,
                                              vocab,
                                            );
                                          case 'delete':
                                            confirmDeleteVocab(
                                              context,
                                              lesson.id,
                                              vocab,
                                            );
                                        }
                                      },
                                      itemBuilder: (_) => const [
                                        PopupMenuItem(
                                          value: 'edit',
                                          child: ListTile(
                                            leading: Icon(Icons.edit_outlined),
                                            title: Text('Edit'),
                                            contentPadding: EdgeInsets.zero,
                                          ),
                                        ),
                                        PopupMenuItem(
                                          value: 'reset',
                                          child: ListTile(
                                            leading: Icon(Icons.restart_alt),
                                            title: Text('Reset SRS'),
                                            contentPadding: EdgeInsets.zero,
                                          ),
                                        ),
                                        PopupMenuItem(
                                          value: 'delete',
                                          child: ListTile(
                                            leading: Icon(
                                              Icons.delete_outline,
                                              color: Colors.red,
                                            ),
                                            title: Text('Delete'),
                                            contentPadding: EdgeInsets.zero,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),

                                // Notes if available
                                if (vocab.notes.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: theme
                                          .colorScheme
                                          .surfaceContainerHighest
                                          .withValues(alpha: 0.4),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: MarkdownContent(
                                      content: vocab.notes,
                                    ),
                                  ),
                                ],

                                // Sentences list
                                if (sentences.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  ...sentences.map(
                                    (s) => Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 2,
                                      ),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            '• ',
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                EmphasisText(
                                                  vocab.targetTextFor(s),
                                                ),
                                                EmphasisText(
                                                  vocab.translationTextFor(s),
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        color: theme
                                                            .colorScheme
                                                            .onSurfaceVariant,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          AudioButton(
                                            audioUrl: s.playableAudioUrl,
                                            fallbackText: s.speechText,
                                            language: lesson.targetLanguage,
                                            compact: true,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],

                                const SizedBox(height: 12),
                                const Divider(),

                                // Direction Toggles Bar
                                Wrap(
                                  spacing: 16,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    for (final direction in const [
                                      CardDirection.targetToNative,
                                      CardDirection.nativeToTarget,
                                    ])
                                      CardDirectionChip(
                                        vocab: vocab,
                                        direction: direction,
                                        name: lesson.cardLabel(direction),
                                      ),
                                    ?_readingCardsToggle(lesson, vocab),
                                  ],
                                ),
                                ..._readingCardChips(lesson, vocab),
                              ],
                            ),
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

/// The word list's app bar title: the lesson's unit, if any, over its name.
/// A lesson with text is a button that opens it in the reader (#539), with
/// a book icon after the name on a wide screen to show it can be tapped; a
/// lesson with no text (such as an imported word list) is plain text.
class _LessonTitle extends StatelessWidget {
  final Lesson lesson;
  final bool compact;
  final VoidCallback onRead;

  /// The width under which the book icon is left out: its size, the gap
  /// before it and the padding, with a few pixels of the name.
  static const _minWidthWithIcon = 48.0;

  const _LessonTitle({
    required this.lesson,
    required this.compact,
    required this.onRead,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final unit = lesson.effectiveUnitTitle;
    final names = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (unit != null) Text(unit, style: theme.textTheme.labelSmall),
        Text(
          lesson.displayTitle,
          style: compact ? theme.textTheme.titleMedium : null,
        ),
      ],
    );
    if (lesson.markdownContent.trim().isEmpty) return names;
    // A button to screen readers too, named for what it does, in a node of
    // its own: the app bar's title is otherwise one header.
    return Semantics(
      container: true,
      button: true,
      label: 'Read lesson',
      child: Tooltip(
        message: 'Read lesson',
        excludeFromSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onRead,
          // A phone's app bar is crowded already (Add, Study, Mistakes), so
          // there the name keeps all the room and has no icon; the same when
          // large text leaves the title less room than the icon needs. The
          // title can still be tapped.
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (compact || constraints.maxWidth < _minWidthWithIcon) {
                return names;
              }
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(child: names),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.menu_book_outlined,
                      size: 20,
                      color: theme.colorScheme.primary,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

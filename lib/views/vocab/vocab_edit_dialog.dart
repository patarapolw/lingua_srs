/// On-the-go editor for any field.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../languages/language_support.dart';
import '../../models/lesson.dart';
import '../../models/sentence.dart';
import '../../models/srs_card.dart';
import '../../models/vocab_item.dart';
import '../../models/vocab_split_record.dart';
import '../../providers/app_provider.dart';
import '../../services/ai/ai_discussion_search.dart';
import '../../services/ai/entry_change_suggestions.dart';
import '../../services/audio/tts_text.dart';
import '../../widgets/audio/audio_button.dart';
import '../../widgets/audio/audio_edit_fields.dart';
import '../../widgets/dialog_messenger.dart';
import '../../widgets/dialog_save_shortcuts.dart';
import '../../widgets/language_selector.dart';
import '../../widgets/emphasis_field.dart';
import '../../widgets/emphasis_text.dart';
import '../../widgets/markdown/markdown_content.dart';
import '../../widgets/markdown/markdown_notes_field.dart';
import '../../widgets/one_line_chips.dart';
import '../../widgets/card_direction_chip.dart';
import '../../widgets/unsaved_changes_scope.dart';
import '../../widgets/vocab_forms.dart';
import '../ai/ai_discussion_dialog.dart';
import '../lesson/lesson_detail_view.dart';
import 'similar_meanings_dialog.dart';
import 'similar_search_dialog.dart';
import 'split_sense_dialog.dart';
import 'split_undo.dart';
import 'split_update_dialog.dart';
import 'vocab_actions.dart';
import 'vocab_merge_dialogs.dart';
import '../../services/search/text_search.dart';
import '../../services/yaml_parser_service.dart';
import '../ai/ai_error_notice.dart';

const _needsEmphasis =
    'Wrap the word being studied in ** **, e.g. 저는 **배**를 먹어요';

/// The fields of a pool sentence that belong to the sentence itself, not to
/// the word linking it. Edited from the word editor and applied on Save.
typedef _SentenceFields = ({String? audioUrl, String? ttsText, String notes});

/// Opens the lesson [lessonId] at the word [vocabId], from a lesson chip in
/// the word editor's title bar (#527).
typedef OpenLessonAtWord = void Function(
  BuildContext context,
  String lessonId,
  String vocabId,
);

/// What the editor closes with when a lesson chip is tapped: it closes
/// first, asking about unsaved edits as Close does, and the lesson opens
/// once it has.
class _OpenLessonRequest {
  const _OpenLessonRequest(this.lessonId);

  final String lessonId;
}

class VocabEditDialog extends StatefulWidget {
  final VocabItem vocab;
  final String? lessonId;

  /// True when [vocab] is a blank draft being added: shows only the required
  /// fields. Everything else is available by editing the word afterwards.
  final bool isNew;

  /// The saved word [vocab] was copied from ([VocabItem.copyAsNewWord]):
  /// every field is shown, as when editing, and Save adds [vocab] to the
  /// lesson [lessonId] as a word of its own. It must differ from this word
  /// in its word or its meaning, or the two would share their progress.
  final VocabItem? copyOf;

  /// New example sentences to start with, not yet in the Sentence Pool, with
  /// the word's `**` marking in their text: they join the pool and the word
  /// on Save, as examples typed while adding a word do. Used for a new word
  /// an AI chat suggests (`NewWordSuggestions.draftExamples`).
  final List<Sentence> draftExamples;

  /// The sense an AI suggested for [vocab], when it is a copy of [copyOf]
  /// made from that suggestion: kept in the split's record (#478). Null for
  /// a copy typed in by hand.
  final NewWordSuggestion? splitSuggestion;

  /// Changes an AI chat suggests for [vocab], a saved word
  /// (`EntryChangeSuggestions`): the form opens with them filled in, and
  /// nothing changes until Save. The title bar then has no ⋮ menu or lesson
  /// chips, since the editor is on top of the word's chat.
  final Map<String, String> suggestedChanges;

  /// Opened from a study session (*Edit card*): the ⋮ menu leaves out
  /// *Reset SRS…* and *Delete…*, since the session's queue holds the word,
  /// and *Ask AI*, since the session's own *Ask AI* opens the same chat with
  /// the card's sentence.
  final bool inStudySession;

  /// Opens a lesson the word is in, from its chip under the title (#527).
  /// Null opens it as a screen of its own ([LessonDetailView.openAt]); a
  /// lesson's own list passes one that scrolls to the word in place when
  /// the chip is of that lesson.
  final OpenLessonAtWord? openLesson;

  const VocabEditDialog({
    super.key,
    required this.vocab,
    this.lessonId,
    this.isNew = false,
    this.copyOf,
    this.draftExamples = const [],
    this.splitSuggestion,
    this.suggestedChanges = const {},
    this.inStudySession = false,
    this.openLesson,
  });

  @override
  State<VocabEditDialog> createState() => _VocabEditDialogState();

  /// Shows the dialog. Completes with true when it was saved. When it was
  /// closed by a lesson chip, opens that lesson at the word with
  /// [openLesson] (by default [LessonDetailView.openAt]) and completes with
  /// null.
  static Future<bool?> show(
    BuildContext context,
    VocabItem vocab, {
    String? lessonId,
    bool isNew = false,
    VocabItem? copyOf,
    List<Sentence> draftExamples = const [],
    NewWordSuggestion? splitSuggestion,
    Map<String, String> suggestedChanges = const {},
    bool inStudySession = false,
    OpenLessonAtWord? openLesson,
  }) async {
    final result = await showDialog<Object?>(
      context: context,
      barrierDismissible: false,
      // Its snack bars, such as Undo after a split (#478), show above it.
      builder: (ctx) => DialogMessenger(
        dismissible: false,
        child: VocabEditDialog(
          vocab: vocab,
          lessonId: lessonId,
          isNew: isNew,
          copyOf: copyOf,
          draftExamples: draftExamples,
          splitSuggestion: splitSuggestion,
          suggestedChanges: suggestedChanges,
          inStudySession: inStudySession,
        ),
      ),
    );
    if (result is _OpenLessonRequest) {
      if (context.mounted) {
        (openLesson ?? LessonDetailView.openAt)(
          context,
          result.lessonId,
          vocab.id,
        );
      }
      return null;
    }
    return result is bool ? result : null;
  }
}

class _VocabEditDialogState extends State<VocabEditDialog>
    with SingleTickerProviderStateMixin {
  late TextEditingController _targetWordCtrl;
  late TextEditingController _translationCtrl;
  late TextEditingController _readingCtrl;
  late TextEditingController _simplifiedCtrl;
  late TextEditingController _traditionalCtrl;
  late TextEditingController _hanjaCtrl;
  late TextEditingController _kanjiCtrl;
  late TextEditingController _onyomiCtrl;
  late TextEditingController _kunyomiCtrl;
  late TextEditingController _pinyinCtrl;
  late TextEditingController _jyutpingCtrl;
  late TextEditingController _zhuyinCtrl;
  late TextEditingController _variantsCtrl;
  late TextEditingController _posCtrl;
  late TextEditingController _audioCtrl;
  late bool _useAudio;
  late TextEditingController _ttsCtrl;
  late TextEditingController _notesCtrl;
  late TextEditingController _disambiguationCtrl;
  late TextEditingController _targetToNativeHintCtrl;
  late TextEditingController _nativeToTargetHintCtrl;
  CardDirection? _suggestingDirection;
  final Map<CardDirection, Map<String, String>> _pendingHints = {
    CardDirection.targetToNative: {},
    CardDirection.nativeToTarget: {},
  };
  late TextEditingController _targetToNativeBackNotesCtrl;
  late TextEditingController _nativeToTargetBackNotesCtrl;
  late TextEditingController _idCtrl;
  late String _originalId;

  late bool _enableTargetToNative;
  late bool _enableNativeToTarget;

  /// The reading cards' switches (#470), by direction: on for a card the
  /// word has on. A card the word has none of is off until switched on.
  final Map<CardDirection, bool> _enableReading = {};
  late List<String> _sentenceIds;

  /// Examples typed while adding a word. Like a YAML import, they join the
  /// sentence pool and get linked only when the word is saved.
  final List<Sentence> _draftSentences = [];

  /// This word's edited examples (target and translation, with `**`), applied
  /// on Save so cancelling leaves the pool and the word untouched. The
  /// `**` marking is the word's own; any change to the plain text is made to
  /// the shared pool sentence.
  final Map<String, ({String target, String translation})> _pendingEmphasis =
      {};

  /// Recording-or-TTS choices for pool sentences, applied on Save like
  /// [_pendingEmphasis]. Sentences without an entry keep their own setting.
  final Map<String, bool> _pendingUseAudio = {};

  /// Audio URL, TTS text and notes edited for pool sentences, applied on Save
  /// like [_pendingEmphasis]. They belong to the shared sentence.
  final Map<String, _SentenceFields> _pendingSentenceFields = {};

  String? _targetError;
  String? _translationError;
  String? _posError;

  /// [_formState] as the dialog opened, to tell whether anything was edited.
  late List<Object?> _openedState;

  /// The form's text fields, so the leave question follows typing.
  late final Listenable _fields;

  /// Only a vocab that is already saved can be merged.
  late final bool _isSaved = context.read<AppProvider>().lessons.any(
    (lesson) => lesson.vocabularies.any((v) => identical(v, widget.vocab)),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<AppProvider>();
    final lessonsOfWord = _lessonsOfWord(provider);

    // Edits are lost on leaving without Save: ask first (#280). Cancel and
    // Close go through maybePop so they ask too.
    final dialog = DialogSaveShortcuts(
      onSave: _save,
      // Adding a word starts in its first field instead.
      autofocus: !widget.isNew,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Container(
          width: 680,
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.9,
          ),
          child: Column(
            children: [
              // Header
              Padding(
                padding: EdgeInsets.fromLTRB(
                  24,
                  20,
                  20,
                  lessonsOfWord.isEmpty ? 12 : 4,
                ),
                child: Row(
                  children: [
                    Icon(
                      widget.isNew
                          ? Icons.add_circle_outline
                          : widget.copyOf != null
                          ? Icons.copy_all_outlined
                          : Icons.edit_note_rounded,
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: _title(theme)),
                    if (_isSaved &&
                        widget.copyOf == null &&
                        widget.suggestedChanges.isEmpty &&
                        widget.lessonId != null)
                      _moreMenu(),
                    IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ],
                ),
              ),
              if (lessonsOfWord.isNotEmpty) _lessonChips(lessonsOfWord, theme),
              const Divider(height: 1),

              // Form Content
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 16,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_hasSuggestions) ...[
                        Text(
                          'Filled in by the AI. Check and edit before saving.',
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 16),
                      ],
                      // Target Word and Translation
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 5,
                            child: TextField(
                              controller: _targetWordCtrl,
                              autofocus: widget.isNew,
                              decoration: InputDecoration(
                                labelText: '${_wordLabel(context)} *',
                                errorText: _targetError,
                                border: const OutlineInputBorder(),
                              ),
                              // Also refreshes the suggested examples.
                              onChanged: (_) =>
                                  setState(() => _targetError = null),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            flex: 5,
                            child: TextField(
                              controller: _translationCtrl,
                              decoration: InputDecoration(
                                labelText: 'English *',
                                helperText: _helperWithOld(
                                  _translationCtrl,
                                  widget.vocab.translation,
                                ),
                                helperMaxLines: 12,
                                errorText: _translationError,
                                errorMaxLines: 3,
                                border: const OutlineInputBorder(),
                              ),
                              onChanged: (_) {
                                if (_translationError != null ||
                                    _hasSuggestions) {
                                  setState(() => _translationError = null);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      // The reading too when adding a word, so a word in
                      // kanji gets it without being edited again (#514).
                      ..._writingFields(provider, theme),
                      if (!widget.isNew) ...[
                        const SizedBox(height: 16),
                        _duplicateFrontWarning(
                          provider,
                          CardDirection.targetToNative,
                        ),
                        _duplicateFrontWarning(
                          provider,
                          CardDirection.nativeToTarget,
                        ),
                        // Collapsed unless this word needs telling apart from
                        // another card with the same front.
                        Theme(
                          data: theme.copyWith(
                            dividerColor: Colors.transparent,
                          ),
                          child: ExpansionTile(
                            initiallyExpanded: CardDirection.values.any(
                              (direction) => provider
                                  .getDuplicateFrontVocabularies(
                                    widget.vocab,
                                    direction,
                                    language: _lesson(context)?.targetLanguage,
                                  )
                                  .isNotEmpty,
                            ),
                            maintainState: true,
                            tilePadding: EdgeInsets.zero,
                            childrenPadding: const EdgeInsets.only(top: 8),
                            title: Text(
                              'Hints',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Text(
                              'Tell apart cards with the same front.',
                              style: theme.textTheme.bodySmall,
                            ),
                            children: [
                              TextField(
                                controller: _disambiguationCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Front hint, both directions',
                                  hintText: 'e.g. fruit, vehicle',
                                  helperText: 'Shown on card fronts unless a direction-specific hint below is set.',
                                  helperMaxLines: 3,
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              _hintField(
                                provider,
                                CardDirection.targetToNative,
                              ),
                              _hintField(
                                provider,
                                CardDirection.nativeToTarget,
                              ),
                            ],
                          ),
                        ),
                        _mergeSection(provider),
                      ],
                      const SizedBox(height: 20),

                      // Part of speech / Category & Audio URL
                      TextField(
                        controller: _posCtrl,
                        decoration: InputDecoration(
                          labelText: widget.isNew
                              ? 'Part of speech *'
                              : 'Part of speech',
                          hintText: 'e.g. nouns, verbs',
                          errorText: _posError,
                          border: const OutlineInputBorder(),
                        ),
                        onChanged: (_) {
                          if (_posError != null) {
                            setState(() => _posError = null);
                          }
                        },
                      ),
                      const SizedBox(height: 16),
                      AudioEditFields(
                        audioUrl: _audioCtrl,
                        useAudio: _useAudio,
                        onUseAudioChanged: (value) =>
                            setState(() => _useAudio = value),
                        ttsText: _ttsCtrl,
                        spokenFallback: _targetWordCtrl,
                        // Optional fields say so only when adding a word.
                        ttsLabel: widget.isNew
                            ? 'TTS text (optional)'
                            : 'TTS text',
                        ttsHintText: _language(provider).ttsHint,
                        ttsHelperText:
                            'Spoken instead of the word when there is no '
                            'recording.',
                      ),
                      if (!widget.isNew) ...[
                        const SizedBox(height: 20),
                        TextField(
                          controller: _idCtrl,
                          decoration: const InputDecoration(
                            labelText: 'ID',
                            helperText: 'Same ID shares SRS progress. Blank uses word + meaning.',
                            helperMaxLines: 3,
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 20),

                        // SRS Direction Toggles
                        Card(
                          elevation: 0,
                          color: theme.colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.5),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: theme.colorScheme.outlineVariant,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Cards',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                _cardSwitch(
                                  theme,
                                  direction: CardDirection.targetToNative,
                                  title: _direction(context, toNative: true),
                                  defaultNote:
                                      'Off by default for verbs, adjectives',
                                  value: _enableTargetToNative,
                                  onChanged: (val) => setState(
                                    () => _enableTargetToNative = val,
                                  ),
                                ),
                                _cardSwitch(
                                  theme,
                                  direction: CardDirection.nativeToTarget,
                                  title:
                                      '${_direction(context, toNative: false)} (cloze)',
                                  defaultNote: 'Off by default for other cards',
                                  value: _enableNativeToTarget,
                                  onChanged: (val) => setState(
                                    () => _enableNativeToTarget = val,
                                  ),
                                ),
                                _readingSwitches(theme),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Collapsed: these are usually edited from the back of the
                        // card while reviewing.
                        Theme(
                          data: theme.copyWith(
                            dividerColor: Colors.transparent,
                          ),
                          child: ExpansionTile(
                            maintainState: true,
                            tilePadding: EdgeInsets.zero,
                            childrenPadding: const EdgeInsets.only(top: 8),
                            title: Text(
                              'Review notes',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Text(
                              'Per card. Also editable on the back of the card '
                              'while reviewing.',
                              style: theme.textTheme.bodySmall,
                            ),
                            children: [
                              MarkdownNotesField(
                                key: const ValueKey('review-notes-ko-en'),
                                label: _direction(context, toNative: true),
                                addLabel:
                                    'Add ${_direction(context, toNative: true)} review note',
                                controller: _targetToNativeBackNotesCtrl,
                              ),
                              MarkdownNotesField(
                                key: const ValueKey('review-notes-en-ko'),
                                label: _direction(context, toNative: false),
                                addLabel:
                                    'Add ${_direction(context, toNative: false)} review note',
                                controller: _nativeToTargetBackNotesCtrl,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                      ],

                      MarkdownNotesField(
                        key: const ValueKey('vocab-notes'),
                        label: 'Vocab notes',
                        addLabel: 'Add vocab note',
                        controller: _notesCtrl,
                      ),
                      const SizedBox(height: 24),

                      // Linked Sentences from Pool
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'Examples (${_sentenceIds.length + _draftSentences.length})',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          // Choosing from the pool is the default; a new sentence
                          // has to be checked for duplicates first.
                          if (widget.isNew) ...[
                            IconButton.filledTonal(
                              icon: const Icon(Icons.library_add_outlined),
                              tooltip: 'Add from pool',
                              onPressed: _openSentencePicker,
                            ),
                            const SizedBox(width: 4),
                            IconButton.outlined(
                              icon: const Icon(Icons.add),
                              tooltip: 'Create new sentence',
                              onPressed: _openCreateSentenceDialog,
                            ),
                          ] else ...[
                            IconButton.outlined(
                              icon: const Icon(Icons.library_add_outlined),
                              tooltip: 'Add from pool',
                              onPressed: _openSentencePicker,
                            ),
                            const SizedBox(width: 4),
                            IconButton.filledTonal(
                              icon: const Icon(Icons.add),
                              tooltip: 'Create new sentence',
                              onPressed: _openCreateSentenceDialog,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (_sentenceIds.isNotEmpty || _draftSentences.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            'Tap an example to edit its text and its **emphasis**.',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      if (widget.isNew) ..._suggestedExamples(provider, theme),
                      if (_sentenceIds.isEmpty && _draftSentences.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          alignment: Alignment.center,
                          child: Text(
                            widget.isNew
                                ? 'No examples yet. Choose from the pool, or create a new one with +.'
                                : 'No examples yet. Add one from the pool or create a new one.',
                            style: TextStyle(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      else if (_sentenceIds.isNotEmpty)
                        ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _sentenceIds.length,
                          itemBuilder: (ctx, i) {
                            final sentence = provider.getSentenceById(
                              _sentenceIds[i],
                            );
                            if (sentence == null) {
                              return const SizedBox.shrink();
                            }
                            final usesRecording =
                                _pendingUseAudio[sentence.id] ??
                                sentence.useAudio;

                            return _exampleCard(
                              onTap: () => _editLinkedSentence(sentence),
                              target: _markedFor(sentence).target,
                              translation: _markedFor(sentence).translation,
                              notes: _fieldsFor(sentence).notes,
                              theme: theme,
                              audioChoice: SentenceAudioChoice(
                                hasRecording: sentence.hasAudioUrl,
                                useAudio: usesRecording,
                                onChanged: (value) => setState(
                                  () => _pendingUseAudio[sentence.id] = value,
                                ),
                              ),
                              actions: [
                                AudioButton(
                                  audioUrl: usesRecording
                                      ? sentence.audioUrl
                                      : null,
                                  fallbackText: sentence.speechText,
                                  compact: true,
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    color: Colors.red,
                                  ),
                                  tooltip: 'Unlink from word',
                                  onPressed: () {
                                    setState(() {
                                      _sentenceIds.removeAt(i);
                                    });
                                  },
                                ),
                              ],
                            );
                          },
                        ),
                      for (var i = 0; i < _draftSentences.length; i++)
                        _draftSentenceCard(i, theme),
                    ],
                  ),
                ),
              ),

              // Footer Actions
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 12),
                    FilledButton(onPressed: _save, child: const Text('Save')),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return ListenableBuilder(
      listenable: _fields,
      builder: (context, child) =>
          UnsavedChangesScope(hasChanges: _hasChanges, child: child!),
      child: dialog,
    );
  }

  /// Whether the form differs from what it opened with. An edit undone by
  /// hand counts as no change.
  bool get _hasChanges => !listEquals(_formState(), _openedState);

  /// Everything Save would write, flattened to compare with [_openedState]:
  /// the fields, the card switches, the examples and the edits waiting for
  /// Save. Draft examples are edited in place, so their fields are copied.
  List<Object?> _formState() => [
    for (final controller in _controllers) controller.text,
    _useAudio,
    _enableTargetToNative,
    _enableNativeToTarget,
    for (final direction in CardDirection.readingCards)
      _enableReading[direction] ?? false,
    ..._sentenceIds,
    '|',
    for (final draft in _draftSentences) ...[
      draft.id,
      draft.targetText,
      draft.translationText,
      draft.audioUrl,
      draft.ttsText,
      draft.notes,
      draft.useAudio,
    ],
    '|',
    for (final MapEntry(:key, :value) in _pendingEmphasis.entries) ...[
      key,
      value.target,
      value.translation,
    ],
    '|',
    for (final MapEntry(:key, :value) in _pendingUseAudio.entries) ...[
      key,
      value,
    ],
    '|',
    for (final MapEntry(:key, :value) in _pendingSentenceFields.entries) ...[
      key,
      value.audioUrl,
      value.ttsText,
      value.notes,
    ],
    '|',
    for (final hints in _pendingHints.values) ...[
      for (final MapEntry(:key, :value) in hints.entries) ...[key, value],
      '|',
    ],
  ];

  List<TextEditingController> get _controllers => [
    _targetWordCtrl,
    _translationCtrl,
    _readingCtrl,
    _simplifiedCtrl,
    _traditionalCtrl,
    _hanjaCtrl,
    _kanjiCtrl,
    _onyomiCtrl,
    _kunyomiCtrl,
    _pinyinCtrl,
    _jyutpingCtrl,
    _zhuyinCtrl,
    _variantsCtrl,
    _posCtrl,
    _audioCtrl,
    _ttsCtrl,
    _notesCtrl,
    _disambiguationCtrl,
    _targetToNativeHintCtrl,
    _nativeToTargetHintCtrl,
    _targetToNativeBackNotesCtrl,
    _nativeToTargetBackNotesCtrl,
    _idCtrl,
  ];

  @override
  void dispose() {
    _targetWordCtrl.dispose();
    _translationCtrl.dispose();
    _readingCtrl.dispose();
    _simplifiedCtrl.dispose();
    _traditionalCtrl.dispose();
    _hanjaCtrl.dispose();
    _kanjiCtrl.dispose();
    _onyomiCtrl.dispose();
    _kunyomiCtrl.dispose();
    _pinyinCtrl.dispose();
    _jyutpingCtrl.dispose();
    _zhuyinCtrl.dispose();
    _variantsCtrl.dispose();
    _posCtrl.dispose();
    _audioCtrl.dispose();
    _ttsCtrl.dispose();
    _notesCtrl.dispose();
    _disambiguationCtrl.dispose();
    _targetToNativeBackNotesCtrl.dispose();
    _nativeToTargetBackNotesCtrl.dispose();
    _idCtrl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _targetWordCtrl = TextEditingController();
    _translationCtrl = TextEditingController();
    _readingCtrl = TextEditingController();
    _simplifiedCtrl = TextEditingController();
    _traditionalCtrl = TextEditingController();
    _hanjaCtrl = TextEditingController();
    _kanjiCtrl = TextEditingController();
    _onyomiCtrl = TextEditingController();
    _kunyomiCtrl = TextEditingController();
    _pinyinCtrl = TextEditingController();
    _jyutpingCtrl = TextEditingController();
    _zhuyinCtrl = TextEditingController();
    _variantsCtrl = TextEditingController();
    _posCtrl = TextEditingController();
    _audioCtrl = TextEditingController();
    _ttsCtrl = TextEditingController();
    _notesCtrl = TextEditingController();
    _disambiguationCtrl = TextEditingController();
    _targetToNativeHintCtrl = TextEditingController();
    _nativeToTargetHintCtrl = TextEditingController();
    _targetToNativeBackNotesCtrl = TextEditingController();
    _nativeToTargetBackNotesCtrl = TextEditingController();
    _idCtrl = TextEditingController();
    _originalId = widget.vocab.id;
    _loadFromVocab();
    _fillInSuggestions();
    _draftSentences.addAll(widget.draftExamples);
    _openedState = _formState();
    _fields = Listenable.merge(_controllers);
  }

  /// Puts [VocabEditDialog.suggestedChanges] in their fields.
  void _fillInSuggestions() {
    for (final MapEntry(key: field, value: text)
        in widget.suggestedChanges.entries) {
      switch (field) {
        case EntryChangeSuggestions.meaningField:
          _translationCtrl.text = text;
        case VocabSource.readingField:
          _readingCtrl.text = text;
        case VocabSource.simplifiedField:
          _simplifiedCtrl.text = text;
        case VocabSource.traditionalField:
          _traditionalCtrl.text = text;
        case VocabSource.hanjaField:
          _hanjaCtrl.text = text;
        case VocabSource.kanjiField:
          _kanjiCtrl.text = text;
        case VocabSource.variantsField:
          _variantsCtrl.text = text;
        case VocabSource.onyomiField:
          _onyomiCtrl.text = text;
        case VocabSource.kunyomiField:
          _kunyomiCtrl.text = text;
        case VocabSource.pinyinField:
          _pinyinCtrl.text = text;
        case VocabSource.jyutpingField:
          _jyutpingCtrl.text = text;
        case VocabSource.zhuyinField:
          _zhuyinCtrl.text = text;
      }
    }
  }

  /// Whether the form opened with changes that are not saved yet.
  late final bool _hasSuggestions = !EntryChangeSuggestions.areSaved(
    widget.suggestedChanges,
    widget.vocab,
  );

  /// The text under a field: its [helper], and above it what a suggestion
  /// replaced, to compare and to put back, as after a split
  /// ([SplitUpdateDialog]). [saved] is the field's text as saved.
  String? _helperWithOld(
    TextEditingController controller,
    String saved, [
    String? helper,
  ]) => _hasSuggestions && saved.isNotEmpty && controller.text != saved
      ? ['Was: $saved', ?helper].join('\n')
      : helper;

  /// Fills the form with the word as saved: on opening, and again when a
  /// chat opened from here changed the word while the form had no edits.
  void _loadFromVocab() {
    final vocab = widget.vocab;
    _targetWordCtrl.text = vocab.targetWord;
    _translationCtrl.text = vocab.translation;
    _readingCtrl.text = vocab.reading;
    _simplifiedCtrl.text = vocab.simplified;
    _traditionalCtrl.text = vocab.traditional;
    _hanjaCtrl.text = vocab.hanja;
    _kanjiCtrl.text = vocab.kanji;
    _onyomiCtrl.text = vocab.onyomi;
    _kunyomiCtrl.text = vocab.kunyomi;
    _pinyinCtrl.text = vocab.pinyin;
    _jyutpingCtrl.text = vocab.jyutping;
    _zhuyinCtrl.text = vocab.zhuyin;
    _variantsCtrl.text = vocab.variants;
    _posCtrl.text = vocab.pos;
    _audioCtrl.text = vocab.audioUrl ?? '';
    _useAudio = vocab.useAudio;
    _ttsCtrl.text = vocab.ttsText ?? '';
    _notesCtrl.text = vocab.notes;
    _disambiguationCtrl.text = vocab.disambiguation;
    _targetToNativeHintCtrl.text = vocab.cardTargetToNative.frontHint;
    _nativeToTargetHintCtrl.text = vocab.cardNativeToTarget.frontHint;
    _targetToNativeBackNotesCtrl.text = vocab.cardTargetToNative.backNotes;
    _nativeToTargetBackNotesCtrl.text = vocab.cardNativeToTarget.backNotes;
    _idCtrl.text = vocab.idIsExplicit ? vocab.id : '';
    _enableTargetToNative = vocab.cardTargetToNative.isEnabled;
    _enableNativeToTarget = vocab.cardNativeToTarget.isEnabled;
    _enableReading
      ..clear()
      ..addAll({
        for (final direction in CardDirection.readingCards)
          direction: vocab.cardOf(direction)?.isEnabled ?? false,
      });
    _sentenceIds = List<String>.from(vocab.sentenceIds);
  }

  /// The word in the title bar. A saved word's opens the character zoom on
  /// a tap, as in a lesson's word list.
  Widget _title(ThemeData theme) {
    final text = Text(
      widget.isNew
          ? 'Add vocabulary'
          : widget.copyOf != null
          ? 'Copy of ${widget.copyOf!.targetWord}'
          : widget.vocab.targetWord,
      style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
      overflow: TextOverflow.ellipsis,
    );
    if (widget.isNew || widget.copyOf != null) return text;
    return Align(
      alignment: Alignment.centerLeft,
      child: CharacterZoom.tappable(
        context: context,
        vocab: widget.vocab,
        language: _lesson(context)?.targetLanguage,
        child: text,
      ),
    );
  }

  /// The lessons a saved word is in, to open from its chips: the lesson it
  /// was opened from first, then the others that share the word (its id),
  /// in library order. None for a word being added or copied, and none in
  /// a study session, which opening a lesson would leave.
  List<Lesson> _lessonsOfWord(AppProvider provider) {
    if (!_isSaved ||
        widget.isNew ||
        widget.copyOf != null ||
        widget.suggestedChanges.isNotEmpty ||
        widget.inStudySession) {
      return const [];
    }
    final id = widget.vocab.id;
    // A lookup by the word's id: a shared word's lessons are found in
    // every language's, as [_isSaved] finds the word.
    final lessons = provider.lessons
        .where((lesson) => lesson.vocabularies.any((v) => v.id == id))
        .toList();
    final opened = lessons.indexWhere((l) => l.id == widget.lessonId);
    if (opened > 0) lessons.insert(0, lessons.removeAt(opened));
    return lessons;
  }

  /// The lessons of the word under the title (#527), on one line: a book
  /// icon, then a chip for each lesson, as many as fit, then a *+N* chip
  /// with a menu of the rest. A chip closes the editor, asking first about
  /// edits not saved as Close does, then opens its lesson at this word in
  /// its vocabulary list.
  Widget _lessonChips(List<Lesson> lessons, ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 20, 12),
      child: Row(
        key: const ValueKey('word-lessons'),
        children: [
          Icon(
            Icons.menu_book_outlined,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
            semanticLabel: 'In',
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: OneLineChips(
                chips: [
                  for (final lesson in lessons)
                    ActionChip(
                      key: ValueKey('open-lesson-${lesson.id}'),
                      label: Text(
                        lesson.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      tooltip: 'Open ${lesson.displayTitle} at this word',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _openLesson(lesson.id),
                    ),
                ],
                overflow: (hidden) =>
                    _moreLessonsChip(lessons.sublist(lessons.length - hidden)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The *+N* chip ending the line of lessons when [hidden] don't fit: a
  /// menu of them.
  Widget _moreLessonsChip(List<Lesson> hidden) {
    return PopupMenuButton<String>(
      key: ValueKey('more-lessons-${hidden.length}'),
      tooltip: 'More lessons',
      onSelected: _openLesson,
      itemBuilder: (_) => [
        for (final lesson in hidden)
          PopupMenuItem(
            key: ValueKey('open-lesson-item-${lesson.id}'),
            value: lesson.id,
            child: ListTile(
              leading: const Icon(Icons.menu_book_outlined),
              title: Text(
                lesson.displayTitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              contentPadding: EdgeInsets.zero,
            ),
          ),
      ],
      child: Chip(
        label: Text('+${hidden.length}'),
        visualDensity: VisualDensity.compact,
      ),
    );
  }

  /// Closes the editor, asking first about edits not saved as Close does,
  /// then opens the lesson [lessonId] at this word.
  void _openLesson(String lessonId) {
    Navigator.of(context).maybePop(_OpenLessonRequest(lessonId));
  }

  /// One card's switch, with its saved state (New, Due, its interval) and
  /// recent Agains ([SrsCard.recentAgains]), and an Unsuspend button that applies at once when it is
  /// suspended, as tapping its chip in a lesson's word list does.
  Widget _cardSwitch(
    ThemeData theme, {
    required CardDirection direction,
    required String title,
    required String defaultNote,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    // A reading card the word has none of yet has no state to show.
    final card = widget.vocab.cardOf(direction);
    final saved = _isSaved && card != null;
    final status = [
      // A hidden card says so by its switch.
      if (saved && card.isEnabled) cardStatusLabel(card),
      if (saved && card.recentAgains > 0) recentAgainsLabel(card),
    ].join(' · ');
    return SwitchListTile(
      key: ValueKey('card-switch-${direction.name}'),
      title: Text(title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(defaultNote),
          if (status.isNotEmpty)
            Text(
              status,
              key: ValueKey('card-status-${direction.name}'),
              style: TextStyle(color: theme.colorScheme.primary),
            ),
          if (saved && card.isEnabled && card.isSuspended)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: ValueKey('unsuspend-${direction.name}'),
                icon: const Icon(Icons.play_circle_outline),
                label: const Text('Unsuspend'),
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: () =>
                    context.read<AppProvider>().setCardSuspended(card, false),
              ),
            ),
        ],
      ),
      value: value,
      onChanged: onChanged,
    );
  }

  /// The switches of the reading cards the word, as the form has it now,
  /// can ask (#470): from the word, from its meaning, or a kanji's on'yomi
  /// and kun'yomi. They follow the fields as they are typed in, so a
  /// reading typed in offers its cards at once. A card switched on whose
  /// reading is then cleared keeps its switch, off reviews, until Save.
  Widget _readingSwitches(ThemeData theme) {
    final fields = Listenable.merge([
      _targetWordCtrl,
      _translationCtrl,
      _readingCtrl,
      _hanjaCtrl,
      _kanjiCtrl,
      _onyomiCtrl,
      _kunyomiCtrl,
      _pinyinCtrl,
      _jyutpingCtrl,
      _zhuyinCtrl,
      _posCtrl,
    ]);
    return ListenableBuilder(
      listenable: fields,
      builder: (context, _) {
        final lesson = _lesson(context);
        final offered = _draftForCards().readingPrompts(
          LanguageSupport.of(lesson?.targetLanguage),
        );
        if (offered.isEmpty) return const SizedBox.shrink();
        final on = offered.keys
            .where((direction) => _enableReading[direction] ?? false)
            .length;
        // Collapsed, so the two cards every word has stay in view, unless
        // a reading card was on when the editor opened.
        return Theme(
          data: theme.copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            key: const ValueKey('reading-cards'),
            initiallyExpanded: CardDirection.readingCards.any(
              (direction) => widget.vocab.cardOf(direction)?.isEnabled ?? false,
            ),
            maintainState: true,
            tilePadding: const EdgeInsets.symmetric(horizontal: 16),
            title: Text('Reading cards', style: theme.textTheme.bodyLarge),
            subtitle: Text(
              on == 0 ? 'Off' : '$on on',
              style: theme.textTheme.bodySmall,
            ),
            children: [
              for (final direction in CardDirection.readingCards)
                if (offered[direction] case final prompt?)
                  _cardSwitch(
                    theme,
                    direction: direction,
                    title: Lesson.cardLabelOf(lesson, direction),
                    defaultNote:
                        '${_promptFront(direction, prompt.front)} ➔ '
                        '${_promptAnswer(lesson, direction, prompt.answer)}',
                    value: _enableReading[direction] ?? false,
                    onChanged: (val) =>
                        setState(() => _enableReading[direction] = val),
                  ),
            ],
          ),
        );
      },
    );
  }

  /// The word as the form has it now, for the reading cards it can ask.
  VocabItem _draftForCards() => VocabItem(
    targetWord: _targetWordCtrl.text.trim(),
    translation: _translationCtrl.text.trim(),
    reading: _readingCtrl.text.trim(),
    hanja: _hanjaCtrl.text.trim(),
    kanji: _kanjiCtrl.text.trim(),
    onyomi: _onyomiCtrl.text.trim(),
    kunyomi: _kunyomiCtrl.text.trim(),
    pinyin: _pinyinCtrl.text.trim(),
    jyutping: _jyutpingCtrl.text.trim(),
    zhuyin: _zhuyinCtrl.text.trim(),
    pos: _posCtrl.text.trim(),
    sectionPath: widget.vocab.sectionPath.isEmpty
        ? null
        : widget.vocab.sectionPath,
  );

  /// A reading card's front, as its switch names it: the word, or the
  /// meaning, cut short.
  static String _promptFront(CardDirection direction, String front) {
    final text = direction.front == CardFront.meaning ? '“$front”' : front;
    return text.length > 24 ? '${text.substring(0, 23)}…' : text;
  }

  /// A reading card's answer as its switch names it, alternatives joined.
  static String _promptAnswer(
    Lesson? lesson,
    CardDirection direction,
    String answer,
  ) {
    // In the reading's own system: pinyin with tone marks in any lesson.
    final language = VocabItem.answerLanguage(
      direction.answer,
      lesson?.targetLanguage ?? '',
    );
    final support = LanguageSupport.of(language);
    return VocabItem.variantsOf(answer)
        .map((reading) => support.displayReading(reading, language))
        .join(' / ');
  }

  /// *Ask AI* from the ⋮ menu: the word's chat, as *Ask AI* opens it in a
  /// study session, without a sentence. The chat saves to the word itself
  /// (examples it adds, an update after a split it offers, changes it
  /// suggests), so afterwards a form without edits is filled in again from
  /// the word. One with edits takes the examples added and the text of the
  /// fields not edited here, which Save would otherwise undo.
  Future<void> _askAi() async {
    final lesson = _lesson(context);
    if (lesson == null) return;
    final vocab = widget.vocab;
    final unedited = !_hasChanges;
    final examplesBefore = vocab.sentenceIds.toSet();
    final typed = [for (final controller in _controllers) controller.text];
    await showDialog<void>(
      context: context,
      builder: (_) => AiDiscussionDialog(
        discussionId: AiDiscussionIds.forVocab(vocab.id),
        targetWord: vocab.targetWord,
        translation: vocab.translation,
        targetLanguage: lesson.targetLanguage,
        meaningLanguage: lesson.aiMeaningLanguage,
        categories: vocab.categoryLabels,
        vocab: vocab,
      ),
    );
    if (!mounted) return;
    setState(() {
      // A word given another ID in the chat's editor is saved under it.
      _originalId = vocab.id;
      if (unedited) {
        _loadFromVocab();
        _openedState = _formState();
        return;
      }
      _loadUneditedText(typed);
      for (final id in vocab.sentenceIds) {
        if (!examplesBefore.contains(id) && !_sentenceIds.contains(id)) {
          _sentenceIds.add(id);
        }
      }
    });
  }

  /// Takes the word's saved text into the fields not edited here, and leaves
  /// the switches and examples. [typed] is the text of [_controllers], whose
  /// edits stay.
  void _loadUneditedText(List<String> typed) {
    final useAudio = _useAudio;
    final toNative = _enableTargetToNative;
    final toTarget = _enableNativeToTarget;
    final reading = Map.of(_enableReading);
    final sentenceIds = _sentenceIds;
    _loadFromVocab();
    _useAudio = useAudio;
    _enableTargetToNative = toNative;
    _enableNativeToTarget = toTarget;
    _enableReading.addAll(reading);
    _sentenceIds = sentenceIds;
    for (final (index, controller) in _controllers.indexed) {
      // [_formState] starts with the text of the same fields.
      if (typed[index] != _openedState[index]) controller.text = typed[index];
    }
  }

  /// *Reset SRS…* from the ⋮ menu.
  Future<void> _resetSrs() async {
    await confirmResetVocabSrs(context, widget.vocab);
  }

  /// *Delete…* from the ⋮ menu: closes the editor once the word is gone,
  /// dropping unsaved edits with it.
  Future<void> _delete() async {
    final deleted = await confirmDeleteVocab(
      context,
      widget.lessonId!,
      widget.vocab,
    );
    if (deleted && mounted) Navigator.of(context).pop();
  }

  /// Opens the editor again over this one, on a copy of the word as it is
  /// saved ([VocabItem.copyAsNewWord]), to be saved as a new word in the
  /// same lesson. Edits not yet saved here are not in the copy, and stay
  /// here to be saved or dropped.
  /// The title bar's ⋮ menu of a saved word: *Copy as new word*, with
  /// AI features on, *Split off another sense…* (#377), off without a key,
  /// and *Undo split…* when the word was split from or into another (#478).
  Widget _moreMenu() {
    final provider = context.watch<AppProvider>();
    final splits = provider.undoableSplitsOf(widget.vocab.id);
    final updatable = provider.updatableSplitsOf(widget.vocab.id);
    return PopupMenuButton<String>(
      tooltip: 'More word actions',
      onSelected: (action) => switch (action) {
        'copy' => _copyAsNewWord(),
        'split' => _splitOffSense(),
        'undo-split' => _undoSplit(),
        'update-split' => _updateAfterSplit(),
        'ai' => _askAi(),
        'reset' => _resetSrs(),
        'delete' => _delete(),
        _ => null,
      },
      itemBuilder: (_) => [
        if (provider.showAi && !widget.inStudySession)
          PopupMenuItem(
            value: 'ai',
            child: ListTile(
              leading: const Icon(Icons.forum_outlined),
              title: const Text('Ask AI'),
              subtitle:
                  provider
                      .getAiDiscussion(
                        AiDiscussionIds.forVocab(widget.vocab.id),
                      )
                      .isEmpty
                  ? null
                  : const Text('Continue the saved chat'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        const PopupMenuItem(
          value: 'copy',
          child: ListTile(
            leading: Icon(Icons.copy_all_outlined),
            title: Text('Copy as new word'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        if (provider.showAi)
          PopupMenuItem(
            value: 'split',
            enabled: provider.canUseAi,
            child: const ListTile(
              leading: Icon(Icons.call_split),
              title: Text('Split off another sense…'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        if (updatable.isNotEmpty)
          const PopupMenuItem(
            value: 'update-split',
            child: ListTile(
              leading: Icon(Icons.edit_note),
              title: Text('Update after split…'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        if (splits.isNotEmpty)
          PopupMenuItem(
            value: 'undo-split',
            child: ListTile(
              leading: const Icon(Icons.undo),
              title: const Text('Undo split…'),
              subtitle: splits.length == 1 ? Text(splits.single.label) : null,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        if (!widget.inStudySession) ...[
          const PopupMenuDivider(),
          const PopupMenuItem(
            value: 'reset',
            child: ListTile(
              leading: Icon(Icons.restart_alt),
              title: Text('Reset SRS…'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          const PopupMenuItem(
            value: 'delete',
            child: ListTile(
              leading: Icon(Icons.delete_outline, color: Colors.red),
              title: Text('Delete…'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ],
      ],
    );
  }

  /// *Update after split…*: picks one of the splits off this word when there
  /// are several, then offers [SplitUpdateDialog] for it.
  Future<void> _updateAfterSplit() async {
    final splits = context.read<AppProvider>().updatableSplitsOf(
      widget.vocab.id,
    );
    if (splits.isEmpty) return;
    final record = splits.length == 1
        ? splits.single
        : await showDialog<VocabSplitRecord>(
            context: context,
            builder: (_) => SplitPickerDialog(
              splits: splits,
              title: 'Update after which split?',
            ),
          );
    if (record == null || !mounted) return;
    await _offerUpdate(record.newId);
  }

  /// Offers to change this word after the word [newId] was split off it
  /// ([offerSplitUpdate]), and keeps this form in step with what is saved.
  /// When nothing else was edited here, the form stays unchanged.
  Future<void> _offerUpdate(String newId) async {
    final provider = context.read<AppProvider>();
    final record = provider.splitInto(newId);
    if (record == null || record.originalId != widget.vocab.id) return;
    await offerSplitUpdate(
      context,
      record,
      apply: (change) async {
        final unedited = !_hasChanges;
        await provider.updateOriginalAfterSplit(
          record.id,
          meaning: change.meaning,
          reading: change.reading,
          forms: change.forms,
          details: change.details,
          ttsText: change.ttsText,
          move: change.move,
          newWordDetails: change.newWordDetails,
        );
        if (!mounted) return;
        setState(() {
          _translationCtrl.text = widget.vocab.translation;
          _readingCtrl.text = widget.vocab.reading;
          _simplifiedCtrl.text = widget.vocab.simplified;
          _traditionalCtrl.text = widget.vocab.traditional;
          _hanjaCtrl.text = widget.vocab.hanja;
          _kanjiCtrl.text = widget.vocab.kanji;
          _variantsCtrl.text = widget.vocab.variants;
          _onyomiCtrl.text = widget.vocab.onyomi;
          _kunyomiCtrl.text = widget.vocab.kunyomi;
          _pinyinCtrl.text = widget.vocab.pinyin;
          _jyutpingCtrl.text = widget.vocab.jyutping;
          _zhuyinCtrl.text = widget.vocab.zhuyin;
          _posCtrl.text = widget.vocab.pos;
          _disambiguationCtrl.text = widget.vocab.disambiguation;
          _targetToNativeHintCtrl.text =
              widget.vocab.cardTargetToNative.frontHint;
          _nativeToTargetHintCtrl.text =
              widget.vocab.cardNativeToTarget.frontHint;
          _ttsCtrl.text = widget.vocab.ttsText ?? '';
          _sentenceIds = [
            for (final id in _sentenceIds)
              if (!change.move.contains(id)) id,
          ];
          if (unedited) _openedState = _formState();
        });
      },
    );
  }

  /// Undoes a split of this word, asking first ([pickAndUndoSplit]). When
  /// this word is the one removed, the editor closes.
  Future<void> _undoSplit() async {
    final undone = await pickAndUndoSplit(context, widget.vocab.id);
    if (undone == null || !mounted) return;
    if (undone.newId == widget.vocab.id) Navigator.of(context).pop();
  }

  /// Asks the AI for other senses of this word and opens those picked as
  /// new words ([showSplitOffSense]).
  Future<void> _splitOffSense() async {
    final lessonId = widget.lessonId!;
    final provider = context.read<AppProvider>();
    final lesson = provider.lessons
        .where((lesson) => lesson.id == lessonId)
        .firstOrNull;
    final added = await showSplitOffSense(
      context,
      widget.vocab,
      lessonId: lessonId,
      targetLanguage: lesson?.targetLanguage ?? '',
      meaningLanguage: lesson?.meaningLanguage ?? '',
      afterSave: (word) => _offerUpdate(word.id),
    );
    if (added.isEmpty || !mounted) return;
    final message = added.length == 1
        ? 'Added "${added.single.targetWord}" as a new word.'
        : 'Added ${added.length} new words from "${widget.vocab.targetWord}".';
    showSplitUndoSnackBar(ScaffoldMessenger.of(context), provider, [
      for (final word in added) word.id,
    ], text: message);
  }

  Future<void> _copyAsNewWord() async {
    final copy = widget.vocab.copyAsNewWord();
    final saved = await VocabEditDialog.show(
      context,
      copy,
      lessonId: widget.lessonId,
      copyOf: widget.vocab,
    );
    if (saved != true || !mounted) return;
    await _offerUpdate(copy.id);
    if (!mounted) return;
    showSplitUndoSnackBar(
      ScaffoldMessenger.of(context),
      context.read<AppProvider>(),
      [copy.id],
      text: 'Added "${copy.targetWord}" as a new word.',
    );
  }

  void _applyChoice(CardDirection direction, SimilarMeaningsChoice choice) {
    final controller = direction == CardDirection.nativeToTarget
        ? _nativeToTargetHintCtrl
        : _targetToNativeHintCtrl;
    setState(() {
      if (choice.targetHint != null) controller.text = choice.targetHint!;
      _pendingHints[direction]!
        ..clear()
        ..addAll(choice.otherHints);
    });
  }

  Widget _duplicateFrontWarning(AppProvider provider, CardDirection direction) {
    final duplicates = provider.getDuplicateFrontVocabularies(
      widget.vocab,
      direction,
      language: _lesson(context)?.targetLanguage,
    );
    if (duplicates.isEmpty) return const SizedBox.shrink();

    final directionLabel =
        '${_direction(context, toNative: direction == CardDirection.targetToNative)} card';
    final meanings = duplicates
        .map((vocab) => '${vocab.targetWord} — ${vocab.translation}')
        .join('; ');
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        '$directionLabel has the same front prompt as another enabled card: '
        '$meanings. Add a front hint for this card under Hints to tell them apart.',
        style: TextStyle(
          color: Theme.of(context).colorScheme.error,
          fontSize: 12,
        ),
      ),
    );
  }

  /// The example [sentence] as this word shows it: its pending edit, else the
  /// word's saved emphasis, else the plain pool text.
  ({String target, String translation}) _markedFor(Sentence sentence) =>
      _pendingEmphasis[sentence.id] ??
      (
        target: widget.vocab.targetTextFor(sentence),
        translation: widget.vocab.translationTextFor(sentence),
      );

  /// The sentence's own fields as this form shows them: pending edits, else
  /// what the pool has.
  _SentenceFields _fieldsFor(Sentence sentence) =>
      _pendingSentenceFields[sentence.id] ??
      (
        audioUrl: sentence.audioUrl,
        ttsText: sentence.ttsText,
        notes: sentence.notes,
      );

  /// Sentence notes under an example; nothing when there are none.
  Widget _notesView(String notes, ThemeData theme) {
    if (notes.trim().isEmpty) return const SizedBox.shrink();
    return Container(
      key: const ValueKey('example-notes'),
      width: double.infinity,
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
      ),
      // A tap on the example card selects or edits it; selectable text
      // would take it.
      child: MarkdownContent(content: notes, selectable: false),
    );
  }

  /// How many other words list [sentenceId] as an example.
  int _otherUsers(AppProvider provider, String sentenceId) => provider.lessons
      .expand((lesson) => lesson.vocabularies)
      .where(
        (vocab) =>
            !identical(vocab, widget.vocab) &&
            vocab.sentenceIds.contains(sentenceId),
      )
      .length;

  /// Picks [sentence] from the pool: the word's emphasis is edited first, and
  /// everything is applied on Save with the rest of the word.
  Future<void> _editAndLinkSentence({
    required BuildContext context,
    required Sentence sentence,
    required StateSetter setSheetState,
  }) async {
    final edited = await _editEmphasis(
      target: sentence.targetText,
      translation: sentence.translationText,
      otherUsers: _otherUsers(this.context.read<AppProvider>(), sentence.id),
      fromPool: true,
      sentence: sentence,
    );
    if (edited == null || !mounted) return;

    _pendingEmphasis[sentence.id] = edited;
    if (context.mounted) {
      setSheetState(() {
        if (!_sentenceIds.contains(sentence.id)) _sentenceIds.add(sentence.id);
      });
    }
    setState(() {});
  }

  /// Edits an example for this word: its text, which is the same sentence for
  /// every word that uses it, and the `**` emphasis, which is this word's own.
  /// [otherUsers] other words share the sentence and are warned about.
  ///
  /// A pool sentence ([fromPool]) opens with its text locked, so toggling
  /// emphasis cannot change the sentence by accident; *Edit text* unlocks it.
  Future<({String target, String translation})?> _editEmphasis({
    required String target,
    required String translation,
    int otherUsers = 0,
    bool fromPool = false,
    Sentence? sentence,
  }) async {
    var textEditable = !fromPool;
    // The sentence's own fields, offered when [sentence] is given. A draft
    // takes them at once; a pool sentence's wait for Save.
    final fields = sentence == null ? null : _fieldsFor(sentence);
    final audioCtrl = TextEditingController(text: fields?.audioUrl ?? '');
    final ttsCtrl = TextEditingController(text: fields?.ttsText ?? '');
    final notesCtrl = TextEditingController(text: fields?.notes ?? '');
    var useAudio = sentence == null
        ? true
        : _pendingUseAudio[sentence.id] ?? sentence.useAudio;
    final targetCtrl = TextEditingController(
      text: Sentence.suggestEmphasis(
        target,
        _targetWordCtrl.text,
        target: _language(context.read<AppProvider>()),
      ),
    );
    final translationCtrl = TextEditingController(
      text: Sentence.suggestEmphasis(
        translation,
        _translationCtrl.text,
        meaning: _meaningLanguage(context.read<AppProvider>()),
        isVerb: _isVerb,
      ),
    );
    final result = await showDialog<({String target, String translation})>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final targetOk = Sentence.hasEmphasis(targetCtrl.text);
          final theme = Theme.of(dialogContext);
          return AlertDialog(
            title: const Text('Edit Example'),
            content: SizedBox(
              width: 520,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (otherUsers > 0 && textEditable) ...[
                      Text(
                        'This sentence is also used by $otherUsers other '
                        '${otherUsers == 1 ? 'word' : 'words'}. Changing '
                        'its text changes it for all of them; only the ** '
                        'emphasis is yours alone.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (!textEditable)
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${EmphasisField.howTo('a part')}. The text '
                              'is locked.',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                          TextButton.icon(
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('Edit text'),
                            onPressed: () =>
                                setDialogState(() => textEditable = true),
                          ),
                        ],
                      ),
                    const SizedBox(height: 8),
                    EmphasisField(
                      controller: targetCtrl,
                      textEditable: textEditable,
                      minLines: 1,
                      maxLines: 5,
                      onChanged: (_) => setDialogState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Sentence',
                        helperText: textEditable
                            ? '${EmphasisField.howTo('a part')}, or wrap '
                                  'it in **double asterisks**.'
                            : null,
                        helperMaxLines: 2,
                        errorText: targetOk ? null : _needsEmphasis,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Cloze: ${Sentence.clozeOf(targetCtrl.text, targetWord: _targetWordCtrl.text, target: _language(context.read<AppProvider>()))}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    const SizedBox(height: 12),
                    EmphasisField(
                      controller: translationCtrl,
                      textEditable: textEditable,
                      minLines: 1,
                      maxLines: 5,
                      onChanged: (_) => setDialogState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Translation',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    if (sentence != null) ...[
                      const SizedBox(height: 16),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          otherUsers > 0
                              ? 'Audio, TTS and notes belong to the sentence, '
                                    'shared with $otherUsers other '
                                    '${otherUsers == 1 ? 'word' : 'words'}. '
                                    'Changing them changes it for all of them.'
                              : 'Audio, TTS and notes belong to the sentence, '
                                    'not to this word.',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      const SizedBox(height: 8),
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
                        key: const ValueKey('example-notes-field'),
                        label: 'Sentence notes',
                        addLabel: 'Add sentence note',
                        controller: notesCtrl,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: targetOk
                    ? () => Navigator.pop(dialogContext, (
                        target: targetCtrl.text.trim(),
                        translation: translationCtrl.text.trim(),
                      ))
                    : null,
                child: const Text('Apply'),
              ),
            ],
          );
        },
      ),
    );
    if (result != null && sentence != null) {
      final audioUrl = audioCtrl.text.trim();
      final edited = (
        audioUrl: audioUrl.isEmpty ? null : audioUrl,
        ttsText: TtsText.clean(ttsCtrl.text),
        notes: notesCtrl.text.trim(),
      );
      if (_draftSentences.contains(sentence)) {
        sentence
          ..audioUrl = edited.audioUrl
          ..ttsText = edited.ttsText
          ..notes = edited.notes
          ..useAudio = useAudio;
      } else {
        _pendingSentenceFields[sentence.id] = edited;
        _pendingUseAudio[sentence.id] = useAudio;
      }
    }
    _disposeAfterRouteExit([
      targetCtrl,
      translationCtrl,
      audioCtrl,
      ttsCtrl,
      notesCtrl,
    ]);
    return result;
  }

  Future<void> _editLinkedSentence(Sentence sentence) async {
    final current = _markedFor(sentence);
    final edited = await _editEmphasis(
      target: current.target,
      translation: current.translation,
      otherUsers: _otherUsers(context.read<AppProvider>(), sentence.id),
      fromPool: true,
      sentence: sentence,
    );
    if (edited == null || !mounted) return;
    setState(() => _pendingEmphasis[sentence.id] = edited);
  }

  Future<void> _editDraftSentence(int index) async {
    final sentence = _draftSentences[index];
    final edited = await _editEmphasis(
      target: sentence.targetText,
      translation: sentence.translationText,
      sentence: sentence,
    );
    if (edited == null || !mounted) return;
    setState(() {
      sentence
        ..targetText = edited.target
        ..translationText = edited.translation;
    });
  }

  Widget _hintField(AppProvider provider, CardDirection direction) {
    final enKo = direction == CardDirection.nativeToTarget;
    final pending = _pendingHints[direction]!.length;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: enKo
                ? _nativeToTargetHintCtrl
                : _targetToNativeHintCtrl,
            decoration: InputDecoration(
              labelText: '${_direction(context, toNative: !enKo)} front hint',
              hintText: enKo ? 'e.g. general size' : 'e.g. fruit',
              border: const OutlineInputBorder(),
              suffixIcon: _hintSuffix(provider, direction),
            ),
          ),
          if (pending > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Hints for $pending similar word(s) will be saved with this one.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }

  Widget? _hintSuffix(AppProvider provider, CardDirection direction) {
    final enKo = direction == CardDirection.nativeToTarget;
    final buttons = <Widget>[
      if (enKo)
        IconButton(
          tooltip: 'Find similar English meanings',
          icon: const Icon(Icons.manage_search),
          onPressed: () => _searchSimilar(provider),
        ),
      if (provider.canUseAi)
        IconButton(
          tooltip: enKo
              ? 'Suggest hint with AI (sends vocabulary of the same type to DeepSeek)'
              : 'Suggest hint with AI (sends words with the same spelling to DeepSeek)',
          icon: _suggestingDirection == direction
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.auto_awesome),
          onPressed: _suggestingDirection != null
              ? null
              : () => _suggestHint(provider, direction),
        ),
    ];
    return buttons.isEmpty
        ? null
        : Row(mainAxisSize: MainAxisSize.min, children: buttons);
  }

  Future<void> _mergeManually() async {
    final merged = await startManualMerge(
      context,
      widget.vocab,
      note: 'Unsaved changes in this edit form will be discarded.',
    );
    if (merged && mounted) Navigator.of(context).pop();
  }

  Widget _mergeSection(AppProvider provider) {
    if (!_isSaved) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Merge duplicates', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(
            'Combine this word with another entry that means the same thing. '
            'They share SRS progress, audio, notes and hints. '
            'Unsaved edits in this form are discarded.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.merge_type),
                label: const Text('Merge with another word…'),
                onPressed: _mergeManually,
              ),
              if (provider.canUseAi)
                OutlinedButton.icon(
                  icon: const Icon(Icons.auto_awesome),
                  label: const Text('Suggest merge with AI'),
                  onPressed: _mergeWithAi,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _mergeWithAi() async {
    final merged = await showAiMergeSuggestions(context, scope: widget.vocab);
    if (merged == true && mounted) Navigator.of(context).pop();
  }

  /// Pool sentences matching the word typed so far, one tap to link.
  List<Widget> _suggestedExamples(AppProvider provider, ThemeData theme) {
    final word = _targetWordCtrl.text.trim();
    if (word.isEmpty) return const [];
    final matches = provider.activeSentences
        .where(
          (sentence) =>
              !_sentenceIds.contains(sentence.id) &&
              TextSearch.matches(
                query: word,
                targetText: sentence.targetText,
                translationText: sentence.translationText,
                target: _language(provider),
              ),
        )
        .take(5)
        .toList();
    if (matches.isEmpty) return const [];
    return [
      Text('Suggested from the pool', style: theme.textTheme.labelMedium),
      for (final sentence in matches)
        CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: false,
          onChanged: (_) => setState(() => _sentenceIds.add(sentence.id)),
          title: EmphasisText(sentence.targetText),
          subtitle: EmphasisText(sentence.translationText),
        ),
      const SizedBox(height: 8),
    ];
  }

  Widget _draftSentenceCard(int index, ThemeData theme) {
    final sentence = _draftSentences[index];
    return _exampleCard(
      onTap: () => _editDraftSentence(index),
      target: sentence.targetText,
      translation: sentence.translationText,
      notes: sentence.notes,
      theme: theme,
      audioChoice: SentenceAudioChoice(
        hasRecording: sentence.hasAudioUrl,
        useAudio: sentence.useAudio,
        onChanged: (value) => setState(() => sentence.useAudio = value),
      ),
      actions: [
        AudioButton(
          audioUrl: sentence.playableAudioUrl,
          fallbackText: sentence.speechText,
          compact: true,
        ),
        IconButton(
          icon: const Icon(Icons.delete_outline, color: Colors.red),
          tooltip: 'Remove example',
          onPressed: () => setState(() => _draftSentences.removeAt(index)),
        ),
      ],
    );
  }

  /// An example in the form. The text and the buttons share the first row;
  /// the notes and the audio choice sit below at the card's full width, so a
  /// narrow phone screen doesn't squeeze them beside the buttons.
  Widget _exampleCard({
    required VoidCallback onTap,
    required String target,
    required String translation,
    required String notes,
    required ThemeData theme,
    required Widget audioChoice,
    required List<Widget> actions,
  }) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: InkWell(
        key: const ValueKey('example-card'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          EmphasisText(target),
                          EmphasisText(translation),
                        ],
                      ),
                    ),
                  ),
                  ...actions,
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [_notesView(notes, theme), audioChoice],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openCreateSentenceDialog() {
    final targetCtrl = TextEditingController();
    final ttsCtrl = TextEditingController();
    final transCtrl = TextEditingController();
    final audioCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    var useAudio = true;
    var showEmphasisError = false;
    StateSetter? refreshDialog;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(widget.isNew ? 'Add Example' : 'Add New Sentence to Pool'),
        content: StatefulBuilder(
          builder: (ctx, setDialogState) {
            refreshDialog = setDialogState;
            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  EmphasisField(
                    controller: targetCtrl,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Sentence',
                      hintText: 'e.g. 저는 **배**를 먹어요',
                      helperText:
                          '${EmphasisField.howTo('the word being studied')}, '
                          'or wrap it in **double asterisks**.',
                      helperMaxLines: 2,
                      errorText:
                          showEmphasisError &&
                              !Sentence.hasEmphasis(targetCtrl.text)
                          ? _needsEmphasis
                          : null,
                    ),
                  ),
                  const SizedBox(height: 12),
                  EmphasisField(
                    controller: transCtrl,
                    decoration: const InputDecoration(
                      labelText: 'English translation',
                    ),
                  ),
                  const SizedBox(height: 12),
                  AudioEditFields(
                    audioUrl: audioCtrl,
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
          FilledButton(
            onPressed: () async {
              if (targetCtrl.text.trim().isNotEmpty) {
                if (!Sentence.hasEmphasis(targetCtrl.text)) {
                  refreshDialog?.call(() => showEmphasisError = true);
                  return;
                }
                // The pool keeps the sentence plain; the marking is this
                // word's own and is applied when the word is saved.
                final marked = (
                  target: targetCtrl.text.trim(),
                  translation: transCtrl.text.trim(),
                );
                final newSentence = Sentence(
                  targetText: targetCtrl.text.trim(),
                  translationText: transCtrl.text.trim(),
                  audioUrl: audioCtrl.text.trim().isEmpty
                      ? null
                      : audioCtrl.text.trim(),
                  useAudio: useAudio,
                  ttsText: TtsText.clean(ttsCtrl.text),
                  notes: notesCtrl.text.trim(),
                  lessonId: widget.lessonId,
                );
                if (widget.isNew) {
                  final existing = context
                      .read<AppProvider>()
                      .findDuplicateSentence(newSentence);
                  if (existing != null) {
                    final useExisting = await showDialog<bool>(
                      context: ctx,
                      builder: (dialogContext) => AlertDialog(
                        title: const Text('Sentence already exists'),
                        content: Text(
                          'The pool already has:\n\n${existing.targetText}\n'
                          '${existing.translationText}',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () =>
                                Navigator.pop(dialogContext, false),
                            child: const Text('Go back'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(dialogContext, true),
                            child: const Text('Use existing'),
                          ),
                        ],
                      ),
                    );
                    if (useExisting != true) return;
                    if (!mounted) return;
                    setState(() {
                      if (!_sentenceIds.contains(existing.id)) {
                        _sentenceIds.add(existing.id);
                      }
                      _pendingEmphasis[existing.id] = marked;
                    });
                  } else {
                    setState(() => _draftSentences.add(newSentence));
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                  return;
                }
                final canonical = await context
                    .read<AppProvider>()
                    .addSentenceToPool(newSentence);
                setState(() {
                  if (!_sentenceIds.contains(canonical.id)) {
                    _sentenceIds.add(canonical.id);
                  }
                  _pendingEmphasis[canonical.id] = marked;
                });
                if (ctx.mounted) Navigator.pop(ctx);
              }
            },
            child: Text(widget.isNew ? 'Add' : 'Create & Link'),
          ),
        ],
      ),
    ).whenComplete(
      () => _disposeAfterRouteExit([
        targetCtrl,
        ttsCtrl,
        transCtrl,
        audioCtrl,
        notesCtrl,
      ]),
    );
  }

  void _openSentencePicker() {
    final provider = context.read<AppProvider>();
    final word = (widget.isNew ? _targetWordCtrl.text : widget.vocab.targetWord)
        .trim();
    final searchCtrl = TextEditingController(
      text: word.length <= 30 ? word : '',
    );
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final pool = provider.activeSentences.where((sentence) {
              return TextSearch.matches(
                query: searchCtrl.text,
                targetText: sentence.targetText,
                translationText: sentence.translationText,
                target: _language(provider),
              );
            }).toList();
            return Container(
              height: MediaQuery.of(context).size.height * 0.7,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Select examples from the pool',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        tooltip: 'Close',
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  TextField(
                    controller: searchCtrl,
                    autofocus: true,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: 'Search examples',
                      hintMaxLines: 1,
                      border: const OutlineInputBorder(),
                      suffixIcon: searchCtrl.text.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.clear),
                              tooltip: 'Clear search',
                              onPressed: () {
                                searchCtrl.clear();
                                setSheetState(() {});
                              },
                            ),
                    ),
                    onChanged: (_) => setSheetState(() {}),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${pool.length} matching ${pool.length == 1 ? 'sentence' : 'sentences'}',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const Divider(),
                  if (pool.isEmpty)
                    const Expanded(
                      child: Center(
                        child: Text('No sentences matched this search.'),
                      ),
                    )
                  else
                    Expanded(
                      child: ListView.builder(
                        itemCount: pool.length,
                        itemBuilder: (context, idx) {
                          final sentence = pool[idx];
                          final isAttached = _sentenceIds.contains(sentence.id);
                          return Card(
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            child: ListTile(
                              title: EmphasisText(sentence.targetText),
                              subtitle: EmphasisText(sentence.translationText),
                              trailing: Checkbox(
                                value: isAttached,
                                onChanged: (val) {
                                  if (val == true &&
                                      !isAttached &&
                                      widget.isNew) {
                                    // Nothing is edited in the pool until the
                                    // word is saved; emphasis can be adjusted
                                    // later by editing the word.
                                    setSheetState(
                                      () => _sentenceIds.add(sentence.id),
                                    );
                                    setState(() {});
                                  } else if (val == true && !isAttached) {
                                    _editAndLinkSentence(
                                      context: ctx,
                                      sentence: sentence,
                                      setSheetState: setSheetState,
                                    );
                                  } else if (val != true && isAttached) {
                                    setSheetState(() {
                                      _sentenceIds.remove(sentence.id);
                                    });
                                    setState(() {});
                                  }
                                },
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    ).whenComplete(() => _disposeAfterRouteExit([searchCtrl]));
  }

  /// Asks before adding a word whose card front matches an existing card.
  Future<bool> _confirmDuplicates() async {
    final provider = context.read<AppProvider>();
    final draft = VocabItem(
      targetWord: _targetWordCtrl.text.trim(),
      translation: _translationCtrl.text.trim(),
      pos: _posCtrl.text.trim(),
    );
    // The draft isn't in a lesson yet, so its lesson's language is given.
    final language = _lesson(context)?.targetLanguage;
    final duplicates = <VocabItem>{
      if (_enableTargetToNative)
        ...provider.getDuplicateFrontVocabularies(
          draft,
          CardDirection.targetToNative,
          language: language,
        ),
      if (_enableNativeToTarget)
        ...provider.getDuplicateFrontVocabularies(
          draft,
          CardDirection.nativeToTarget,
          language: language,
        ),
    };
    if (duplicates.isEmpty) return true;

    final meanings = duplicates
        .map((vocab) => '${vocab.targetWord} — ${vocab.translation}')
        .join('\n');
    final proceed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Similar vocabulary exists'),
        content: Text(
          'Another card already has the same front prompt:\n\n$meanings\n\n'
          'You can add a front hint later by editing this word.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Go back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Add anyway'),
          ),
        ],
      ),
    );
    return proceed ?? false;
  }

  /// The name of the word's field: the language of its lesson, or *Word*
  /// when the lesson isn't found.
  String _wordLabel(BuildContext context) {
    final language = _lesson(context)?.targetLanguage;
    return language == null ? 'Word' : LanguageSelector.nameOf(language);
  }

  /// The word's lesson, or null when it isn't found.
  Lesson? _lesson(BuildContext context) =>
      _lessonIn(context.read<AppProvider>());

  Lesson? _lessonIn(AppProvider provider) => provider.lessons
      .where((lesson) => lesson.id == widget.lessonId)
      .firstOrNull;

  /// A card direction named in the lesson's languages (`ZH-CN ➔ EN`), or
  /// `Word` and `Meaning` without a lesson (#309).
  String _direction(BuildContext context, {required bool toNative}) =>
      Lesson.directionLabelOf(_lesson(context), toNative: toNative);

  /// The rules of this word's lesson's language; neutral when the lesson
  /// isn't found.
  LanguageSupport _language(AppProvider provider) =>
      LanguageSupport.of(_lessonIn(provider)?.targetLanguage);

  /// Whether the word is a verb, by the part of speech typed, or while that
  /// is as saved, also by the word's sections.
  bool get _isVerb {
    final pos = _posCtrl.text.trim();
    return pos == widget.vocab.pos.trim()
        ? widget.vocab.isVerb
        : VocabItem.isVerbCategory(pos);
  }

  /// The rules of the language this word's meaning is written in; neutral
  /// when the lesson isn't found or doesn't say.
  LanguageSupport _meaningLanguage(AppProvider provider) =>
      LanguageSupport.of(_lessonIn(provider)?.meaningLanguage);

  /// Fields for how the word is read and otherwise written, shown on the back
  /// of its cards. Which ones are offered depends on the lesson's language:
  /// Hanja for Korean; pinyin and both character forms for Mandarin, with
  /// Jyutping and Zhuyin under *Other forms*; Jyutping, both character
  /// forms and pinyin for Cantonese; a
  /// reading and kanji for Japanese, and a reading for any other language;
  /// *Also written* for every language. A field that already has text is
  /// always shown, whatever the language, so it can be edited or cleared.
  ///
  /// The reading is always shown. The other forms show only when the word
  /// has them; empty ones wait in *Other forms*, which starts collapsed
  /// (#349). Whether a form has text is read from the saved word, so a field
  /// being cleared stays out until the dialog is saved, and one being filled
  /// in stays in the section. A form an AI chat suggests shows too, so that
  /// it is seen before it is saved.
  List<Widget> _writingFields(AppProvider provider, ThemeData theme) {
    // With the lesson not found, the neutral fields.
    final support = _language(provider);
    bool offers(WordForm form, String text) =>
        support.formFields.contains(form) || text.isNotEmpty;
    final forms = [
      if (offers(WordForm.simplified, widget.vocab.simplified))
        (
          key: 'vocab-simplified-field',
          field: VocabSource.simplifiedField,
          controller: _simplifiedCtrl,
          name: 'Simplified',
          label: 'Simplified',
          saved: widget.vocab.simplified,
          hint: 'e.g. 学生',
        ),
      if (offers(WordForm.traditional, widget.vocab.traditional))
        (
          key: 'vocab-traditional-field',
          field: VocabSource.traditionalField,
          controller: _traditionalCtrl,
          name: 'Traditional',
          label: 'Traditional',
          saved: widget.vocab.traditional,
          hint: 'e.g. 學生',
        ),
      if (offers(WordForm.hanja, widget.vocab.hanja))
        (
          key: 'vocab-hanja-field',
          field: VocabSource.hanjaField,
          controller: _hanjaCtrl,
          name: 'Hanja',
          label: 'Hanja',
          saved: widget.vocab.hanja,
          hint: 'e.g. 學生 for 학생',
        ),
      if (offers(WordForm.kanji, widget.vocab.kanji))
        (
          key: 'vocab-kanji-field',
          field: VocabSource.kanjiField,
          controller: _kanjiCtrl,
          name: 'Kanji',
          label: 'Kanji',
          saved: widget.vocab.kanji,
          hint: 'e.g. 寿司 for すし',
        ),
      // Readings in another system than the lesson's own (#566).
      if (offers(WordForm.pinyin, widget.vocab.pinyin))
        (
          key: 'vocab-pinyin-field',
          field: VocabSource.pinyinField,
          controller: _pinyinCtrl,
          name: 'Pinyin',
          label: 'Pinyin',
          saved: widget.vocab.pinyin,
          hint: 'e.g. xue2sheng5 or xuésheng',
        ),
      if (offers(WordForm.jyutping, widget.vocab.jyutping))
        (
          key: 'vocab-jyutping-field',
          field: VocabSource.jyutpingField,
          controller: _jyutpingCtrl,
          name: 'Jyutping',
          label: 'Jyutping',
          saved: widget.vocab.jyutping,
          hint: 'e.g. hok6 saang1',
        ),
      if (offers(WordForm.zhuyin, widget.vocab.zhuyin))
        (
          key: 'vocab-zhuyin-field',
          field: VocabSource.zhuyinField,
          controller: _zhuyinCtrl,
          name: 'Zhuyin',
          label: 'Zhuyin (Bopomofo)',
          saved: widget.vocab.zhuyin,
          hint: 'e.g. ㄒㄩㄝˊ ㄕㄥ˙',
        ),
      (
        key: 'vocab-variants-field',
        field: VocabSource.variantsField,
        controller: _variantsCtrl,
        name: 'Also written',
        label: 'Also written',
        saved: widget.vocab.variants,
        hint: 'Other spellings or variant characters',
      ),
    ];
    Widget fieldOf(
      String field,
      String key,
      TextEditingController controller,
      String label,
      String? hint,
    ) => TextField(
      key: ValueKey(key),
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: _helperWithOld(
          controller,
          widget.vocab.formOf(field),
          'Separate alternatives with /',
        ),
        helperMaxLines: 12,
        border: const OutlineInputBorder(),
      ),
      // Keeps what it was before under it, while it differs.
      onChanged: _hasSuggestions ? (_) => setState(() {}) : null,
    );
    bool isShown(String name, String saved) =>
        saved.isNotEmpty || widget.suggestedChanges.containsKey(name);
    final shown = forms.where((form) => isShown(form.field, form.saved));
    final empty = forms
        .where((form) => !isShown(form.field, form.saved))
        .toList();
    return [
      if (offers(WordForm.reading, widget.vocab.reading)) ...[
        const SizedBox(height: 16),
        fieldOf(
          VocabSource.readingField,
          'vocab-reading-field',
          _readingCtrl,
          support.readingLabel,
          support.readingHint,
        ),
      ],
      // A kanji entry's readings: shown with the reading, not folded
      // into Other forms, as they are what its card is about.
      for (final (field, key, controller, label, hint, saved) in [
        (
          VocabSource.onyomiField,
          'vocab-onyomi-field',
          _onyomiCtrl,
          "On'yomi",
          'e.g. ショク',
          widget.vocab.onyomi,
        ),
        (
          VocabSource.kunyomiField,
          'vocab-kunyomi-field',
          _kunyomiCtrl,
          "Kun'yomi",
          'e.g. た.べる / く.う',
          widget.vocab.kunyomi,
        ),
      ])
        if (widget.vocab.isKanjiEntry || saved.isNotEmpty) ...[
          const SizedBox(height: 16),
          fieldOf(field, key, controller, label, hint),
        ],
      for (final form in shown) ...[
        const SizedBox(height: 16),
        fieldOf(form.field, form.key, form.controller, form.label, form.hint),
      ],
      if (empty.isNotEmpty) ...[
        const SizedBox(height: 8),
        Theme(
          data: theme.copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            key: const ValueKey('vocab-other-forms'),
            maintainState: true,
            tilePadding: EdgeInsets.zero,
            title: Text(
              'Other forms',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            subtitle: Text(
              empty.map((form) => form.name).join(', '),
              style: theme.textTheme.bodySmall,
            ),
            children: [
              for (final form in empty) ...[
                const SizedBox(height: 8),
                fieldOf(
                  form.field,
                  form.key,
                  form.controller,
                  form.label,
                  form.hint,
                ),
              ],
            ],
          ),
        ),
      ],
    ];
  }

  Future<void> _save() async {
    // This word's `**` marking of its examples, taken from the edits below.
    final marks = <String, SentenceEmphasis>{};
    if (widget.isNew) {
      final pos = _posCtrl.text.trim();
      setState(() {
        _targetError = _targetWordCtrl.text.trim().isEmpty ? 'Required' : null;
        _translationError = _translationCtrl.text.trim().isEmpty
            ? 'Required'
            : null;
        _posError = pos.isEmpty ? 'Required' : null;
      });
      if (_targetError != null ||
          _translationError != null ||
          _posError != null) {
        return;
      }
      // The card toggles are hidden when adding; use the defaults for this POS.
      _enableTargetToNative = !VocabItem.isVerbOrAdjective(pos);
      _enableNativeToTarget = VocabItem.isVerbOrAdjective(pos);
      if (!await _confirmDuplicates() || !mounted) return;
    }
    final original = widget.copyOf;
    if (original != null) {
      String key(String text) =>
          text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
      final unchanged =
          key(_targetWordCtrl.text) == key(original.targetWord) &&
          key(_translationCtrl.text) == key(original.translation);
      setState(() {
        _targetError = _targetWordCtrl.text.trim().isEmpty ? 'Required' : null;
        _translationError = _translationCtrl.text.trim().isEmpty
            ? 'Required'
            : unchanged
            ? 'Change the word or its meaning: a copy the same as '
                  '"${original.targetWord}" would share its progress'
            : null;
      });
      if (_targetError != null || _translationError != null) return;
    }
    // Only a word being added has drafts: one being edited links a new
    // example as it is made.
    final pool = context.read<AppProvider>();
    // The examples this save adds to the pool, new there: undoing a split
    // removes them (#478).
    final poolBefore = {for (final sentence in pool.sentences) sentence.id};
    final addedToPool = <String>[];
    for (final draft in _draftSentences) {
      // The pool strips the marking; the word keeps it.
      final marked = SentenceEmphasis(
        target: draft.targetText,
        translation: draft.translationText,
      );
      final canonical = await pool.addSentenceToPool(draft);
      if (!poolBefore.contains(canonical.id)) addedToPool.add(canonical.id);
      marks[canonical.id] = marked;
      if (!_sentenceIds.contains(canonical.id)) {
        _sentenceIds.add(canonical.id);
      }
    }
    if (!mounted) return;
    final sentencePool = context.read<AppProvider>();
    // Before the emphasis edits: one of those may merge the sentence into a
    // duplicate, which keeps the choice made here.
    for (final entry in _pendingSentenceFields.entries) {
      if (!_sentenceIds.contains(entry.key)) continue;
      final sentence = sentencePool.getSentenceById(entry.key);
      if (sentence == null) continue;
      final fields = entry.value;
      if (sentence.audioUrl == fields.audioUrl &&
          sentence.ttsText == fields.ttsText &&
          sentence.notes == fields.notes) {
        continue;
      }
      sentence
        ..audioUrl = fields.audioUrl
        ..ttsText = fields.ttsText
        ..notes = fields.notes;
      await sentencePool.updateSentenceInPool(sentence);
    }
    for (final entry in _pendingUseAudio.entries) {
      if (!_sentenceIds.contains(entry.key)) continue;
      final sentence = sentencePool.getSentenceById(entry.key);
      if (sentence == null || sentence.useAudio == entry.value) continue;
      sentence.useAudio = entry.value;
      await sentencePool.updateSentenceInPool(sentence);
    }
    for (final entry in _pendingEmphasis.entries.toList()) {
      if (!_sentenceIds.contains(entry.key)) continue;
      final sentence = sentencePool.getSentenceById(entry.key);
      if (sentence == null) continue;
      var id = sentence.id;
      final target = Sentence.stripEmphasis(entry.value.target);
      final translation = Sentence.stripEmphasis(entry.value.translation);
      if (sentence.targetText != target ||
          sentence.translationText != translation) {
        // The text is the pool's, shared by every word that uses the sentence.
        sentence
          ..targetText = target
          ..translationText = translation;
        final canonical = await sentencePool.updateSentenceInPool(sentence);
        if (canonical.id != id) {
          // The edit made it the same as another sentence, which it joined.
          _sentenceIds = {
            for (final linked in _sentenceIds)
              linked == id ? canonical.id : linked,
          }.toList();
          id = canonical.id;
        }
      }
      marks[id] = SentenceEmphasis(
        target: entry.value.target,
        translation: entry.value.translation,
      );
    }
    if (!mounted) return;
    final provider = context.read<AppProvider>();
    final explicitId = _idCtrl.text.trim();
    if (explicitId.isNotEmpty) {
      widget.vocab
        ..id = explicitId
        ..idIsExplicit = true;
    } else if (widget.vocab.idIsExplicit) {
      widget.vocab
        ..id = const Uuid().v4()
        ..idIsExplicit = false;
    }
    provider.rebindVocabId(widget.vocab, _originalId);
    widget.vocab.targetWord = _targetWordCtrl.text.trim();
    widget.vocab.translation = _translationCtrl.text.trim();
    widget.vocab.reading = _readingCtrl.text.trim();
    widget.vocab.simplified = _simplifiedCtrl.text.trim();
    widget.vocab.traditional = _traditionalCtrl.text.trim();
    widget.vocab.hanja = _hanjaCtrl.text.trim();
    widget.vocab.kanji = _kanjiCtrl.text.trim();
    widget.vocab.onyomi = _onyomiCtrl.text.trim();
    widget.vocab.kunyomi = _kunyomiCtrl.text.trim();
    widget.vocab.pinyin = _pinyinCtrl.text.trim();
    widget.vocab.jyutping = _jyutpingCtrl.text.trim();
    widget.vocab.zhuyin = _zhuyinCtrl.text.trim();
    widget.vocab.variants = _variantsCtrl.text.trim();
    final isVerb = _isVerb;
    widget.vocab.pos = _posCtrl.text.trim();
    widget.vocab.audioUrl = _audioCtrl.text.trim().isEmpty
        ? null
        : _audioCtrl.text.trim();
    widget.vocab.useAudio = _useAudio;
    final ttsText = TtsText.clean(_ttsCtrl.text);
    if (widget.vocab.ttsText != ttsText) widget.vocab.ttsText = ttsText;
    widget.vocab.notes = _notesCtrl.text.trim();
    widget.vocab.disambiguation = _disambiguationCtrl.text.trim();
    widget.vocab.sentenceIds = _sentenceIds;
    final emphasis = {...widget.vocab.sentenceEmphasis, ...marks};
    for (final id in _sentenceIds) {
      if (emphasis.containsKey(id)) continue;
      // Linked without an edit: suggest the marking from the word itself.
      final sentence = provider.getSentenceById(id);
      if (sentence == null) continue;
      final suggested = Sentence.suggestEmphasis(
        sentence.targetText,
        widget.vocab.targetWord,
        target: _language(provider),
      );
      if (!Sentence.hasEmphasis(suggested)) continue;
      emphasis[id] = SentenceEmphasis(
        target: suggested,
        translation: Sentence.suggestEmphasis(
          sentence.translationText,
          widget.vocab.translation,
          meaning: _meaningLanguage(provider),
          isVerb: isVerb,
        ),
      );
    }
    widget.vocab.sentenceEmphasis = {
      for (final id in _sentenceIds)
        if (emphasis[id] != null) id: emphasis[id]!,
    };

    widget.vocab.cardTargetToNative.isEnabled = _enableTargetToNative;
    widget.vocab.cardNativeToTarget.isEnabled = _enableNativeToTarget;
    // A reading card is made the first time it is switched on; one the word
    // has keeps its progress when switched off.
    for (final MapEntry(key: direction, value: on) in _enableReading.entries) {
      final card = on
          ? widget.vocab.shared.ensureCard(direction)
          : widget.vocab.cardOf(direction);
      card?.isEnabled = on;
    }
    widget.vocab.cardTargetToNative.backNotes = _targetToNativeBackNotesCtrl
        .text
        .trim();
    widget.vocab.cardNativeToTarget.backNotes = _nativeToTargetBackNotesCtrl
        .text
        .trim();

    widget.vocab.cardTargetToNative.frontHint = _targetToNativeHintCtrl.text
        .trim();
    widget.vocab.cardNativeToTarget.frontHint = _nativeToTargetHintCtrl.text
        .trim();

    // Because it’s deferred to Save, cancelling the dialog discards the other words’ hints.
    // Add import 'dart:async'; and wrap the call in unawaited(...) if the unawaited_futures lint is on.
    for (final entry in _pendingHints.entries) {
      if (entry.value.isNotEmpty) {
        unawaited(provider.applyFrontHints(Map.of(entry.value), entry.key));
      }
    }

    final lessonId = widget.lessonId;
    if (original != null && lessonId != null) {
      // Both are in memory before their first save, so Undo in the snack
      // bar that follows finds the split.
      unawaited(provider.addVocabToLesson(lessonId, widget.vocab));
      unawaited(
        provider.recordSplit(
          original: original,
          word: widget.vocab,
          lessonId: lessonId,
          suggestion: widget.splitSuggestion,
          addedSentenceIds: addedToPool,
        ),
      );
    } else {
      provider.updateVocab(widget.vocab, previousId: _originalId);
    }
    Navigator.of(context).pop(true);
  }

  Future<void> _searchSimilar(AppProvider provider) async {
    final draft = VocabItem(
      id: widget.vocab.id,
      targetWord: _targetWordCtrl.text.trim(),
      translation: _translationCtrl.text.trim(),
      pos: _posCtrl.text.trim(),
      notes: _notesCtrl.text,
    );
    final choice = await showEnKoSearch(
      context,
      provider: provider,
      draft: draft,
      initialHint: _nativeToTargetHintCtrl.text,
      lesson: _lesson(context),
    );
    if (choice == null || !mounted) return;
    _applyChoice(CardDirection.nativeToTarget, choice);
  }

  Future<void> _suggestHint(
    AppProvider provider,
    CardDirection direction,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final draft = VocabItem(
      id: widget.vocab.id,
      targetWord: _targetWordCtrl.text.trim(),
      translation: _translationCtrl.text.trim(),
      pos: _posCtrl.text.trim(),
      notes: _notesCtrl.text,
    );
    if (draft.targetWord.isEmpty || draft.translation.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Enter the word and its meaning first.')),
      );
      return;
    }
    final enKo = direction == CardDirection.nativeToTarget;
    final language = provider.lessons
        .where((lesson) => lesson.id == widget.lessonId)
        .firstOrNull
        ?.targetLanguage;
    setState(() => _suggestingDirection = direction);
    try {
      final result = enKo
          ? await provider.suggestEnKoHint(draft, language: language)
          : await provider.suggestKoEnHint(draft, language: language);
      if (!mounted) return;
      final choice = await showSimilarMeanings(
        context,
        provider: provider,
        result: result,
        direction: direction,
        lesson: _lesson(context),
      );
      if (choice == null || !mounted) return;
      _applyChoice(direction, choice);
    } catch (error) {
      if (mounted) {
        messenger.showSnackBar(
          aiErrorSnackBar(context, 'Could not get a hint: ', error),
        );
      }
    } finally {
      if (mounted) setState(() => _suggestingDirection = null);
    }
  }

  // The route's exit animation still builds its text fields after the route
  // future completes, so controllers must outlive it.
  static void _disposeAfterRouteExit(List<TextEditingController> controllers) {
    Future<void>.delayed(const Duration(seconds: 1), () {
      for (final controller in controllers) {
        controller.dispose();
      }
    });
  }
}

/// *Update the original word* after a split (#478): once a sense is saved as
/// a word of its own, the word it was split from still has that sense's
/// meaning, maybe its readings and other forms, its hints, and its
/// examples, copied to the new word. This dialog offers to change them: the
/// fields of the word editor that either word has text in, a hint for each
/// word when they are written alike, and which of the examples both words
/// have can be removed from the original. The learner types the changes in,
/// or has an AI suggest them, to accept or edit before anything is saved.
/// The rest is left to the word's editor.
library;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../languages/language_support.dart';
import '../../models/lesson.dart';
import '../../models/sentence.dart';
import '../../models/srs_card.dart';
import '../../models/vocab_item.dart';
import '../../models/vocab_split_record.dart';
import '../../providers/app_provider.dart';
import '../../services/ai/split_update_suggestions.dart';
import '../../services/audio/tts_text.dart';
import '../ai/ai_error_notice.dart';

/// What the learner chose in [SplitUpdateDialog]: the original's meaning,
/// reading, the other forms offered (by [SplitSense.formFields] name), its
/// other details (by [SplitOriginalUpdate.detailFields] name),
/// text-to-speech text (null for none), the ids of the examples to
/// remove from the original (the new word keeps them), and the details to
/// set on the new word (its hint, by the same names).
typedef SplitOriginalChange = ({
  String meaning,
  String reading,
  Map<String, String> forms,
  Map<String, String> details,
  String? ttsText,
  List<String> move,
  Map<String, String> newWordDetails,
});

/// Opens [SplitUpdateDialog] for [record], when its original and new word
/// are both still saved. Returns what the learner saved, or null when they
/// skipped. With [apply] null, the change is saved here
/// ([AppProvider.updateOriginalAfterSplit]); the word editor of the
/// original passes its own, to keep its form in step.
Future<SplitOriginalChange?> offerSplitUpdate(
  BuildContext context,
  VocabSplitRecord record, {
  Future<void> Function(SplitOriginalChange change)? apply,
}) async {
  final provider = context.read<AppProvider>();
  final found = provider.splitOriginal(record);
  if (found == null) return null;
  final (vocab: original, :lesson, :newWord) = found;
  final change = await showDialog<SplitOriginalChange>(
    context: context,
    builder: (_) => SplitUpdateDialog(
      record: record,
      original: original,
      newWord: newWord,
      examples: provider.examplesSharedBy(record),
      readingLabel: LanguageSupport.of(lesson.targetLanguage).readingLabel,
      language: lesson.targetLanguage,
      toNativeLabel: Lesson.directionLabelOf(lesson, toNative: true),
      toTargetLabel: Lesson.directionLabelOf(lesson, toNative: false),
      suggest: provider.canUseAi
          ? () => provider.suggestSplitUpdate(record)
          : null,
    ),
  );
  if (change == null) return null;
  if (apply != null) {
    await apply(change);
  } else {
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
  }
  return change;
}

/// The original of [record], with the fields of the word editor that it or
/// [newWord] has text in, each with [newWord]'s value under it, and
/// [examples], those it shares with the new word, to tick to remove. Its
/// meaning is always there. An AI split starts with every example ticked,
/// as the AI gave them to the new sense; a copy typed in by hand, with
/// none. When the two words are written alike and one has no hint, a field
/// for its hint is there too. With [suggest], a button fills the fields and
/// ticks in with what an AI suggests. Pops with a [SplitOriginalChange], or null to skip.
///
/// Also updates a word on its own, from its AI chat (#702): without [record]
/// and [newWord], with only the fields its [suggestion] is about.
class SplitUpdateDialog extends StatefulWidget {
  const SplitUpdateDialog({
    super.key,
    this.record,
    required this.original,
    this.newWord,
    this.examples = const [],
    this.readingLabel = 'Reading',
    this.language = '',
    this.toNativeLabel = 'Word',
    this.toTargetLabel = 'Meaning',
    this.suggest,
    this.suggestion,
    this.fillIn = true,
  });

  /// The split; null when the word is updated on its own.
  final VocabSplitRecord? record;
  final VocabItem original;

  /// The new word as it is now; null without a split.
  final VocabItem? newWord;

  final List<Sentence> examples;

  /// The label of the reading field in the lesson's language (`Pinyin`).
  final String readingLabel;

  /// The lesson's language, which says whether [original] is a kanji
  /// ([VocabItem.isKanjiEntryIn]).
  final String language;

  /// The names of the two card directions (`JA ➔ EN`), for their hints.
  final String toNativeLabel;
  final String toTargetLabel;

  /// Asks the AI what to change ([AppProvider.suggestSplitUpdate]); null
  /// when AI features are off or have no key.
  final Future<SplitUpdateSuggestion> Function()? suggest;

  /// What a word's AI chat suggests for it, when it is updated on its own:
  /// only the fields it is about are shown.
  final SplitUpdateSuggestion? suggestion;

  /// Whether the form opens with [suggestion] filled in, not with the word as
  /// it is saved, as when it is updated again.
  final bool fillIn;

  @override
  State<SplitUpdateDialog> createState() => _SplitUpdateDialogState();
}

class _SplitUpdateDialogState extends State<SplitUpdateDialog> {
  late final _meaningCtrl = TextEditingController(
    text: widget.original.translation,
  );
  late final _readingCtrl = TextEditingController(
    text: widget.original.reading,
  );
  late final _ttsCtrl = TextEditingController(
    text: widget.original.ttsText ?? '',
  );

  /// The forms either word has, in the order the word editor has them, each
  /// with its field.
  late final Map<String, TextEditingController> _formCtrls = {
    for (final field in SplitSense.formFields)
      if (_alone
          ? widget.suggestion?.forms.containsKey(field) ?? false
          : widget.original.formOf(field).isNotEmpty ||
                _newWordFormOf(field).isNotEmpty)
        field: TextEditingController(text: widget.original.formOf(field)),
  };

  /// The other details either word has, each with its field.
  late final Map<String, TextEditingController> _detailCtrls = {
    for (final field in SplitOriginalUpdate.detailFields)
      if (!_alone &&
          (_detailOf(widget.original, field).isNotEmpty ||
              _newWordDetailOf(field).isNotEmpty ||
              (_alike && field == _hintField)))
        field: TextEditingController(text: _detailOf(widget.original, field)),
  };

  late final Set<String> _move = {
    if (widget.record?.isAi ?? false)
      for (final sentence in widget.examples) sentence.id,
  };
  String? _meaningError;

  /// Whether the two words are written alike, so that each needs a hint.
  bool get _alike =>
      widget.original.targetWord.trim() == widget.newWord?.targetWord.trim();

  /// The detail their hints go in: the one for both directions when either
  /// word uses it, else that of the card that shows the word.
  late final String _hintField =
      widget.original.disambiguation.isNotEmpty ||
          _newWordDetailOf('hint').isNotEmpty
      ? 'hint'
      : 'targetToNativeHint';

  /// The new word's hint, when the words are written alike and it has none.
  late final TextEditingController? _newHintCtrl =
      _alike &&
          (widget.newWord?.frontHintFor(CardDirection.targetToNative) ?? '')
              .isEmpty
      ? TextEditingController()
      : null;

  /// Whether the AI is being asked, what went wrong the last time, and
  /// whether its suggestions are in the form.
  bool _suggesting = false;
  Object? _suggestError;
  bool _suggested = false;

  /// The examples the learner ticked or unticked: suggestions leave them.
  final Set<String> _touched = {};

  @override
  void initState() {
    super.initState();
    if (widget.suggestion case final suggestion? when widget.fillIn) {
      _fillIn(suggestion);
      _suggested = true;
    }
  }

  Future<void> _suggest() async {
    setState(() {
      _suggesting = true;
      _suggestError = null;
    });
    try {
      final suggestion = await widget.suggest!();
      if (!mounted) return;
      setState(() {
        _fillIn(suggestion);
        _suggested = true;
      });
    } catch (error) {
      if (mounted) setState(() => _suggestError = error);
    } finally {
      if (mounted) setState(() => _suggesting = false);
    }
  }

  /// Puts [suggestion] in the fields the learner has not edited, and a hint
  /// only where a word has none.
  void _fillIn(SplitUpdateSuggestion suggestion) {
    void fill(TextEditingController? ctrl, String saved, String? text) {
      if (ctrl != null && text != null && ctrl.text == saved) ctrl.text = text;
    }

    final original = widget.original;
    fill(_meaningCtrl, original.translation, suggestion.meaning);
    fill(_readingCtrl, original.reading, suggestion.reading);
    fill(_ttsCtrl, original.ttsText ?? '', suggestion.tts);
    if (suggestion.tts != null) _ttsSuggested = true;
    for (final MapEntry(key: field, value: text) in suggestion.forms.entries) {
      fill(_formCtrls[field], original.formOf(field), text);
    }
    if (original.frontHintFor(CardDirection.targetToNative).isEmpty) {
      fill(_detailCtrls[_hintField], '', suggestion.hint);
    }
    fill(_newHintCtrl, '', suggestion.newWordHint);
    for (final MapEntry(key: id, value: remove)
        in suggestion.examples.entries) {
      if (_touched.contains(id)) continue;
      remove ? _move.add(id) : _move.remove(id);
    }
  }

  bool get _isKanji =>
      widget.original.isKanjiEntryIn(LanguageSupport.of(widget.language));

  /// Whether the word is updated on its own, not after a split.
  bool get _alone => widget.record == null;

  bool get _hasMeaning => !_alone || widget.suggestion?.meaning != null;

  bool get _hasReading => _alone
      ? widget.suggestion?.reading != null
      : widget.original.reading.isNotEmpty ||
            (widget.newWord?.reading ?? '').isNotEmpty;

  bool get _hasTts =>
      !_alone &&
          ((widget.original.ttsText ?? '').isNotEmpty ||
              (widget.newWord?.ttsText ?? '').isNotEmpty) ||
      _ttsSuggested;

  /// Whether the AI suggested a text for a word that had none, so that its
  /// field stays even when the learner clears it.
  bool _ttsSuggested = false;

  /// The new word's form or detail [field]; empty without a split.
  String _newWordFormOf(String field) => widget.newWord?.formOf(field) ?? '';
  String _newWordDetailOf(String field) => switch (widget.newWord) {
    final newWord? => _detailOf(newWord, field),
    null => '',
  };

  static String _detailOf(VocabItem vocab, String field) => switch (field) {
    'pos' => vocab.pos,
    'hint' => vocab.disambiguation,
    'targetToNativeHint' => vocab.cardTargetToNative.frontHint,
    'nativeToTargetHint' => vocab.cardNativeToTarget.frontHint,
    _ => throw ArgumentError.value(field, 'field'),
  };

  @override
  void dispose() {
    _meaningCtrl.dispose();
    _readingCtrl.dispose();
    _ttsCtrl.dispose();
    _newHintCtrl?.dispose();
    for (final controller in [..._formCtrls.values, ..._detailCtrls.values]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _save() {
    final meaning = _meaningCtrl.text.trim();
    if (_hasMeaning && meaning.isEmpty) {
      setState(() => _meaningError = 'Required');
      return;
    }
    Map<String, String> texts(Map<String, TextEditingController> ctrls) => {
      for (final MapEntry(key: field, value: controller) in ctrls.entries)
        field: controller.text.trim(),
    };
    Navigator.pop<SplitOriginalChange>(context, (
      // Fields not shown are left as they are.
      meaning: _hasMeaning ? meaning : widget.original.translation,
      reading: _hasReading ? _readingCtrl.text.trim() : widget.original.reading,
      forms: texts(_formCtrls),
      details: texts(_detailCtrls),
      ttsText: _hasTts ? TtsText.clean(_ttsCtrl.text) : widget.original.ttsText,
      move: [
        for (final sentence in widget.examples)
          if (_move.contains(sentence.id)) sentence.id,
      ],
      newWordDetails: {_hintField: ?_newHintCtrl?.text.trim()},
    ));
  }

  /// The labels of the form fields, as the word editor has them.
  static const _formLabels = {
    'onyomi': "On'yomi",
    'kunyomi': "Kun'yomi",
    'simplified': 'Simplified',
    'traditional': 'Traditional',
    'hanja': 'Hanja',
    'kanji': 'Kanji',
    'variants': 'Also written',
    'pinyin': 'Pinyin',
    'jyutping': 'Jyutping',
    'zhuyin': 'Zhuyin',
  };

  /// "The new word: [value]" ("The new card" for a kanji), or null when
  /// it has none.
  String? _newWordHas(String value) =>
      value.isEmpty ? null : 'The new ${_isKanji ? 'card' : 'word'}: $value';

  static String _describe(SplitSense sense) {
    final reading = sense.reading.isEmpty ? '' : ' (${sense.reading})';
    return '${sense.word}$reading — ${sense.meaning}';
  }

  /// Whether each field says how its text compares with what is saved: once
  /// suggestions are in the form, and for a word updated on its own.
  bool get _compares => _suggested || _alone;

  /// How [text] compares with [saved]: what it replaced, to compare and to
  /// put back, that there was nothing, or that it is the same.
  static String _comparison(String text, String saved) =>
      text.trim() == saved.trim()
      ? (saved.trim().isEmpty ? 'Empty, as before' : 'Same as before')
      : (saved.trim().isEmpty ? 'Was empty' : 'Was: $saved');

  Widget _field(
    String key,
    TextEditingController controller,
    String label, {
    String? helper,
    String? errorText,
    String? saved,
  }) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: TextField(
      key: ValueKey('split-update-$key'),
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        helperText: _compares && saved != null
            ? [_comparison(controller.text, saved), ?helper].join('\n')
            : helper,
        helperMaxLines: 12,
        errorText: errorText,
        border: const OutlineInputBorder(),
        floatingLabelBehavior: FloatingLabelBehavior.always,
      ),
      // The comparison follows the text.
      onChanged: (_) {
        if (_compares) setState(() {});
      },
    ),
  );

  /// The field of the detail [field], when either word has it.
  List<Widget> _detailField(String field, String label) => [
    if (_detailCtrls[field] case final controller?)
      _field(
        field,
        controller,
        label,
        saved: _detailOf(widget.original, field),
        helper: _newWordHas(_newWordDetailOf(field)),
      ),
  ];

  static const _filledInNote =
      'Filled in by the AI. Check and edit before saving.';

  /// *Suggest changes*, with what came of it under it.
  List<Widget> _suggestButton(ThemeData theme) => [
    const SizedBox(height: 12),
    OutlinedButton.icon(
      icon: _suggesting
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.auto_awesome),
      label: const Text('Suggest changes'),
      onPressed: _suggesting ? null : _suggest,
    ),
    if (_suggestError case final error?)
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: AiErrorNotice(
          prefix: 'Could not get suggestions: ',
          error: error,
        ),
      )
    else if (_suggested)
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(_filledInNote, style: theme.textTheme.bodySmall),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final word = widget.original.targetWord;
    final saved = widget.record?.saved;
    final entry = _isKanji ? 'kanji card' : 'word';
    return AlertDialog(
      title: Text(saved == null ? 'Update "$word"' : 'Update "$word" too?'),
      scrollable: true,
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (saved == null) ...[
              if (_suggested) const Text(_filledInNote),
            ] else
              Text(
                '"${_describe(saved)}" is now a $entry of its own. Change '
                '"$word" so that it no longer covers it.',
              ),
            if (widget.suggest != null) ..._suggestButton(theme),
            const SizedBox(height: 8),
            if (_hasMeaning)
              _field(
                'meaning',
                _meaningCtrl,
                'Meaning',
                helper: _newWordHas(widget.newWord?.translation ?? ''),
                errorText: _meaningError,
                saved: widget.original.translation,
              ),
            if (_hasReading)
              _field(
                'reading',
                _readingCtrl,
                widget.readingLabel,
                helper: _newWordHas(widget.newWord?.reading ?? ''),
                saved: widget.original.reading,
              ),
            for (final MapEntry(key: field, value: controller)
                in _formCtrls.entries)
              _field(
                field,
                controller,
                _formLabels[field]!,
                helper: _newWordHas(_newWordFormOf(field)),
                saved: widget.original.formOf(field),
              ),
            ..._detailField('hint', 'Front hint, both directions'),
            ..._detailField(
              'targetToNativeHint',
              '${widget.toNativeLabel} front hint',
            ),
            ..._detailField(
              'nativeToTargetHint',
              '${widget.toTargetLabel} front hint',
            ),
            if (_newHintCtrl case final controller?)
              _field(
                'new-hint',
                controller,
                'Front hint of the new ${_isKanji ? 'card' : 'word'}',
                helper: 'Hints tell the two "$word" apart.',
              ),
            ..._detailField('pos', 'Part of speech'),
            if (_hasTts)
              _field(
                'tts',
                _ttsCtrl,
                'TTS text',
                helper: _newWordHas(widget.newWord?.ttsText ?? ''),
                saved: widget.original.ttsText ?? '',
              ),
            if (widget.examples.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Examples to remove', style: theme.textTheme.titleSmall),
              const SizedBox(height: 4),
              Text(
                'Both words have these. Tick those that are only about the '
                'new word: they are removed from "$word", and the new word '
                'keeps them all.',
                style: theme.textTheme.bodySmall,
              ),
              for (final sentence in widget.examples)
                CheckboxListTile(
                  key: ValueKey('split-update-example-${sentence.id}'),
                  value: _move.contains(sentence.id),
                  onChanged: (on) => setState(() {
                    _touched.add(sentence.id);
                    on ?? false
                        ? _move.add(sentence.id)
                        : _move.remove(sentence.id);
                  }),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  title: Text(sentence.targetText),
                  subtitle: sentence.translationText.isEmpty
                      ? null
                      : Text(sentence.translationText),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(saved == null ? 'Cancel' : 'Skip'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}

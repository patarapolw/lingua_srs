/// *Update the original word* after a split (#478): once a sense is saved as
/// a word of its own, the word it was split from still has that sense's
/// meaning, maybe its readings and other forms, its hints and notes, and its
/// examples, copied to the new word. This dialog offers to change them, by
/// hand, before anything is saved: the fields of the word editor that either
/// word has text in, and which of the examples both words have can be
/// removed from the original. The rest is left to the word's editor.
library;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../languages/language_support.dart';
import '../../models/lesson.dart';
import '../../models/sentence.dart';
import '../../models/vocab_item.dart';
import '../../models/vocab_split_record.dart';
import '../../providers/app_provider.dart';
import '../../services/audio/tts_text.dart';
import '../../widgets/markdown/markdown_notes_field.dart';

/// What the learner chose in [SplitUpdateDialog]: the original's meaning,
/// reading, the other forms offered (by [SplitSense.formFields] name), its
/// other details (by [SplitOriginalUpdate.detailFields] name),
/// text-to-speech text (null for none), and the ids of the examples to
/// remove from the original (the new word keeps them).
typedef SplitOriginalChange = ({
  String meaning,
  String reading,
  Map<String, String> forms,
  Map<String, String> details,
  String? ttsText,
  List<String> move,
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
      toNativeLabel: Lesson.directionLabelOf(lesson, toNative: true),
      toTargetLabel: Lesson.directionLabelOf(lesson, toNative: false),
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
    );
  }
  return change;
}

/// The original of [record], with the fields of the word editor that it or
/// [newWord] has text in, each with [newWord]'s value under it, and
/// [examples], those it shares with the new word, to tick to remove. Its
/// meaning is always there. An AI split starts with every example ticked,
/// as the AI gave them to the new sense; a copy typed in by hand, with
/// none. Pops with a [SplitOriginalChange], or null to skip.
class SplitUpdateDialog extends StatefulWidget {
  const SplitUpdateDialog({
    super.key,
    required this.record,
    required this.original,
    required this.newWord,
    required this.examples,
    this.readingLabel = 'Reading',
    this.toNativeLabel = 'Word',
    this.toTargetLabel = 'Meaning',
  });

  final VocabSplitRecord record;
  final VocabItem original;

  /// The new word as it is now.
  final VocabItem newWord;

  final List<Sentence> examples;

  /// The label of the reading field in the lesson's language (`Pinyin`).
  final String readingLabel;

  /// The names of the two card directions (`JA ➔ EN`), for their hints.
  final String toNativeLabel;
  final String toTargetLabel;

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
      if (widget.original.formOf(field).isNotEmpty ||
          widget.newWord.formOf(field).isNotEmpty)
        field: TextEditingController(text: widget.original.formOf(field)),
  };

  /// The other details either word has, each with its field.
  late final Map<String, TextEditingController> _detailCtrls = {
    for (final field in SplitOriginalUpdate.detailFields)
      if (_detailOf(widget.original, field).isNotEmpty ||
          _detailOf(widget.newWord, field).isNotEmpty)
        field: TextEditingController(text: _detailOf(widget.original, field)),
  };

  late final Set<String> _move = {
    if (widget.record.isAi)
      for (final sentence in widget.examples) sentence.id,
  };
  String? _meaningError;

  bool get _isKanji => widget.original.isKanjiEntry;

  bool get _hasReading =>
      widget.original.reading.isNotEmpty || widget.newWord.reading.isNotEmpty;

  bool get _hasTts =>
      (widget.original.ttsText ?? '').isNotEmpty ||
      (widget.newWord.ttsText ?? '').isNotEmpty;

  static String _detailOf(VocabItem vocab, String field) => switch (field) {
    'pos' => vocab.pos,
    'notes' => vocab.notes,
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
    for (final controller in [..._formCtrls.values, ..._detailCtrls.values]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _save() {
    final meaning = _meaningCtrl.text.trim();
    if (meaning.isEmpty) {
      setState(() => _meaningError = 'Required');
      return;
    }
    Map<String, String> texts(Map<String, TextEditingController> ctrls) => {
      for (final MapEntry(key: field, value: controller) in ctrls.entries)
        field: controller.text.trim(),
    };
    Navigator.pop<SplitOriginalChange>(context, (
      // Fields not shown are empty on both words: left as they are.
      meaning: meaning,
      reading: _hasReading ? _readingCtrl.text.trim() : widget.original.reading,
      forms: texts(_formCtrls),
      details: texts(_detailCtrls),
      ttsText: _hasTts ? TtsText.clean(_ttsCtrl.text) : widget.original.ttsText,
      move: [
        for (final sentence in widget.examples)
          if (_move.contains(sentence.id)) sentence.id,
      ],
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
  };

  /// "The new word: [value]" ("The new card" for a kanji), or null when
  /// it has none.
  String? _newWordHas(String value) =>
      value.isEmpty ? null : 'The new ${_isKanji ? 'card' : 'word'}: $value';

  static String _describe(SplitSense sense) {
    final reading = sense.reading.isEmpty ? '' : ' (${sense.reading})';
    return '${sense.word}$reading — ${sense.meaning}';
  }

  Widget _field(
    String key,
    TextEditingController controller,
    String label, {
    String? helper,
    String? errorText,
  }) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: TextField(
      key: ValueKey('split-update-$key'),
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        helperMaxLines: 4,
        errorText: errorText,
        border: const OutlineInputBorder(),
        floatingLabelBehavior: FloatingLabelBehavior.always,
      ),
    ),
  );

  /// The field of the detail [field], when either word has it.
  List<Widget> _detailField(String field, String label) => [
    if (_detailCtrls[field] case final controller?)
      _field(
        field,
        controller,
        label,
        helper: _newWordHas(_detailOf(widget.newWord, field)),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final word = widget.original.targetWord;
    final saved = widget.record.saved;
    final entry = _isKanji ? 'kanji card' : 'word';
    final notes = _detailCtrls['notes'];
    return AlertDialog(
      title: Text('Update "$word" too?'),
      scrollable: true,
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '"${_describe(saved)}" is now a $entry of its own. Change '
              '"$word" so that it no longer covers it.',
            ),
            const SizedBox(height: 8),
            _field(
              'meaning',
              _meaningCtrl,
              'Meaning',
              errorText: _meaningError,
            ),
            if (_hasReading)
              _field(
                'reading',
                _readingCtrl,
                widget.readingLabel,
                helper: _newWordHas(widget.newWord.reading),
              ),
            for (final MapEntry(key: field, value: controller)
                in _formCtrls.entries)
              _field(
                field,
                controller,
                _formLabels[field]!,
                helper: _newWordHas(widget.newWord.formOf(field)),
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
            ..._detailField('pos', 'Part of speech'),
            if (_hasTts)
              _field(
                'tts',
                _ttsCtrl,
                'TTS text',
                helper: _newWordHas(widget.newWord.ttsText ?? ''),
              ),
            if (notes != null) ...[
              const SizedBox(height: 16),
              MarkdownNotesField(
                key: const ValueKey('split-update-notes'),
                label: 'Vocab notes',
                addLabel: 'Add vocab note',
                controller: notes,
              ),
            ],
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
                  onChanged: (on) => setState(
                    () => on ?? false
                        ? _move.add(sentence.id)
                        : _move.remove(sentence.id),
                  ),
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
          child: const Text('Skip'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}

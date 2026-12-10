/// *Update the original word* after a split (#478): once a sense is saved as
/// a word of its own, the word it was split from still has that sense's
/// meaning, maybe its reading and other forms, and its examples, copied to
/// the new word. This dialog offers to change them, by hand, before
/// anything is saved: the original's meaning, reading, other forms (kanji,
/// Hanja, …) and text-to-speech text, and which of the examples both words
/// have can be removed from the original.
library;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../languages/language_support.dart';
import '../../models/sentence.dart';
import '../../models/vocab_item.dart';
import '../../models/vocab_split_record.dart';
import '../../providers/app_provider.dart';
import '../../services/audio/tts_text.dart';

/// What the learner chose in [SplitUpdateDialog]: the original's meaning,
/// reading, the other forms shown (by [SplitSense.formFields] name),
/// text-to-speech text (null for none), and the ids of the examples to
/// remove from the original (the new word keeps them).
typedef SplitOriginalChange = ({
  String meaning,
  String reading,
  Map<String, String> forms,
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
      ttsText: change.ttsText,
      move: change.move,
    );
  }
  return change;
}

/// The original of [record]: its meaning, reading, other forms and
/// text-to-speech text to edit, each with [newWord]'s under it, and [examples], those it shares with the new word, to tick to
/// move. An AI split starts with every example ticked, as the AI gave them
/// to the new sense; a copy typed in by hand, with none. Pops with a
/// [SplitOriginalChange], or null to skip.
class SplitUpdateDialog extends StatefulWidget {
  const SplitUpdateDialog({
    super.key,
    required this.record,
    required this.original,
    required this.newWord,
    required this.examples,
    this.readingLabel = 'Reading',
  });

  final VocabSplitRecord record;
  final VocabItem original;

  /// The new word as it is now.
  final VocabItem newWord;

  final List<Sentence> examples;

  /// The label of the reading field in the lesson's language (`Pinyin`).
  final String readingLabel;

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

  /// The forms shown, those the original or the new word has, in the order
  /// the word editor has them, each with its field.
  late final Map<String, TextEditingController> _formCtrls = {
    for (final field in SplitSense.formFields)
      if (widget.original.formOf(field).isNotEmpty ||
          widget.newWord.formOf(field).isNotEmpty)
        field: TextEditingController(text: widget.original.formOf(field)),
  };
  late final Set<String> _move = {
    if (widget.record.isAi)
      for (final sentence in widget.examples) sentence.id,
  };
  String? _meaningError;

  @override
  void dispose() {
    _meaningCtrl.dispose();
    _readingCtrl.dispose();
    _ttsCtrl.dispose();
    for (final controller in _formCtrls.values) {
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
    Navigator.pop<SplitOriginalChange>(context, (
      meaning: meaning,
      reading: _readingCtrl.text.trim(),
      forms: {
        for (final MapEntry(key: field, value: controller)
            in _formCtrls.entries)
          field: controller.text.trim(),
      },
      ttsText: TtsText.clean(_ttsCtrl.text),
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
  String? _newWordHas(String value) => value.isEmpty
      ? null
      : 'The new ${widget.original.isKanjiEntry ? 'card' : 'word'}: $value';

  static String _describe(SplitSense sense) {
    final reading = sense.reading.isEmpty ? '' : ' (${sense.reading})';
    return '${sense.word}$reading — ${sense.meaning}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final word = widget.original.targetWord;
    final saved = widget.record.saved;
    final newWord = widget.newWord;
    final showReading =
        widget.original.reading.isNotEmpty || newWord.reading.isNotEmpty;
    // Text-to-speech, to say the word as read: with a reading, or the
    // on'yomi or kun'yomi of a kanji.
    final showTts =
        showReading ||
        _formCtrls.containsKey('onyomi') ||
        _formCtrls.containsKey('kunyomi');
    final entry = widget.original.isKanjiEntry ? 'kanji card' : 'word';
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
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('split-update-meaning'),
              controller: _meaningCtrl,
              decoration: InputDecoration(
                labelText: 'Meaning',
                errorText: _meaningError,
                border: const OutlineInputBorder(),
                floatingLabelBehavior: FloatingLabelBehavior.always,
              ),
            ),
            if (showReading) ...[
              const SizedBox(height: 16),
              TextField(
                key: const ValueKey('split-update-reading'),
                controller: _readingCtrl,
                decoration: InputDecoration(
                  labelText: widget.readingLabel,
                  helperText: _newWordHas(newWord.reading),
                  helperMaxLines: 2,
                  border: const OutlineInputBorder(),
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                ),
              ),
            ],
            for (final MapEntry(key: field, value: controller)
                in _formCtrls.entries) ...[
              const SizedBox(height: 16),
              TextField(
                key: ValueKey('split-update-$field'),
                controller: controller,
                decoration: InputDecoration(
                  labelText: _formLabels[field],
                  helperText: _newWordHas(newWord.formOf(field)),
                  helperMaxLines: 2,
                  border: const OutlineInputBorder(),
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                ),
              ),
            ],
            if (showTts) ...[
              const SizedBox(height: 16),
              TextField(
                key: const ValueKey('split-update-tts'),
                controller: _ttsCtrl,
                decoration: const InputDecoration(
                  labelText: 'TTS text',
                  helperText: 'To match the reading. Blank speaks the word.',
                  helperMaxLines: 4,
                  border: OutlineInputBorder(),
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                ),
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

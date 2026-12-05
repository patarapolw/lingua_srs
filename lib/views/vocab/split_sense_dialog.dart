/// *Split off another sense…* in the word editor (#377): asks the AI which
/// senses of a saved word its meaning doesn't cover, lets the learner pick
/// one, and opens it in the word editor as a copy of the word, to edit and
/// save in its lesson.
library;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/vocab_item.dart';
import '../../providers/app_provider.dart';
import '../../services/ai/new_word_suggestions.dart';
import '../../services/yaml_parser_service.dart';
import 'vocab_edit_dialog.dart';

/// Asks for the other senses of [vocab], saved in the lesson [lessonId] of
/// [targetLanguage], and opens the one picked in the word editor. The word
/// of the new word if it was saved, else null.
Future<String?> showSplitOffSense(
  BuildContext context,
  VocabItem vocab, {
  required String lessonId,
  required String targetLanguage,
}) async {
  final provider = context.read<AppProvider>();
  final savedExamples = NewWordSuggestions.savedExampleIds(
    vocab,
    provider.getSentenceById,
  );
  final picked = await showDialog<NewWordSuggestion>(
    context: context,
    builder: (_) =>
        SplitSenseDialog(vocab: vocab, savedExamples: savedExamples),
  );
  if (picked == null || !context.mounted) return null;
  final word = NewWordSuggestions.newWord(
    vocab,
    picked,
    savedExamples: savedExamples,
  );
  final saved = await VocabEditDialog.show(
    context,
    word,
    lessonId: lessonId,
    copyOf: vocab,
    draftExamples: NewWordSuggestions.draftExamples(
      picked,
      targetLanguage: targetLanguage,
      lessonId: lessonId,
    ),
  );
  return saved == true ? word.targetWord : null;
}

/// Lists the other senses of [vocab] the AI suggests, to pick one. Pops
/// with the sense picked, or null.
class SplitSenseDialog extends StatefulWidget {
  const SplitSenseDialog({
    super.key,
    required this.vocab,
    required this.savedExamples,
  });

  final VocabItem vocab;

  /// The ids of [vocab]'s examples listed to the AI
  /// ([NewWordSuggestions.savedExampleIds]).
  final List<String> savedExamples;

  @override
  State<SplitSenseDialog> createState() => _SplitSenseDialogState();
}

class _SplitSenseDialogState extends State<SplitSenseDialog> {
  List<NewWordSuggestion>? _senses;
  Object? _error;
  int? _picked;

  @override
  void initState() {
    super.initState();
    _ask();
  }

  Future<void> _ask() async {
    setState(() {
      _senses = null;
      _error = null;
      _picked = null;
    });
    try {
      final senses = await context.read<AppProvider>().suggestOtherSenses(
        widget.vocab,
        savedExamples: widget.savedExamples,
      );
      if (!mounted) return;
      setState(() {
        _senses = senses;
        if (senses.length == 1) _picked = 0;
      });
    } catch (error) {
      // Never leave the spinner turning: say so, and offer to try again.
      if (mounted) setState(() => _error = error);
    }
  }

  static String _label(NewWordSuggestion sense) {
    final reading = sense.reading;
    return reading == null || reading.isEmpty
        ? sense.word
        : '${sense.word} ($reading)';
  }

  Widget _content(BuildContext context) {
    final theme = Theme.of(context);
    final senses = _senses;
    if (_error != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Could not get other senses: $_error',
            style: TextStyle(color: theme.colorScheme.error),
          ),
          const SizedBox(height: 8),
          TextButton(onPressed: _ask, child: const Text('Retry')),
        ],
      );
    }
    if (senses == null) {
      return const Row(
        children: [
          SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: 12),
          Expanded(child: Text('Asking the AI for other senses…')),
        ],
      );
    }
    if (senses.isEmpty) {
      return Text(
        'The AI found no other sense of "${widget.vocab.targetWord}" to '
        'learn as a word of its own.',
      );
    }
    return SingleChildScrollView(
      child: RadioGroup<int>(
        groupValue: _picked,
        onChanged: (index) => setState(() => _picked = index),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (index, sense) in senses.indexed)
              RadioListTile<int>(
                value: index,
                contentPadding: EdgeInsets.zero,
                title: Text('${_label(sense)} — ${sense.meaning}'),
                subtitle: sense.notes.trim().isEmpty
                    ? null
                    : Text(sense.notes.trim()),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final senses = _senses;
    final picked = _picked;
    return AlertDialog(
      title: Text('Other senses of ${widget.vocab.targetWord}'),
      content: SizedBox(width: 480, child: _content(context)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: senses == null || picked == null
              ? null
              : () => Navigator.pop(context, senses[picked]),
          child: const Text('Copy as new word'),
        ),
      ],
    );
  }
}

/// *Split off another sense…* in the word editor (#377): asks the AI which
/// senses of a saved word its meaning doesn't cover, lets the learner pick
/// one, and opens it in the word editor as a copy of the word, to edit and
/// save in its lesson. The list then opens again, so another sense can be
/// picked without asking the AI again.
library;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/vocab_item.dart';
import '../../providers/app_provider.dart';
import '../../services/ai/new_word_suggestions.dart';
import '../../services/yaml_parser_service.dart';
import '../ai/ai_error_notice.dart';
import 'vocab_edit_dialog.dart';

/// Asks for the other senses of [vocab], saved in the lesson [lessonId] of
/// [targetLanguage], and opens the one picked in the word editor. Its
/// meanings are written in [meaningLanguage], empty when the lesson doesn't
/// say.
///
/// When the editor closes, saved or not, the same senses are listed again,
/// with those saved marked as added, until the learner closes the list or
/// every sense is added. [afterSave] runs on each new word saved, before
/// the list opens again. Returns the new words saved, in order.
Future<List<VocabItem>> showSplitOffSense(
  BuildContext context,
  VocabItem vocab, {
  required String lessonId,
  required String targetLanguage,
  required String meaningLanguage,
  Future<void> Function(VocabItem word)? afterSave,
}) async {
  final provider = context.read<AppProvider>();
  final savedExamples = NewWordSuggestions.savedExampleIds(
    vocab,
    provider.getSentenceById,
  );
  List<NewWordSuggestion>? senses;
  final added = <int>{};
  final addedWords = <VocabItem>[];
  while (true) {
    if (!context.mounted) break;
    final pick = await showDialog<SplitSensePick>(
      context: context,
      builder: (_) => SplitSenseDialog(
        vocab: vocab,
        savedExamples: savedExamples,
        senses: senses,
        added: added,
      ),
    );
    if (pick == null || !context.mounted) break;
    senses = pick.senses;
    final sense = senses[pick.index];
    final word = NewWordSuggestions.newWord(
      vocab,
      sense,
      savedExamples: savedExamples,
    );
    final saved = await VocabEditDialog.show(
      context,
      word,
      lessonId: lessonId,
      copyOf: vocab,
      draftExamples: NewWordSuggestions.draftExamples(
        sense,
        targetLanguage: targetLanguage,
        meaningLanguage: meaningLanguage,
        isVerb: word.isVerb,
        lessonId: lessonId,
      ),
      splitSuggestion: sense,
    );
    if (saved == true) {
      added.add(pick.index);
      addedWords.add(word);
      await afterSave?.call(word);
    }
    if (added.length == senses.length) break;
  }
  return addedWords;
}

/// The sense picked in [SplitSenseDialog]: [index] in [senses], the senses
/// the AI suggested, kept to list them again.
typedef SplitSensePick = ({List<NewWordSuggestion> senses, int index});

/// Lists the other senses of [vocab] the AI suggests, to pick one. Pops
/// with the sense picked, or null.
class SplitSenseDialog extends StatefulWidget {
  const SplitSenseDialog({
    super.key,
    required this.vocab,
    required this.savedExamples,
    this.senses,
    this.added = const {},
  });

  final VocabItem vocab;

  /// The ids of [vocab]'s examples listed to the AI
  /// ([NewWordSuggestions.savedExampleIds]).
  final List<String> savedExamples;

  /// The senses already suggested, listed without asking the AI again; null
  /// to ask.
  final List<NewWordSuggestion>? senses;

  /// The indexes in [senses] already saved as new words: marked, and not
  /// picked again.
  final Set<int> added;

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
    final senses = widget.senses;
    if (senses == null) {
      _ask();
    } else {
      _show(senses);
    }
  }

  /// Lists [senses], with the only one not yet added already picked.
  void _show(List<NewWordSuggestion> senses) {
    _senses = senses;
    final left = [
      for (var i = 0; i < senses.length; i++)
        if (!widget.added.contains(i)) i,
    ];
    _picked = left.length == 1 ? left.single : null;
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
      setState(() => _show(senses));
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
    if (_error case final error?) {
      return AiErrorNotice(
        prefix: 'Could not get other senses: ',
        error: error,
        onRetry: _ask,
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
                enabled: !widget.added.contains(index),
                contentPadding: EdgeInsets.zero,
                title: Text('${_label(sense)} — ${sense.meaning}'),
                subtitle: _subtitle(theme, sense, index),
              ),
          ],
        ),
      ),
    );
  }

  Widget? _subtitle(ThemeData theme, NewWordSuggestion sense, int index) {
    final notes = sense.notes.trim();
    if (!widget.added.contains(index)) {
      return notes.isEmpty ? null : Text(notes);
    }
    final added = Text(
      'Added as a new word',
      style: TextStyle(color: theme.colorScheme.primary),
    );
    if (notes.isEmpty) return added;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [Text(notes), added],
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
          child: Text(widget.added.isEmpty ? 'Cancel' : 'Close'),
        ),
        FilledButton(
          onPressed: senses == null || picked == null
              ? null
              : () => Navigator.pop<SplitSensePick>(context, (
                  senses: senses,
                  index: picked,
                )),
          child: const Text('Copy as new word'),
        ),
      ],
    );
  }
}

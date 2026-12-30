import 'package:material_ui/material_ui.dart';

import '../languages/noun_gender.dart';
import '../models/vocab_item.dart';

/// A word as written, with a noun's gender after it, small and muted, as in
/// a dictionary: *maison f* ([NounGender]). Only the word when its notes
/// don't say one. Not for the front of a card, where it could be a hint.
class WordWithGender extends StatelessWidget {
  const WordWithGender({
    super.key,
    required this.vocab,
    this.style,
    this.textAlign,
  });

  final VocabItem vocab;

  /// The word's style.
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final gender = NounGender.of(vocab);
    if (gender == null) {
      return Text(vocab.targetWord, style: style, textAlign: textAlign);
    }
    final theme = Theme.of(context);
    return Text.rich(
      TextSpan(
        text: vocab.targetWord,
        children: [
          // Stays on the line of the word's end.
          TextSpan(
            text: '\u00a0${gender.replaceAll(' ', '\u00a0')}',
            style: theme.textTheme.titleMedium?.copyWith(
              fontStyle: FontStyle.italic,
              fontWeight: FontWeight.normal,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      semanticsLabel: '${vocab.targetWord}, ${NounGender.spoken(gender)}',
      style: style,
      textAlign: textAlign,
    );
  }
}

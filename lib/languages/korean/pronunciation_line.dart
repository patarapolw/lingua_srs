import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../providers/app_provider.dart';
import '../language_support.dart';
import 'korean_pronunciation_service.dart';

/// Optional romanization / IPA lines under Korean text. Renders nothing unless
/// the matching setting is on, the language is Korean, and the text has Hangul.
class PronunciationLine extends StatelessWidget {
  const PronunciationLine({
    super.key,
    required this.text,
    required this.languageCode,
    this.centered = true,
    required this.target,
  });

  final String text;
  final String languageCode;
  final bool centered;
  final PronunciationTarget target;

  @override
  Widget build(BuildContext context) {
    if (!LanguageSupport.of(languageCode).hasPronunciationLine ||
        !KoreanPronunciationService.containsHangul(text)) {
      return const SizedBox.shrink();
    }
    final provider = context.watch<AppProvider>();
    final lines = <String>[
      if (provider.showRomanization(target))
        KoreanPronunciationService.romanize(text),
      if (provider.showIpa(target))
        '[${KoreanPronunciationService.toIpa(text)}]',
    ];
    if (lines.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: centered
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          for (final line in lines)
            Text(
              line,
              style: style,
              textAlign: centered ? TextAlign.center : TextAlign.start,
            ),
        ],
      ),
    );
  }
}

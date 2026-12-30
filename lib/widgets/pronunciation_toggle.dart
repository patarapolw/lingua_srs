import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../languages/language_support.dart';
import '../providers/app_provider.dart';

/// Popup-menu entry holding the pronunciation toggles. Tapping a toggle does
/// not close the menu, so several can be flipped in one visit.
class PronunciationToggleMenuEntry extends PopupMenuEntry<String> {
  const PronunciationToggleMenuEntry({
    super.key,
    required this.language,
    required this.enabled,
  });

  /// The language of the lesson, whose pronunciation these are for.
  final String language;

  final bool enabled;

  @override
  double get height => 120;

  @override
  bool represents(String? value) => false;

  @override
  State<PronunciationToggleMenuEntry> createState() =>
      _PronunciationToggleMenuEntryState();
}

class _PronunciationToggleMenuEntryState
    extends State<PronunciationToggleMenuEntry> {
  @override
  Widget build(BuildContext context) {
    return PronunciationToggles(
      language: widget.language,
      enabled: widget.enabled,
    );
  }
}

/// One row per target: label plus [RR] [IPA] toggle buttons. A language
/// without the pronunciation line ([LanguageSupport.hasPronunciationLine]) has
/// only [IPA] for vocabulary, for the words whose notes say how they sound.
class PronunciationToggles extends StatelessWidget {
  const PronunciationToggles({
    super.key,
    required this.language,
    required this.enabled,
  });

  final String language;

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final hasLine = LanguageSupport.of(language).hasPronunciationLine;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Pronunciation cue',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          for (final target in [
            PronunciationTarget.vocabulary,
            if (hasLine) PronunciationTarget.sentence,
          ]) ...[
            if (target.index > 0) const SizedBox(height: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 84,
                  child: Opacity(
                    opacity: enabled ? 1 : 0.5,
                    child: IgnorePointer(
                      ignoring: !enabled,
                      child: Text(
                        target.label,
                        style: theme.textTheme.labelMedium,
                      ),
                    ),
                  ),
                ),
                ToggleButtons(
                  isSelected: [
                    if (hasLine) provider.showRomanization(target),
                    hasLine
                        ? provider.showIpa(target)
                        : provider.showWordSound(language),
                  ],
                  onPressed: enabled
                      ? (index) => switch ((hasLine, index)) {
                          (false, _) => provider.toggleWordSound(language),
                          (true, 0) => provider.toggleRomanization(target),
                          (true, _) => provider.toggleIpa(target),
                        }
                      : null,
                  borderRadius: BorderRadius.circular(8),
                  constraints: const BoxConstraints(
                    minHeight: 36,
                    minWidth: 52,
                  ),
                  children: [
                    if (hasLine)
                      Tooltip(
                        message: 'Revised Romanization',
                        child: Text(
                          'RR',
                          key: ValueKey(
                            'pronunciation-${target.name}-romanization',
                          ),
                        ),
                      ),
                    Tooltip(
                      message: 'International Phonetic Alphabet',
                      child: Text(
                        'IPA',
                        key: ValueKey('pronunciation-${target.name}-ipa'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

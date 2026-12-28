import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../languages/language_support.dart';
import '../providers/app_provider.dart';
import 'raised_text.dart';

/// Popup-menu entry holding [ReadingStyleToggles]. Tapping one does not close
/// the menu, so the card behind it can be seen to change.
class ReadingStyleMenuEntry extends PopupMenuEntry<String> {
  const ReadingStyleMenuEntry({
    super.key,
    required this.language,
    required this.enabled,
  });

  /// The language of the lesson, whose readings these are for.
  final String language;

  final bool enabled;

  @override
  double get height => 120;

  @override
  bool represents(String? value) => false;

  @override
  State<ReadingStyleMenuEntry> createState() => _ReadingStyleMenuEntryState();
}

class _ReadingStyleMenuEntryState extends State<ReadingStyleMenuEntry> {
  @override
  Widget build(BuildContext context) =>
      ReadingStyleToggles(language: widget.language, enabled: widget.enabled);
}

/// How readings in [language] are shown: how tones are written, as a choice
/// of two examples (`xué`, `xue2`), and whether they are coloured, as a
/// button with each tone's number in its colour. Under the reading's name
/// (*Pinyin*). Nothing for a language without a choice
/// ([LanguageSupport.readingOptions]).
class ReadingStyleToggles extends StatelessWidget {
  const ReadingStyleToggles({
    super.key,
    required this.language,
    required this.enabled,
  });

  final String language;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final support = LanguageSupport.of(language);
    final options = support.readingOptions;
    if (options == null) return const SizedBox.shrink();
    final provider = context.watch<AppProvider>();
    final style = provider.readingStyleOf(language);
    final theme = Theme.of(context);
    Widget row(String label, Widget buttons) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 64,
          child: Opacity(
            opacity: enabled ? 1 : 0.5,
            child: Text(label, style: theme.textTheme.labelMedium),
          ),
        ),
        Flexible(
          child: FittedBox(fit: BoxFit.scaleDown, child: buttons),
        ),
      ],
    );
    const constraints = BoxConstraints(minHeight: 36, minWidth: 52);
    final radius = BorderRadius.circular(8);
    Widget padded(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: child,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            support.readingLabel,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          row(
            'Tones',
            ToggleButtons(
              isSelected: [!style.otherTones, style.otherTones],
              onPressed: enabled
                  ? (index) => provider.setReadingStyle(
                      language,
                      style.copyWith(otherTones: index == 1),
                    )
                  : null,
              borderRadius: radius,
              constraints: constraints,
              children: [
                for (final (i, tones) in [
                  options.tones,
                  options.otherTones,
                ].indexed)
                  Tooltip(
                    message: tones.name,
                    child: padded(
                      RaisedText(
                        tones.example,
                        key: ValueKey('reading-tones-$i'),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          row(
            'Colors',
            ToggleButtons(
              isSelected: [style.toneColors],
              onPressed: enabled
                  ? (_) => provider.setReadingStyle(
                      language,
                      style.copyWith(toneColors: !style.toneColors),
                    )
                  : null,
              borderRadius: radius,
              constraints: constraints,
              children: [
                Tooltip(
                  message: 'Color each syllable by its tone',
                  child: padded(
                    Opacity(
                      opacity: enabled ? 1 : 0.5,
                      child: Text.rich(
                        TextSpan(
                          children: [
                            for (
                              var tone = 1;
                              tone <= options.toneColors.length;
                              tone++
                            )
                              TextSpan(
                                text: tone == 1 ? '1' : ' $tone',
                                style: TextStyle(
                                  color: options.colorOf(
                                    tone,
                                    theme.brightness,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        key: const ValueKey('reading-tone-colors'),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

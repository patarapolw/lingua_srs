import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/app_provider.dart';
import '../services/locale_names.dart';

/// Picks the language shown, in an app bar: lessons, pools, the study queue
/// and Study activity are of one language at a time (`AppProvider
/// .activeLanguage`). Renders nothing while only one language is being
/// learned, so there is nothing to pick.
class LanguageSelector extends StatelessWidget {
  const LanguageSelector({super.key});

  /// The name shown for [language], a `Lesson.languageKey`:
  /// `Mandarin Chinese (Taiwan)` for `zh-tw`, and `Mandarin Chinese
  /// (Singapore)` for another Mandarin region. `zh`, under which every
  /// region keeps its AI instructions (`Lesson.aiInstructionsKeyOf`), is
  /// `Mandarin Chinese`.
  static String nameOf(String language) {
    final key = language.toLowerCase();
    final name = _names[key] ?? LocaleNames.of(language);
    return key.startsWith('zh-') && !_names.containsKey(key)
        ? 'Mandarin $name'
        : name;
  }

  /// [nameOf] where there is little room, so that the region isn't what is
  /// cut off: `Mandarin (Taiwan)`.
  static String shortNameOf(String language) =>
      nameOf(language).replaceFirst('Mandarin Chinese (', 'Mandarin (');

  static const _names = {
    'zh': 'Mandarin Chinese',
    'zh-cn': 'Mandarin Chinese (Mainland)',
    'zh-tw': 'Mandarin Chinese (Taiwan)',
  };

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final languages = provider.languages;
    final active = provider.activeLanguage;
    if (languages.length < 2 || active == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    // The name on a wide screen; the code where the app bar is short of room.
    final compact = MediaQuery.sizeOf(context).width < 700;
    return PopupMenuButton<String>(
      key: const ValueKey('language-selector'),
      tooltip: 'Language: ${nameOf(active)}',
      initialValue: active,
      onSelected: provider.setActiveLanguage,
      itemBuilder: (_) => [
        for (final language in languages)
          PopupMenuItem<String>(
            value: language,
            child: Row(
              children: [
                Icon(
                  Icons.check,
                  size: 20,
                  color: language == active
                      ? theme.colorScheme.primary
                      : Colors.transparent,
                ),
                const SizedBox(width: 8),
                Flexible(child: Text(nameOf(language))),
              ],
            ),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              compact ? active.toUpperCase() : nameOf(active),
              style: theme.textTheme.labelLarge,
            ),
            const Icon(Icons.arrow_drop_down),
          ],
        ),
      ),
    );
  }
}

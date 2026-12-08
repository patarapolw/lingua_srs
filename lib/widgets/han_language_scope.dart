import 'package:material_ui/material_ui.dart';

import '../languages/han_locale.dart';
import '../services/han_fonts.dart';

/// Draws the Han characters of the text below it with [language]'s shapes
/// (#474): its [HanLocale] is the locale of the theme's text styles and
/// the default text style, which the system's font fallback goes by, and
/// on the web its [HanFonts] come first among the fallback fonts. Dialogs
/// and other routes opened from below it keep it, as they keep the theme.
/// A language not written with Han characters changes nothing.
class HanLanguageScope extends StatelessWidget {
  /// A lesson's language tag, or a language switch's key.
  final String? language;
  final Widget child;

  const HanLanguageScope({
    super.key,
    required this.language,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final locale = HanLocale.of(language);
    if (locale == null) return child;
    if (!HanFonts.enabled) return _apply(context, locale, const []);
    return ValueListenableBuilder(
      valueListenable: HanFonts.families,
      builder: (context, _, _) =>
          _apply(context, locale, HanFonts.fallbackFor(locale)),
    );
  }

  Widget _apply(BuildContext context, Locale locale, List<String> fonts) {
    final style = styleOf(locale, fonts);
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.merge(_everyStyle(style)),
        primaryTextTheme: theme.primaryTextTheme.merge(_everyStyle(style)),
      ),
      child: DefaultTextStyle.merge(style: style, child: child),
    );
  }

  /// What text in [locale] takes on, with [fonts] first among its
  /// fallback fonts.
  @visibleForTesting
  static TextStyle styleOf(Locale locale, List<String> fonts) => TextStyle(
    locale: locale,
    fontFamilyFallback: fonts.isEmpty ? null : fonts,
  );

  static TextTheme _everyStyle(TextStyle style) => TextTheme(
    displayLarge: style,
    displayMedium: style,
    displaySmall: style,
    headlineLarge: style,
    headlineMedium: style,
    headlineSmall: style,
    titleLarge: style,
    titleMedium: style,
    titleSmall: style,
    bodyLarge: style,
    bodyMedium: style,
    bodySmall: style,
    labelLarge: style,
    labelMedium: style,
    labelSmall: style,
  );
}

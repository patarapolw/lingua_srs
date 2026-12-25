import 'package:material_ui/material_ui.dart';

import '../../languages/language_support.dart';
import '../../models/lesson.dart';
import '../language_selector.dart';
import 'lesson_language_dialog.dart';

/// The top of the import screen: the language of lessons that don't state
/// theirs, and beside it an *Import from* menu of the other formats that
/// language can be imported from ([LanguageSupport.importFormats]), such as
/// a Pleco export for Mandarin. A language without any has no menu.
///
/// Unlike [LanguageSelector], it offers languages with no lessons yet, and
/// picking one leaves the app's language as it is.
class ImportLanguageRow extends StatelessWidget {
  /// The language shown, a tag (`zh-TW`), or null when none is known.
  final String? language;

  /// The languages being learned (`AppProvider.languages`), offered after
  /// the official ones ([LanguageSupport.official]).
  final List<String> learned;

  final List<ImportFormat> formats;
  final bool enabled;
  final ValueChanged<String> onLanguage;
  final ValueChanged<ImportFormat> onFormat;

  const ImportLanguageRow({
    super.key,
    required this.language,
    required this.learned,
    required this.formats,
    required this.enabled,
    required this.onLanguage,
    required this.onFormat,
  });

  /// The menu's value for a language it doesn't list.
  static const _other = '';

  Future<void> _select(BuildContext context, String value) async {
    if (value != _other) {
      onLanguage(value);
      return;
    }
    final chosen = await showDialog<String>(
      context: context,
      builder: (_) => const LessonLanguageDialog(explain: false),
    );
    if (chosen != null) onLanguage(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = language;
    final shownKey = shown == null ? null : Lesson.languageKeyOf(shown);
    // The official languages always, then others being learned, then the
    // rest: each language once.
    final keys = <String>{};
    List<String> unlisted(Iterable<String> tags) => [
      for (final tag in tags)
        if (keys.add(Lesson.languageKeyOf(tag))) tag,
    ];
    final official = unlisted(LanguageSupport.official);
    final alsoLearned = unlisted([
      for (final key in learned) LessonLanguageDialog.languageTag(key) ?? key,
    ]);
    final others = unlisted(LessonLanguageDialog.choices);
    // One picked by its code stays in the menu while it is the one shown.
    if (shown != null) alsoLearned.addAll(unlisted([shown]));

    PopupMenuItem<String> item(String tag) {
      final selected = Lesson.languageKeyOf(tag) == shownKey;
      return PopupMenuItem(
        key: ValueKey('import-language-$tag'),
        value: tag,
        child: Row(
          children: [
            Icon(
              Icons.check,
              size: 20,
              color: selected ? theme.colorScheme.primary : Colors.transparent,
            ),
            const SizedBox(width: 8),
            Flexible(child: Text(LanguageSelector.nameOf(tag))),
          ],
        ),
      );
    }

    return Row(
      children: [
        Expanded(
          child: PopupMenuButton<String>(
            key: const ValueKey('import-language'),
            tooltip: 'Language of lessons that don\'t state theirs',
            enabled: enabled,
            position: PopupMenuPosition.under,
            onSelected: (value) => _select(context, value),
            itemBuilder: (_) => [
              for (final tag in official) item(tag),
              const PopupMenuDivider(),
              for (final tag in alsoLearned) item(tag),
              if (alsoLearned.isNotEmpty) const PopupMenuDivider(),
              for (final tag in others) item(tag),
              const PopupMenuItem(
                key: ValueKey('import-language-other'),
                value: _other,
                child: Padding(
                  padding: EdgeInsets.only(left: 28),
                  child: Text('Other languages…'),
                ),
              ),
            ],
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: 'Language',
                border: const OutlineInputBorder(),
                isDense: true,
                enabled: enabled,
                suffixIcon: const Icon(Icons.arrow_drop_down),
                suffixIconConstraints: const BoxConstraints(minWidth: 36),
              ),
              child: Text(
                shown == null
                    ? 'Detect from the text'
                    // Beside the menu, a phone cuts the full name short.
                    : formats.isNotEmpty &&
                          MediaQuery.sizeOf(context).width < 700
                    ? LanguageSelector.shortNameOf(shown)
                    : LanguageSelector.nameOf(shown),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
        if (formats.isNotEmpty) ...[
          const SizedBox(width: 8),
          MenuAnchor(
            menuChildren: [
              for (final format in formats)
                MenuItemButton(
                  key: ValueKey('import-format-${format.name}'),
                  onPressed: enabled ? () => onFormat(format) : null,
                  child: Text(format.label),
                ),
            ],
            builder: (context, controller, _) => OutlinedButton(
              key: const ValueKey('import-from'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.only(left: 12, right: 6),
              ),
              onPressed: enabled
                  ? () => controller.isOpen
                        ? controller.close()
                        : controller.open()
                  : null,
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [Text('Import from'), Icon(Icons.arrow_drop_down)],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

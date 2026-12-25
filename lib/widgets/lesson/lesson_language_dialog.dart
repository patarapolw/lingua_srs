import 'package:material_ui/material_ui.dart';

import '../../services/locale_names.dart';
import '../language_selector.dart';

/// Asks which language [count] lessons are in, when nothing in them says or
/// shows it: no `target:`, no entry keyed by a language, and no Hangul, kana
/// or Han characters to tell it by (`LessonLanguageUnknownException`, #296).
/// Every way of importing lessons asks with this, once per import however
/// many lessons need it. Returns the language (`es`, `zh-TW`), or null when
/// cancelled.
Future<String?> askLessonLanguage(BuildContext context, {int count = 1}) =>
    showDialog<String>(
      context: context,
      builder: (_) => LessonLanguageDialog(count: count),
    );

/// The dialog of [askLessonLanguage]: common languages to tap, and a field
/// for any other language code.
class LessonLanguageDialog extends StatefulWidget {
  final int count;

  /// Whether it is asked because a lesson doesn't say its language, which it
  /// then explains. False when the person opened it to pick one.
  final bool explain;

  const LessonLanguageDialog({super.key, this.count = 1, this.explain = true});

  /// The languages offered by name, here and in the import screen's menu:
  /// those with something to import from (`LanguageSupport.importFormats`),
  /// so that a name says the app has words for it (#12). Korean, Japanese and
  /// Chinese are listed though their script usually decides, for text that
  /// doesn't show it. Any other language's code can be entered.
  /// Languages written right to left (Arabic, Hebrew) are left out, since
  /// the app doesn't lay them out yet.
  static const choices = [
    'es',
    'fr',
    'de',
    'it',
    'pt',
    'ru',
    'vi',
    'ko',
    'ja',
    'zh-CN',
    'zh-TW',
    'yue',
  ];

  /// [code] cleaned up as a language tag (`zh-tw` → `zh-TW`), or null when
  /// its language is not one the app knows a name for.
  static String? languageTag(String code) {
    final parts = code.trim().split(RegExp('[-_]'));
    if (parts.first.isEmpty || !LocaleNames.isLanguage(parts.first)) {
      return null;
    }
    return [
      parts.first.toLowerCase(),
      for (final part in parts.skip(1))
        part.length == 4
            ? '${part[0].toUpperCase()}${part.substring(1).toLowerCase()}'
            : part.toUpperCase(),
    ].join('-');
  }

  @override
  State<LessonLanguageDialog> createState() => _LessonLanguageDialogState();
}

class _LessonLanguageDialogState extends State<LessonLanguageDialog> {
  final _otherController = TextEditingController();
  String? _otherError;

  @override
  void dispose() {
    _otherController.dispose();
    super.dispose();
  }

  void _useOther() {
    final tag = LessonLanguageDialog.languageTag(_otherController.text);
    if (tag == null) {
      setState(
        () => _otherError = 'Enter a language code, such as es or pt-BR',
      );
      return;
    }
    Navigator.of(context).pop(tag);
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.count;
    return AlertDialog(
      title: Text(
        !widget.explain
            ? 'Import language'
            : count == 1
            ? 'Which language is this lesson in?'
            : 'Which language are these $count lessons in?',
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.explain) ...[
                Text(
                  count == 1
                      ? "It has no target: and its words don't show the "
                            'language. Add target: to the file to skip this '
                            'question next time.'
                      : "They have no target: and their words don't show the "
                            'language. The language chosen is used for all of '
                            'them. Add target: to the files to skip this '
                            'question next time.',
                ),
                const SizedBox(height: 16),
              ],
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final language in LessonLanguageDialog.choices)
                    ActionChip(
                      key: ValueKey('lesson-language-$language'),
                      label: Text(LanguageSelector.nameOf(language)),
                      onPressed: () => Navigator.of(context).pop(language),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                key: const ValueKey('lesson-language-other'),
                controller: _otherController,
                decoration: InputDecoration(
                  labelText: 'Other language code',
                  hintText: 'e.g. pt-BR, nl, th',
                  errorText: _otherError,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (_) {
                  if (_otherError != null) setState(() => _otherError = null);
                },
                onSubmitted: (_) => _useOther(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _useOther, child: const Text('Use code')),
      ],
    );
  }
}

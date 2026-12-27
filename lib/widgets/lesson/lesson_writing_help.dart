import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/docs_site.dart';

/// The help over the editor of Add Lessons: [text], and while the editor is
/// empty, a link after it to the lesson format on the documentation website.
class LessonWritingHelp extends StatefulWidget {
  const LessonWritingHelp({
    super.key,
    required this.text,
    required this.editor,
  });

  final String text;

  /// The editor's text.
  final TextEditingController editor;

  static const linkLabel = 'How to write a lesson';

  @override
  State<LessonWritingHelp> createState() => _LessonWritingHelpState();
}

class _LessonWritingHelpState extends State<LessonWritingHelp> {
  final _openDocs = TapGestureRecognizer()
    ..onTap = () => DocsSite.open(DocsSite.lessonFormat);

  @override
  void dispose() {
    _openDocs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;
    // Listens by itself: the screen isn't built again for each key typed.
    return ValueListenableBuilder(
      valueListenable: widget.editor,
      builder: (context, value, _) => Text.rich(
        TextSpan(
          text: widget.text,
          children: [
            if (value.text.trim().isEmpty) ...[
              const TextSpan(text: ' '),
              TextSpan(
                text: LessonWritingHelp.linkLabel,
                style: TextStyle(
                  color: color,
                  decoration: TextDecoration.underline,
                  decorationColor: color,
                ),
                recognizer: _openDocs,
              ),
            ],
          ],
        ),
        style: theme.textTheme.bodySmall,
      ),
    );
  }
}

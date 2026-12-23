import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// What the DeepSeek API key is for, with a link to where to get one.
/// Above the key field in Settings and in the AI settings a chat opens.
class AiKeyIntro extends StatefulWidget {
  const AiKeyIntro({super.key});

  @override
  State<AiKeyIntro> createState() => _AiKeyIntroState();
}

class _AiKeyIntroState extends State<AiKeyIntro> {
  static final _platformUrl = Uri.parse('https://platform.deepseek.com/');

  final _openPlatform = TapGestureRecognizer()
    ..onTap = () =>
        launchUrl(_platformUrl, mode: LaunchMode.externalApplication);

  @override
  void dispose() {
    _openPlatform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Text.rich(
      TextSpan(
        children: [
          const TextSpan(text: 'Add your '),
          TextSpan(
            text: 'DeepSeek API key',
            style: TextStyle(
              color: color,
              decoration: TextDecoration.underline,
              decorationColor: color,
            ),
            recognizer: _openPlatform,
          ),
          const TextSpan(
            text:
                ' to ask questions about vocabulary and example sentences '
                'during quizzes.',
          ),
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../../services/ai/lesson_ai_prompt.dart';
import '../../services/web_demo.dart';
import 'web_api_key_options.dart';

/// The DeepSeek API key and custom AI instructions fields, shared by Settings
/// and the AI settings an AI chat opens: the instructions sent with every
/// chat, and those of one language ([languageName]), sent only with its
/// chats. Turning AI features off is not here: it stays in Settings.
class AiSettingsFields extends StatefulWidget {
  final TextEditingController apiKeyController;
  final TextEditingController instructionsController;

  /// The instructions of the language named [languageName]. Null hides the
  /// field, as when there are no lessons yet.
  final TextEditingController? languageInstructionsController;

  /// The name of the language [languageInstructionsController] is for, such
  /// as `Korean` or `Mandarin Chinese`.
  final String languageName;

  /// The saved key if DeepSeek rejected it, which the key field says for as
  /// long as it holds that key.
  final String? rejectedApiKey;

  /// Shows the Remove API key button, which calls this. Null hides it.
  final VoidCallback? onRemoveApiKey;

  /// Whether the web demo is to save the key in the browser, and what its
  /// checkbox calls. The apps always save it and show no checkbox.
  final bool rememberApiKey;
  final ValueChanged<bool> onRememberApiKey;

  /// False while saving: the remove button is disabled.
  final bool enabled;

  const AiSettingsFields({
    super.key,
    required this.apiKeyController,
    required this.instructionsController,
    this.languageInstructionsController,
    this.languageName = '',
    this.rejectedApiKey,
    this.onRemoveApiKey,
    required this.rememberApiKey,
    required this.onRememberApiKey,
    this.enabled = true,
  });

  @override
  State<AiSettingsFields> createState() => _AiSettingsFieldsState();
}

class _AiSettingsFieldsState extends State<AiSettingsFields> {
  bool _obscureApiKey = true;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ValueListenableBuilder(
          valueListenable: widget.apiKeyController,
          builder: (context, value, _) => TextField(
            controller: widget.apiKeyController,
            obscureText: _obscureApiKey,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: 'DeepSeek API key',
              hintText: 'sk-...',
              errorText:
                  widget.rejectedApiKey != null &&
                      value.text.trim() == widget.rejectedApiKey
                  ? 'DeepSeek rejected this key. Enter a new API key to use AI again.'
                  : null,
              errorMaxLines: 6,
              floatingLabelBehavior: FloatingLabelBehavior.always,
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.onRemoveApiKey case final onRemove?)
                    IconButton(
                      tooltip: 'Remove API key',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: widget.enabled ? onRemove : null,
                    ),
                  IconButton(
                    tooltip: _obscureApiKey ? 'Show API key' : 'Hide API key',
                    icon: Icon(
                      _obscureApiKey ? Icons.visibility : Icons.visibility_off,
                    ),
                    onPressed: () =>
                        setState(() => _obscureApiKey = !_obscureApiKey),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (WebDemo.enabled) ...[
          const SizedBox(height: 8),
          WebApiKeyOptions(
            remember: widget.rememberApiKey,
            onRemember: widget.enabled ? widget.onRememberApiKey : null,
          ),
        ],
        const SizedBox(height: 16),
        TextField(
          controller: widget.instructionsController,
          minLines: 2,
          maxLines: 6,
          maxLength: LessonAiPrompt.maxInstructionsChars,
          decoration: const InputDecoration(
            labelText: 'Custom AI instructions',
            hintText: 'e.g. Explain for an ESL learner',
            helperText: 'Sent with every AI chat.',
            alignLabelWithHint: true,
            floatingLabelBehavior: FloatingLabelBehavior.always,
          ),
        ),
        if (widget.languageInstructionsController case final controller?) ...[
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('language-ai-instructions'),
            controller: controller,
            minLines: 2,
            maxLines: 6,
            maxLength: LessonAiPrompt.maxInstructionsChars,
            decoration: InputDecoration(
              labelText: '${widget.languageName} AI instructions',
              hintText: 'e.g. What to explain about ${widget.languageName}',
              helperText: 'Sent only with ${widget.languageName} chats.',
              alignLabelWithHint: true,
              floatingLabelBehavior: FloatingLabelBehavior.always,
            ),
          ),
        ],
        const SizedBox(height: 10),
        Text(
          // The web demo says under the key field where the key is.
          '${WebDemo.enabled ? '' : 'The key is stored in this device’s secure storage. '}'
          'DeepSeek receives your questions, and for the merge and hint buttons your vocabulary’s words and meanings (for hints, every word of the same type).',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

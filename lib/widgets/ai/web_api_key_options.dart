import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/web_demo.dart';

/// Under the DeepSeek key field in the web demo (#632): where the key is kept,
/// what DeepSeek's terms say about a browser, and a checkbox to save the key,
/// which is otherwise gone once the tab closes.
class WebApiKeyOptions extends StatefulWidget {
  const WebApiKeyOptions({
    super.key,
    required this.remember,
    required this.onRemember,
  });

  final bool remember;

  /// Null disables the checkbox.
  final ValueChanged<bool>? onRemember;

  @override
  State<WebApiKeyOptions> createState() => _WebApiKeyOptionsState();
}

class _WebApiKeyOptionsState extends State<WebApiKeyOptions> {
  final _openTerms = TapGestureRecognizer()..onTap = WebDemo.openApiKeyTerms;

  @override
  void dispose() {
    _openTerms.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;
    final onRemember = widget.onRemember;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          key: const ValueKey('web-api-key-note'),
          TextSpan(
            style: theme.textTheme.bodySmall,
            children: [
              const TextSpan(text: '${WebDemo.apiKeyNote} '),
              TextSpan(
                text: WebDemo.apiKeyTermsLabel,
                style: TextStyle(
                  color: color,
                  decoration: TextDecoration.underline,
                  decorationColor: color,
                ),
                recognizer: _openTerms,
              ),
            ],
          ),
        ),
        CheckboxListTile(
          key: const ValueKey('remember-api-key'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text(WebDemo.rememberKeyLabel),
          subtitle: const Text(WebDemo.rememberKeyNote),
          value: widget.remember,
          onChanged: onRemember == null
              ? null
              : (value) => onRemember(value ?? false),
        ),
      ],
    );
  }
}

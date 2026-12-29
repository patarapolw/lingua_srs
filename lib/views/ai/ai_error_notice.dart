/// What a failed AI request shows, and the way to enter a new DeepSeek API
/// key when the failure is that DeepSeek rejected the saved one.
library;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../providers/app_provider.dart';
import '../../services/ai/deepseek_service.dart';
import 'ai_settings_dialog.dart';

/// Whether a request failed with [error] because DeepSeek rejected the key.
bool isRejectedKey(Object? error) =>
    error is DeepSeekException && error.isAuthError;

/// Opens the AI settings over the current screen, where nothing typed is
/// lost, to enter a new API key.
class EnterApiKeyButton extends StatelessWidget {
  const EnterApiKeyButton({super.key, this.language});

  static const label = 'Enter new API key';

  /// See [AiSettingsDialog.language].
  final String? language;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    icon: const Icon(Icons.key),
    label: const Text(label),
    onPressed: () => AiSettingsDialog.show(context, language: language),
  );
}

/// Says that an AI request failed with [error], after [prefix], with a Retry
/// button that calls [onRetry]; none when null, as where the button that asked
/// is still there. For a rejected key it has [EnterApiKeyButton] instead,
/// until a new key is saved.
class AiErrorNotice extends StatelessWidget {
  const AiErrorNotice({
    super.key,
    required this.error,
    this.prefix = '',
    this.onRetry,
  });

  final Object error;
  final String prefix;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final rejected = isRejectedKey(error);
    final needsKey =
        rejected && !context.select<AppProvider, bool>((p) => p.canUseAi);
    final replaced = rejected && !needsKey;
    if (replaced && onRetry == null) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          replaced ? 'The API key was changed.' : '$prefix$error',
          style: replaced
              ? null
              : TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        const SizedBox(height: 8),
        if (needsKey)
          const EnterApiKeyButton()
        else if (onRetry != null)
          TextButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    );
  }
}

/// A snack bar saying that an AI request failed with [error], after [prefix].
/// For a rejected key it has an action that opens the AI settings over
/// [context], and stays longer.
SnackBar aiErrorSnackBar(BuildContext context, String prefix, Object error) {
  final content = Text('$prefix$error');
  if (!isRejectedKey(error)) return SnackBar(content: content);
  return SnackBar(
    content: content,
    duration: const Duration(seconds: 10),
    // Without this, the action makes it persist and the duration is ignored.
    persist: false,
    action: SnackBarAction(
      label: 'AI settings',
      onPressed: () {
        if (context.mounted) AiSettingsDialog.show(context);
      },
    ),
  );
}

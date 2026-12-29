import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../services/ai/ai_question_suggestions.dart';
import '../../providers/app_provider.dart';
import '../../widgets/language_selector.dart';
import '../../widgets/ai/ai_key_intro.dart';
import '../../widgets/ai/ai_settings_fields.dart';
import '../../widgets/dialog_messenger.dart';
import '../../widgets/dialog_save_shortcuts.dart';

/// The AI settings alone, opened from an AI chat: the DeepSeek API key and
/// custom AI instructions, those sent with every chat and those of the
/// chat's [language]. A chat opened during a review can change them without
/// leaving the review for Settings. Turning AI features off stays in
/// Settings.
class AiSettingsDialog extends StatelessWidget {
  const AiSettingsDialog({super.key, this.language});

  /// The language of the chat it was opened from, whose instructions it
  /// shows. Null shows only those sent with every chat.
  final String? language;

  /// Opens the dialog over [context].
  static Future<void> show(BuildContext context, {String? language}) =>
      showDialog<void>(
        context: context,
        builder: (_) => AiSettingsDialog(language: language),
      );

  @override
  Widget build(BuildContext context) =>
      DialogMessenger(child: _AiSettingsDialogBody(language: language));
}

class _AiSettingsDialogBody extends StatefulWidget {
  const _AiSettingsDialogBody({this.language});

  final String? language;

  @override
  State<_AiSettingsDialogBody> createState() => _AiSettingsDialogState();
}

class _AiSettingsDialogState extends State<_AiSettingsDialogBody> {
  late final TextEditingController _apiKeyController;
  late final TextEditingController _instructionsController;

  /// The instructions of the chat's language, when it has one.
  TextEditingController? _languageInstructionsController;
  late bool _rememberApiKey;
  bool _saving = false;

  String? get _language {
    final language = widget.language?.trim();
    return language == null || language.isEmpty ? null : language;
  }

  @override
  void initState() {
    super.initState();
    final provider = context.read<AppProvider>();
    _apiKeyController = TextEditingController(text: provider.deepSeekApiKey);
    _rememberApiKey = provider.apiKeyRemembered;
    _instructionsController = TextEditingController(
      text: provider.aiInstructions,
    );
    if (_language case final language?) {
      _languageInstructionsController = TextEditingController(
        text: provider.languageAiInstructions(language),
      );
    }
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _instructionsController.dispose();
    _languageInstructionsController?.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final provider = context.read<AppProvider>();
      await provider.setDeepSeekApiKey(
        _apiKeyController.text,
        remember: _rememberApiKey,
      );
      await provider.setAiInstructions(_instructionsController.text);
      if ((_language, _languageInstructionsController) case (
        final language?,
        final controller?,
      )) {
        await provider.setLanguageAiInstructions(language, controller.text);
      }
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save AI settings: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _removeApiKey() async {
    setState(() => _saving = true);
    try {
      await context.read<AppProvider>().setDeepSeekApiKey('');
      if (mounted) _apiKeyController.clear();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not remove DeepSeek API key: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasKey = context.select<AppProvider, bool>(
      (provider) => provider.deepSeekApiKey.isNotEmpty,
    );
    final rejectedKey = context.select<AppProvider, String?>(
      (provider) => provider.rejectedDeepSeekApiKey,
    );
    return DialogSaveShortcuts(
      onSave: _save,
      autofocus: false,
      child: AlertDialog(
        title: const Text('AI settings'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                const AiKeyIntro(),
                const SizedBox(height: 16),
                AiSettingsFields(
                  apiKeyController: _apiKeyController,
                  instructionsController: _instructionsController,
                  languageInstructionsController:
                      _languageInstructionsController,
                  languageName: _language == null
                      ? ''
                      : LanguageSelector.nameOf(
                          AiQuestionSuggestions.learnerKey(_language!),
                        ),
                  rejectedApiKey: rejectedKey,
                  onRemoveApiKey: hasKey ? _removeApiKey : null,
                  rememberApiKey: _rememberApiKey,
                  onRememberApiKey: (remember) =>
                      setState(() => _rememberApiKey = remember),
                  enabled: !_saving,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Save'),
          ),
        ],
      ),
    );
  }
}

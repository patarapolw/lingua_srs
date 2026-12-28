/// Theme, autoplay, review limits, backup, AI key, sync and About.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../languages/japanese/jmdict/jmdict_store.dart';
import '../languages/korean/krdict/krdict_store.dart';
import '../providers/app_provider.dart';
import '../services/docs_site.dart';
import '../services/perf_log.dart';
import '../services/storage/backup_schedule.dart';
import '../services/storage/backup_service.dart';
import '../services/storage/storage_service.dart';
import '../services/study/review_log.dart';
import '../services/ai/question_log.dart';
import '../services/sync/sync_account_service.dart';
import '../services/sync/sync_client.dart';
import '../services/sync/sync_error_text.dart';
import '../services/sync/sync_pairing.dart';
import '../services/sync/sync_password_policy.dart';
import '../services/update/update_check.dart';
import '../services/web_demo.dart';
import '../widgets/ai/ai_key_intro.dart';
import '../widgets/ai/ai_settings_fields.dart';
import '../widgets/dialog_messenger.dart';
import '../widgets/icon_switch.dart';
import '../services/ai/ai_question_suggestions.dart';
import '../services/dictionary/wiktionary/wiktionary_store.dart';
import '../widgets/language_selector.dart';
import 'lesson/backup_reminder_banner.dart' show backupAgeText;
import 'storage_cleanup_dialog.dart';
import 'sync/pairing_confirmation.dart';
import 'sync/recovery_code_dialog.dart';

/// The Settings screen, a full page like the lesson, vocabulary and study
/// screens (#382). Theme, autoplay, AI on/off and sync apply at once; the
/// limits and the AI fields wait for Save in the app bar. Going back with
/// unsaved changes asks to discard them first.
///
/// As on Study activity, the language picker is in the app bar, beside Save. The limits
/// and the language's AI instructions are those of the language picked; edits
/// made for another language are kept until Save, which saves them all.
class SettingsView extends StatefulWidget {
  final bool isDarkMode;
  final VoidCallback? onToggleTheme;
  final SyncAccountService? syncAccountService;

  const SettingsView({
    super.key,
    this.isDarkMode = false,
    this.onToggleTheme,
    this.syncAccountService,
    this.showBackup = false,
  });

  /// Scrolls to *Backup and restore* when Settings opens, as the backup
  /// reminder asks (#356).
  final bool showBackup;

  /// Opens Settings as a page over [context].
  static Future<void> show(
    BuildContext context, {
    bool isDarkMode = false,
    VoidCallback? onToggleTheme,
    bool showBackup = false,
  }) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SettingsView(
        isDarkMode: isDarkMode,
        onToggleTheme: onToggleTheme,
        showBackup: showBackup,
      ),
    ),
  );

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

/// The limit fields as they stand: the *No limit* boxes and the fields'
/// text.
typedef _Limits = ({
  bool noReviewLimit,
  String reviews,
  bool noNewCardLimit,
  String newCards,
});

extension on _Limits {
  static int? _parse(String text) {
    final value = int.tryParse(text.trim());
    return value == null || value < 0 ? null : value;
  }

  /// What Save would store: a field is not read while its box is ticked.
  _Limits get saved => (
    noReviewLimit: noReviewLimit,
    reviews: noReviewLimit ? '' : reviews.trim(),
    noNewCardLimit: noNewCardLimit,
    newCards: noNewCardLimit ? '' : newCards.trim(),
  );

  int? get maxReviews => noReviewLimit ? null : _parse(reviews);
  int? get maxNewCards => noNewCardLimit ? null : _parse(newCards);
  bool get reviewsInvalid => !noReviewLimit && maxReviews == null;
  bool get newCardsInvalid => !noNewCardLimit && maxNewCards == null;
}

class _SettingsViewState extends State<SettingsView> {
  late final TextEditingController _apiKeyController;
  late final TextEditingController _aiInstructionsController;

  /// The AI instructions of [_limitsLanguage], the language shown. Null
  /// while there are no lessons.
  TextEditingController? _languageAiInstructionsController;
  late final TextEditingController _maxReviewsController;
  late final TextEditingController _maxNewCardsController;
  final _syncEmailController = TextEditingController();
  final _syncPasswordController = TextEditingController();
  final _syncConfirmPasswordController = TextEditingController();
  final _syncConfirmationCodeController = TextEditingController();
  final _syncRecoveryCodeController = TextEditingController();
  final _currentSyncPasswordController = TextEditingController();
  final _newSyncPasswordController = TextEditingController();
  final _newSyncConfirmPasswordController = TextEditingController();
  late bool _darkMode = widget.isDarkMode;
  bool _obscureSyncPassword = true;
  bool _obscureSyncConfirmPassword = true;
  bool _obscureCurrentSyncPassword = true;
  bool _obscureNewSyncPassword = true;
  bool _obscureNewSyncConfirmPassword = true;
  bool _creatingSyncAccount = false;
  bool _awaitingSyncConfirmation = false;
  bool _recoveringSyncAccount = false;
  bool _changingSyncPassword = false;
  bool _saving = false;

  /// The title of *Backup and restore*, which [SettingsView.showBackup]
  /// scrolls to.
  final _backupKey = GlobalKey();
  String? _maxReviewsError;

  /// The language whose limits the two limit fields show and save: the one
  /// picked at the top right ([AppProvider.activeLanguage]). Null while
  /// there are no lessons, when the fields are the default limits.
  String? _limitsLanguage;

  /// The limits of each language shown since Settings opened, as saved
  /// then.
  final _openedLimits = <String?, _Limits>{};

  /// Unsaved limits of languages shown before and no longer shown.
  final _limitDrafts = <String?, _Limits>{};

  /// The AI instructions of each language shown since Settings opened, as
  /// saved then, by [AiQuestionSuggestions.learnerKey]: Mandarin's regions
  /// share theirs.
  final _openedLanguageAi = <String, String>{};

  /// Unsaved AI instructions of languages no longer shown, by
  /// [AiQuestionSuggestions.learnerKey], with a language to save them under.
  final _languageAiDrafts = <String, ({String language, String text})>{};

  late final String _openedApiKey;

  /// Whether Save keeps the key in the browser, in the web demo (#632).
  late bool _rememberApiKey;
  late final bool _openedRememberApiKey;
  late final String _openedAiInstructions;
  late final AppProvider _provider;

  /// Whether the *No limit* switches are on. 0 in a field is a limit of 0.
  late bool _noReviewLimit;
  late bool _noNewCardLimit;
  String? _maxNewCardsError;
  String? _syncError;

  /// Set when the password typed as the current one is wrong (#437).
  String? _currentPasswordError;
  SyncAccountService get _syncAccounts =>
      widget.syncAccountService ?? SyncAccountService();
  String? get _newAccountPasswordError =>
      SyncPasswordPolicy.validateLocally(_syncPasswordController.text);
  String? get _changedPasswordError =>
      SyncPasswordPolicy.validateLocally(_newSyncPasswordController.text);
  bool get _canCreateAccount =>
      _newAccountPasswordError == null &&
      _syncPasswordController.text == _syncConfirmPasswordController.text;

  /// Whether the signed-out form asks for a new password, with its
  /// confirmation and rules: creating an account, or recovering one.
  bool get _choosingNewPassword =>
      (_creatingSyncAccount && !_awaitingSyncConfirmation) ||
      _recoveringSyncAccount;
  bool get _canRecoverAccount =>
      _canCreateAccount && _syncRecoveryCodeController.text.trim().isNotEmpty;
  bool get _hasConfirmationCode =>
      _syncConfirmationCodeController.text.length == 8;
  bool get _canChangePassword =>
      _currentSyncPasswordController.text.isNotEmpty &&
      _changedPasswordError == null &&
      _newSyncPasswordController.text == _newSyncConfirmPasswordController.text;

  Widget _passwordVisibilityButton(bool obscureText, VoidCallback onPressed) =>
      IconButton(
        tooltip: obscureText ? 'Show password' : 'Hide password',
        icon: Icon(obscureText ? Icons.visibility : Icons.visibility_off),
        onPressed: onPressed,
      );

  @override
  void initState() {
    super.initState();
    final provider = _provider = context.read<AppProvider>();
    _apiKeyController = TextEditingController(text: provider.deepSeekApiKey);
    _aiInstructionsController = TextEditingController(
      text: provider.aiInstructions,
    );
    _openedApiKey = _apiKeyController.text;
    _openedRememberApiKey = _rememberApiKey = provider.apiKeyRemembered;
    _openedAiInstructions = _aiInstructionsController.text;
    _maxReviewsController = TextEditingController();
    _maxNewCardsController = TextEditingController();
    _showLanguage(provider.activeLanguage);
    provider.addListener(_followLanguage);
    // For About; null where it can't be read.
    unawaited(
      UpdateCheck.currentVersion().then((_) {
        if (mounted) setState(() {});
      }),
    );
    // Settings shows the update at the top, so the gear loses its dot.
    unawaited(provider.markUpdateSeen());
    if (widget.showBackup) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final backup = _backupKey.currentContext;
        if (backup != null && backup.mounted) {
          Scrollable.ensureVisible(backup, alignment: 0.1);
        }
      });
    }
  }

  /// Shows the limits and AI instructions of the language picked at the top
  /// right, when it changes.
  void _followLanguage() {
    final language = _provider.activeLanguage;
    if (language != _limitsLanguage && mounted) {
      setState(() => _showLanguage(language));
    }
  }

  /// The limits of [language] as saved. With no limit, the field keeps the
  /// default size, ready for when the box is unticked.
  _Limits _savedLimitsOf(String? language) {
    final maxReviews = _provider.maxReviews24hOf(language);
    final maxNewCards = _provider.maxNewCards24hOf(language);
    return (
      noReviewLimit: maxReviews == null,
      reviews: '${maxReviews ?? StorageService.defaultMaxReviews24h}',
      noNewCardLimit: maxNewCards == null,
      newCards: '${maxNewCards ?? StorageService.defaultMaxNewCards24h}',
    );
  }

  _Limits get _shownLimits => (
    noReviewLimit: _noReviewLimit,
    reviews: _maxReviewsController.text,
    noNewCardLimit: _noNewCardLimit,
    newCards: _maxNewCardsController.text,
  );

  /// Puts the limits and AI instructions of [language] in the fields: its
  /// unsaved edits, else what is saved. Those of the language shown before
  /// are kept for Save.
  void _showLanguage(String? language) {
    final previous = _limitsLanguage;
    if (_openedLimits.containsKey(previous)) {
      _limitDrafts[previous] = _shownLimits;
    }
    if ((previous, _languageAiInstructionsController) case (
      final previous?,
      final controller?,
    )) {
      _languageAiDrafts[AiQuestionSuggestions.learnerKey(previous)] = (
        language: previous,
        text: controller.text,
      );
    }

    _limitsLanguage = language;
    _maxReviewsError = null;
    _maxNewCardsError = null;
    final opened = _openedLimits.putIfAbsent(
      language,
      () => _savedLimitsOf(language),
    );
    final limits = _limitDrafts.remove(language) ?? opened;
    _noReviewLimit = limits.noReviewLimit;
    _maxReviewsController.text = limits.reviews;
    _noNewCardLimit = limits.noNewCardLimit;
    _maxNewCardsController.text = limits.newCards;

    if (language == null) return;
    final aiKey = AiQuestionSuggestions.learnerKey(language);
    final openedAi = _openedLanguageAi.putIfAbsent(
      aiKey,
      () => _provider.languageAiInstructions(language),
    );
    final text = _languageAiDrafts.remove(aiKey)?.text ?? openedAi;
    (_languageAiInstructionsController ??= TextEditingController()).text = text;
  }

  /// The limits Save would store, by language: those shown and those kept
  /// from languages shown before.
  Map<String?, _Limits> get _allLimits => {
    ..._limitDrafts,
    _limitsLanguage: _shownLimits,
  };

  /// The AI instructions Save would store, by
  /// [AiQuestionSuggestions.learnerKey].
  Map<String, ({String language, String text})> get _allLanguageAi => {
    ..._languageAiDrafts,
    if ((_limitsLanguage, _languageAiInstructionsController) case (
      final language?,
      final controller?,
    ))
      AiQuestionSuggestions.learnerKey(language): (
        language: language,
        text: controller.text,
      ),
  };

  /// Whether going back would lose edits to the limits or AI fields, of any
  /// language. A field changed and put back as it was is not an edit.
  bool get _hasUnsavedChanges =>
      _apiKeyController.text != _openedApiKey ||
      _rememberApiKey != _openedRememberApiKey ||
      _aiInstructionsController.text != _openedAiInstructions ||
      _allLimits.entries.any(
        (entry) => entry.value.saved != _openedLimits[entry.key]!.saved,
      ) ||
      _allLanguageAi.entries.any(
        (entry) => entry.value.text != _openedLanguageAi[entry.key],
      );

  /// Leaves Settings, after asking to discard unsaved limits or AI fields.
  Future<void> _leave() async {
    if (_saving) return;
    if (_hasUnsavedChanges) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Discard changes?'),
          content: const Text(
            'Your changes to the limits and AI settings have not been saved.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep editing'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Discard'),
            ),
          ],
        ),
      );
      if (discard != true || !mounted) return;
    }
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _provider.removeListener(_followLanguage);
    _apiKeyController.dispose();
    _aiInstructionsController.dispose();
    _languageAiInstructionsController?.dispose();
    _maxReviewsController.dispose();
    _maxNewCardsController.dispose();
    _syncEmailController.dispose();
    _syncPasswordController.dispose();
    _syncConfirmPasswordController.dispose();
    _syncConfirmationCodeController.dispose();
    _syncRecoveryCodeController.dispose();
    _currentSyncPasswordController.dispose();
    _newSyncPasswordController.dispose();
    _newSyncConfirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    const limitError = 'Enter a whole number: 0 or more.';
    final shown = _shownLimits;
    if (shown.reviewsInvalid || shown.newCardsInvalid) {
      setState(() {
        _maxReviewsError = shown.reviewsInvalid ? limitError : null;
        _maxNewCardsError = shown.newCardsInvalid ? limitError : null;
      });
      return;
    }
    // Limits left wrong in a language no longer shown.
    final invalid = [
      for (final MapEntry(key: language, value: limits) in _limitDrafts.entries)
        if (limits.reviewsInvalid || limits.newCardsInvalid)
          language == null ? 'the default' : LanguageSelector.nameOf(language),
    ];
    if (invalid.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Limits for ${invalid.join(', ')}: $limitError'),
        ),
      );
      return;
    }
    setState(() {
      _maxReviewsError = null;
      _maxNewCardsError = null;
      _saving = true;
    });
    try {
      final provider = context.read<AppProvider>();
      // The limits shown, as before, and those edited in other languages.
      for (final MapEntry(key: language, value: limits) in _allLimits.entries) {
        if (language != _limitsLanguage &&
            limits.saved == _openedLimits[language]!.saved) {
          continue;
        }
        await provider.setMaxReviews24h(limits.maxReviews, language: language);
        await provider.setMaxNewCards24h(
          limits.maxNewCards,
          language: language,
        );
      }
      await provider.setDeepSeekApiKey(
        _apiKeyController.text,
        remember: _rememberApiKey,
      );
      await provider.setAiInstructions(_aiInstructionsController.text);
      for (final instructions in _allLanguageAi.values) {
        await provider.setLanguageAiInstructions(
          instructions.language,
          instructions.text,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save settings: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// The row under one of the 24-hour limits' fields: compact chips that
  /// fill in a common size on the left, and a *No limit* checkbox on the
  /// right. While it is ticked, the field is disabled and not read; a chip
  /// unticks it.
  Widget _limitRow({
    required Key noLimitKey,
    required List<int> presets,
    required bool noLimit,
    required ValueChanged<bool> onNoLimit,
    required ValueChanged<int> onPreset,
  }) {
    final enabled = !_saving;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final value in presets)
                  ActionChip(
                    label: Text('$value'),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onPressed: enabled ? () => onPreset(value) : null,
                  ),
              ],
            ),
          ),
          InkWell(
            key: noLimitKey,
            borderRadius: BorderRadius.circular(8),
            onTap: enabled ? () => onNoLimit(!noLimit) : null,
            child: Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Checkbox(
                    value: noLimit,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onChanged: enabled
                        ? (value) => onNoLimit(value ?? false)
                        : null,
                  ),
                  const Text('No limit'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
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

  Future<void> _signIn() async {
    final SyncPairing pairing;
    try {
      pairing = SyncPairing(
        email: _syncEmailController.text,
        password: _syncPasswordController.text,
      );
    } on FormatException catch (error) {
      setState(() => _syncError = error.message);
      return;
    }
    setState(() {
      _syncError = null;
      _saving = true;
    });
    try {
      await _syncAccounts.validateCredentials(pairing);
    } catch (error) {
      if (!mounted) return;
      if (error is SyncException && error.statusCode == 403) {
        setState(() {
          _creatingSyncAccount = true;
          _awaitingSyncConfirmation = true;
          _syncError =
              'This account still needs email confirmation. Enter the code '
              'from your email, then tap Confirm email.';
        });
      } else {
        setState(() => _syncError = describeSyncError(error));
      }
      return;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    await _saveSyncPairing(pairing);
  }

  Future<void> _createSyncAccount() async {
    final SyncPairing pairing;
    try {
      pairing = SyncPairing(
        email: _syncEmailController.text,
        password: _syncPasswordController.text,
      );
    } on FormatException catch (error) {
      setState(() => _syncError = error.message);
      return;
    }
    if (_syncPasswordController.text != _syncConfirmPasswordController.text) {
      setState(() => _syncError = 'Passwords do not match.');
      return;
    }
    setState(() {
      _syncError = null;
      _saving = true;
    });
    try {
      await _syncAccounts.createAccount(pairing);
      if (mounted) {
        TextInput.finishAutofillContext(shouldSave: false);
        setState(() => _awaitingSyncConfirmation = true);
      }
    } catch (error) {
      if (mounted) setState(() => _syncError = describeSyncError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmSyncAccount() async {
    final SyncPairing pairing;
    try {
      pairing = SyncPairing(
        email: _syncEmailController.text,
        password: _syncPasswordController.text,
      );
    } on FormatException catch (error) {
      setState(() => _syncError = error.message);
      return;
    }
    // Taken before the awaits: checking the code takes a while, and the
    // account is confirmed on the server even if Settings is closed in the
    // meantime (for example while reading the email in another app). The
    // sign-in has to be saved either way, or the code is used up and this
    // device is left signed out.
    final provider = context.read<AppProvider>();
    setState(() {
      _syncError = null;
      _saving = true;
    });
    try {
      try {
        await _syncAccounts.confirmAccount(
          pairing,
          _syncConfirmationCodeController.text,
        );
      } on SyncException catch (error) {
        if (error.statusCode != 400) rethrow;
        // A refused code can mean the account was confirmed a moment ago and
        // this device missed the answer. If the credentials work, sign in.
        try {
          await _syncAccounts.validateCredentials(pairing);
        } on SyncException {
          throw error; // still not confirmed: report the code
        }
      }
      // A new account gets a recovery code. It is made before the sign-in is
      // saved, while the keys derived for the signup are still at hand, and
      // only while Settings is open to show it. Not getting one does not
      // stop the sign-in: Settings can make one later.
      String? recoveryCode;
      var recoveryFailed = false;
      if (mounted) {
        try {
          recoveryCode = await _syncAccounts.createRecoveryCode(pairing);
        } catch (_) {
          // Deliberately not shown in detail: the error never holds the code,
          // but the person only needs to know to try again from Settings.
          recoveryFailed = true;
        }
      }
      await provider.setSyncPairing(pairing);
      if (mounted) {
        TextInput.finishAutofillContext();
        _syncEmailController.clear();
        _syncPasswordController.clear();
        _syncConfirmPasswordController.clear();
        _syncConfirmationCodeController.clear();
        setState(() {
          _creatingSyncAccount = false;
          _awaitingSyncConfirmation = false;
          _saving = false;
          if (recoveryFailed) {
            _syncError =
                'Signed in, but a recovery code could not be created. Choose '
                'Recovery code to try again.';
          }
        });
        if (recoveryCode != null) await showRecoveryCode(context, recoveryCode);
      }
    } catch (error) {
      if (mounted) setState(() => _syncError = describeSyncError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Recovers the account with its recovery code and a new password, signs
  /// this device in, and shows a new recovery code: the old one is used up.
  Future<void> _recoverSyncAccount() async {
    final SyncPairing pairing;
    try {
      pairing = SyncPairing(
        email: _syncEmailController.text,
        password: _syncPasswordController.text,
      );
    } on FormatException catch (error) {
      setState(() => _syncError = error.message);
      return;
    }
    if (_syncPasswordController.text != _syncConfirmPasswordController.text) {
      setState(() => _syncError = 'Passwords do not match.');
      return;
    }
    // Taken before the awaits: once the server has taken the new password,
    // the sign-in has to be saved even if Settings was closed meanwhile.
    final provider = context.read<AppProvider>();
    setState(() {
      _syncError = null;
      _saving = true;
    });
    try {
      final recovered = await _syncAccounts.recoverAccount(
        pairing,
        _syncRecoveryCodeController.text,
      );
      // The old code is used up. Make the new one while the keys derived for
      // the new password are still at hand, as at signup.
      String? recoveryCode;
      var recoveryFailed = false;
      if (mounted) {
        try {
          recoveryCode = await _syncAccounts.createRecoveryCode(recovered);
        } catch (_) {
          recoveryFailed = true;
        }
      }
      await provider.setSyncPairing(recovered);
      if (mounted) {
        TextInput.finishAutofillContext();
        _syncEmailController.clear();
        _syncPasswordController.clear();
        _syncConfirmPasswordController.clear();
        _syncRecoveryCodeController.clear();
        setState(() {
          _recoveringSyncAccount = false;
          _saving = false;
          if (recoveryFailed) {
            _syncError =
                'Account recovered and signed in. The old recovery code has '
                'been used, and a new one could not be created. Choose '
                'Recovery code to create one.';
          }
        });
        if (recoveryCode != null) {
          await showRecoveryCode(
            context,
            recoveryCode,
            reason:
                'Your account is recovered and this device is signed in with '
                'the new password. The old recovery code has been used and '
                'no longer works, so here is a new one.',
          );
        }
      }
    } catch (error) {
      if (mounted) setState(() => _syncError = describeSyncError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deleteUnconfirmedAccount() async {
    final pairing = SyncPairing(
      email: _syncEmailController.text,
      password: _syncPasswordController.text,
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete unconfirmed account?'),
        content: const Text(
          'This permanently deletes the pending account and its confirmation '
          'code. You can create a new account later.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _syncError = null;
      _saving = true;
    });
    try {
      await _syncAccounts.deleteAccount(pairing);
      if (!mounted) return;
      _syncEmailController.clear();
      _syncPasswordController.clear();
      _syncConfirmPasswordController.clear();
      _syncConfirmationCodeController.clear();
      setState(() {
        _creatingSyncAccount = false;
        _awaitingSyncConfirmation = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unconfirmed account deleted.')),
      );
    } catch (error) {
      if (mounted) setState(() => _syncError = describeSyncError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _changeSyncPassword(SyncPairing current) async {
    final newPassword = _newSyncPasswordController.text;
    if (newPassword != _newSyncConfirmPasswordController.text) {
      setState(() => _syncError = 'Passwords do not match.');
      return;
    }
    setState(() {
      _syncError = null;
      _currentPasswordError = null;
      _saving = true;
    });
    try {
      final updated = await _syncAccounts.changePassword(
        current,
        newPassword,
        currentPassword: _currentSyncPasswordController.text,
      );
      if (!mounted) return;
      await context.read<AppProvider>().setSyncPairing(updated);
      if (mounted) {
        _currentSyncPasswordController.clear();
        _newSyncPasswordController.clear();
        _newSyncConfirmPasswordController.clear();
        setState(() => _changingSyncPassword = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Sync password changed. Other devices signed in to this '
              'account need to sign in again with the new password.',
            ),
          ),
        );
      }
    } on WrongCurrentPasswordException catch (error) {
      if (mounted) setState(() => _currentPasswordError = '$error');
    } catch (error) {
      if (mounted) {
        setState(() => _syncError = describeSyncError(error, signedIn: true));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _signInWithCopiedLink() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final SyncPairing pairing;
    try {
      final text = data?.text ?? '';
      // Only one-time pairing links. A link that carried the password itself
      // is not accepted: nothing creates one, and it would skip the server.
      if (Uri.tryParse(text.trim())?.host != 'pair') {
        throw const FormatException('Not a LinguaSRS pairing link.');
      }
      pairing = await _syncAccounts.redeemPairingLink(text);
    } on FormatException catch (error) {
      setState(() => _syncError = error.message);
      return;
    } catch (error) {
      setState(() => _syncError = describeSyncError(error));
      return;
    }
    if (!mounted || !await confirmPairing(context, pairing)) return;
    await _saveSyncPairing(pairing);
  }

  /// Asks the server whether it still accepts this device's sign-in. Nothing
  /// else contacts it until sync exists, so this is how a device that was
  /// signed in elsewhere finds out that the account is gone.
  /// When a sync finished, in local time: just the time today, else the date
  /// and time.
  static String _syncTime(DateTime time) {
    final local = time.toLocal();
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final clock = '${two(local.hour)}:${two(local.minute)}';
    if (local.year == now.year &&
        local.month == now.month &&
        local.day == now.day) {
      return 'at $clock';
    }
    return 'on ${local.year}-${two(local.month)}-${two(local.day)} at $clock';
  }

  Future<void> _checkSignIn(SyncPairing pairing) async {
    setState(() {
      _syncError = null;
      _saving = true;
    });
    try {
      await _syncAccounts.validateCredentials(pairing);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The server accepts this sign-in.')),
      );
    } catch (error) {
      if (mounted) {
        setState(() => _syncError = describeSyncError(error, signedIn: true));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveSyncPairing(SyncPairing? pairing) async {
    final provider = context.read<AppProvider>();
    setState(() {
      _syncError = null;
      _saving = true;
    });
    try {
      await provider.setSyncPairing(pairing);
      if (mounted) {
        _syncEmailController.clear();
        _syncPasswordController.clear();
        _syncConfirmPasswordController.clear();
        _syncConfirmationCodeController.clear();
        _syncRecoveryCodeController.clear();
        _currentSyncPasswordController.clear();
        _newSyncPasswordController.clear();
        _newSyncConfirmPasswordController.clear();
        _creatingSyncAccount = false;
        _awaitingSyncConfirmation = false;
        _recoveringSyncAccount = false;
        _changingSyncPassword = false;
        _syncError = null;
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save sync sign-in: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Copies [text] and says so with [message], in the messenger of
  /// [context]: a dialog opened from Settings passes its own context, so the
  /// message shows on top of that dialog.
  Future<void> _copyToClipboard(
    BuildContext context,
    String text,
    String message,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: text));
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out of sync?'),
        content: const Text(
          'Your lessons and progress stay on this device. You need your email '
          'and password to sign in again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _saveSyncPairing(null);
  }

  Future<void> _showPairingInvite(SyncPairing pairing) async {
    setState(() {
      _syncError = null;
      _saving = true;
    });
    try {
      final link = await _syncAccounts.createPairingLink(pairing);
      if (!mounted) return;
      setState(() => _saving = false);
      await showDialog<void>(
        context: context,
        builder: (context) => DialogMessenger(
          child: Builder(
            builder: (context) => AlertDialog(
              title: const Text('Pair another device'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: 240,
                    child: QrImageView(
                      data: link,
                      size: 240,
                      backgroundColor: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Scan on mobile to open the app and sign in, or copy '
                    'the one-time link and choose “Use copied link” on '
                    'desktop. It expires in 10 minutes and grants access to '
                    'this account. Only share it with a device you control.',
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
                FilledButton.icon(
                  onPressed: () => _copyToClipboard(
                    context,
                    link,
                    'One-time pairing link copied. It expires in 10 minutes.',
                  ),
                  icon: const Icon(Icons.copy),
                  label: const Text('Copy one-time link'),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        setState(() => _syncError = describeSyncError(error, signedIn: true));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _createRecoveryCode(SyncPairing pairing) async {
    if (!await confirmNewRecoveryCode(context) || !mounted) return;
    setState(() {
      _syncError = null;
      _saving = true;
    });
    try {
      final code = await _syncAccounts.createRecoveryCode(pairing);
      if (!mounted) return;
      setState(() => _saving = false);
      await showRecoveryCode(context, code);
    } catch (error) {
      if (mounted) {
        setState(() => _syncError = describeSyncError(error, signedIn: true));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deleteSyncAccount(SyncPairing pairing) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete sync account?'),
        content: const Text(
          'This permanently deletes the account and all synced data from the '
          'server. Local lessons and study progress on this device are not '
          'deleted. Other devices signed in to this account stay signed in '
          'until they next use the server, and then their sign-in is '
          'rejected; their lessons stay too. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _syncError = null;
      _saving = true;
    });
    try {
      await _syncAccounts.deleteAccount(pairing);
      if (mounted) await context.read<AppProvider>().setSyncPairing(null);
    } catch (error) {
      if (mounted) {
        setState(() => _syncError = describeSyncError(error, signedIn: true));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _generateAccountPassphrase() async {
    setState(() {
      _saving = true;
      _syncError = null;
    });
    try {
      final password = await _syncAccounts.generatePassphrase();
      if (!mounted) return;
      setState(() {
        _syncPasswordController.text = password;
        _syncConfirmPasswordController.text = password;
      });
    } catch (error) {
      if (mounted) setState(() => _syncError = describeSyncError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _generateNewPassphrase() async {
    setState(() {
      _saving = true;
      _syncError = null;
    });
    try {
      final password = await _syncAccounts.generatePassphrase();
      if (!mounted) return;
      setState(() {
        _newSyncPasswordController.text = password;
        _newSyncConfirmPasswordController.text = password;
      });
    } catch (error) {
      if (mounted) setState(() => _syncError = describeSyncError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _cleanUpStorage() async {
    final removed = await showStorageCleanupDialog(context);
    if (removed != null && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(removed)));
    }
  }

  Future<void> _backupData() async {
    setState(() => _saving = true);
    try {
      final startedAt = BackupSchedule.now();
      final backup = await BackupService.createBackup();
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Save LinguaSRS backup',
        fileName: 'lingua_srs_backup.json',
        bytes: Uint8List.fromList(utf8.encode(backup)),
      );
      // A browser downloads the file without saying whether it was kept.
      if (saved != null || kIsWeb) {
        await _provider.noteBackupSaved(startedAt);
      }
      if (saved != null && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Backup saved.')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not create backup: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Saves the review log as JSON Lines, one review per line (#339).
  Future<void> _exportReviewLog() async {
    final entries = context.read<AppProvider>().reviewLog;
    final messenger = ScaffoldMessenger.of(context);
    if (entries.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('No reviews logged yet.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      // The file as it is: one review per line, in the order recorded.
      final jsonl = await StorageService.reviewLogJsonl();
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Save review log',
        fileName: ReviewLog.exportFileName,
        bytes: Uint8List.fromList(utf8.encode(jsonl)),
      );
      if (saved != null) {
        messenger.showSnackBar(
          SnackBar(content: Text('Saved ${entries.length} reviews.')),
        );
      }
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not export the review log: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Saves the question-offer log as JSON Lines, one turn of an AI chat per
  /// line (#340).
  Future<void> _exportQuestionLog() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      final entries = await StorageService.loadQuestionLog();
      if (entries.isEmpty) {
        messenger.showSnackBar(
          const SnackBar(content: Text('No AI questions logged yet.')),
        );
        return;
      }
      final jsonl = await StorageService.questionLogJsonl();
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Save question log',
        fileName: QuestionLog.exportFileName,
        bytes: Uint8List.fromList(utf8.encode(jsonl)),
      );
      if (saved != null) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Saved ${entries.length} '
              '${entries.length == 1 ? 'turn' : 'turns'} of AI chats.',
            ),
          ),
        );
      }
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not export the question log: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Saves the performance log as JSON Lines (#367).
  Future<void> _exportPerfLog() async {
    final log = PerfLog.current;
    if (log == null) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      final lines = await log.read();
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Save performance log',
        fileName: PerfLog.exportFileName,
        bytes: Uint8List.fromList(utf8.encode(lines)),
      );
      if (saved != null) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Saved the performance log.')),
        );
      }
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not export the performance log: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// When the last backup was saved, automatic backups and the reminder
  /// (#356).
  Widget _backupScheduleSettings(AppProvider provider) {
    final theme = Theme.of(context);
    final schedule = provider.backupSchedule;
    final last = schedule.lastBackupAt;
    final folder = schedule.autoFolder;
    final problem = schedule.autoProblem;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(
          last == null
              ? 'No backup saved on this device yet.'
              : 'Last backup: ${backupAgeText(last, BackupSchedule.now())}.',
          key: const ValueKey('last-backup'),
        ),
        if (provider.canAutoBackup) ...[
          const SizedBox(height: 16),
          Text('Automatic backup', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(
            folder == null
                ? 'Save a backup to a folder of your choice each day you '
                      'study or edit, when the app goes to the background. '
                      'The newest ${BackupScheduleState.autoKeep} are kept.'
                : 'On: a backup is saved to ${schedule.autoFolderName ?? folder} '
                      'each day you study or edit. The newest '
                      '${BackupScheduleState.autoKeep} are kept.',
          ),
          if (folder != null && problem != null) ...[
            const SizedBox(height: 4),
            Text(
              'The last automatic backup failed: $problem',
              key: const ValueKey('auto-backup-problem'),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _saving ? null : _chooseAutoBackupFolder,
                icon: const Icon(Icons.folder_open),
                label: Text(folder == null ? 'Choose folder' : 'Change folder'),
              ),
              if (folder != null)
                OutlinedButton(
                  onPressed: _saving ? null : provider.stopAutoBackup,
                  child: const Text('Turn off'),
                ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        SwitchListTile(
          key: const ValueKey('backup-reminder-switch'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Remind me to back up'),
          subtitle: Text(
            'On the lesson list, when the last backup is '
            '${BackupScheduleState.overdueAfter.inDays} days old and you '
            'studied or edited since.',
          ),
          value: schedule.reminderOn,
          onChanged: provider.setBackupReminderOn,
        ),
      ],
    );
  }

  Future<void> _chooseAutoBackupFolder() async {
    setState(() => _saving = true);
    try {
      final chosen = await _provider.chooseAutoBackupFolder();
      if (!chosen || !mounted) return;
      final problem = _provider.backupSchedule.autoProblem;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            problem == null
                ? 'Backup saved. Automatic backup is on.'
                : 'Could not save a backup there: $problem',
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not choose the folder: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _restoreData() async {
    final provider = context.read<AppProvider>();
    setState(() => _saving = true);
    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: 'Select LinguaSRS backup',
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (files.isEmpty || !mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Restore backup?'),
          content: Text(
            WebDemo.enabled
                ? 'This replaces the lessons and study progress in this '
                      'browser. Your DeepSeek API key is not changed.'
                : 'This replaces the app data on this device. Your DeepSeek API key and sync sign-in will remain on this device.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Restore'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;

      final bytes = await files.single.readAsBytes();
      await BackupService.restoreBackup(utf8.decode(bytes));
      await provider.init();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Backup restored.')));
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not restore backup: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<AppProvider>();
    final syncPairing = provider.syncPairing;
    // Back goes through [_leave], which asks before discarding changes.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Settings'),
          actions: [
            // The switch, then Save at the far right, as the lessons
            // screen has the switch, then its ⋮ and ⚙ buttons.
            const LanguageSelector(),
            TextButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: const Text('Save'),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (provider.availableUpdate case final update?) ...[
                    _UpdateAvailableCard(update: update),
                    const SizedBox(height: 16),
                  ],
                  if (widget.onToggleTheme != null)
                    Row(
                      children: [
                        const Expanded(child: Text('Theme')),
                        IconSwitch(
                          leading: Icons.light_mode,
                          trailing: Icons.dark_mode,
                          value: _darkMode,
                          onChanged: (_) {
                            widget.onToggleTheme!();
                            setState(() => _darkMode = !_darkMode);
                          },
                        ),
                      ],
                    ),
                  Row(
                    children: [
                      const Expanded(child: Text('Autoplay audio')),
                      IconSwitch(
                        leading: Icons.volume_off,
                        trailing: Icons.volume_up,
                        value: provider.autoplayAudio,
                        onChanged: (_) => provider.toggleAutoplay(),
                      ),
                    ],
                  ),
                  const Divider(),
                  const SizedBox(height: 8),
                  // The language's own settings: its limits, and a note on
                  // where its AI instructions are. Named when there is a
                  // choice.
                  if (provider.languages.length > 1 &&
                      _limitsLanguage != null) ...[
                    Text(
                      LanguageSelector.nameOf(_limitsLanguage!),
                      key: const ValueKey('limits-language'),
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Each language has its own limits and AI instructions. '
                      'Pick another language in the app bar to set its own.',
                    ),
                    const SizedBox(height: 16),
                  ],
                  Text('Reviews', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  const Text(
                    'Maximum number of due cards you can review in any rolling 24-hour window. At 0, only the short repeats of cards you got wrong come up.',
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _maxReviewsController,
                    enabled: !_noReviewLimit,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Max reviews per 24 hours',
                      border: const OutlineInputBorder(),
                      suffixText: 'cards',
                      errorText: _maxReviewsError,
                    ),
                  ),
                  _limitRow(
                    noLimitKey: const ValueKey('no-review-limit'),
                    presets: const [50, 100, 200],
                    noLimit: _noReviewLimit,
                    onNoLimit: (value) => setState(() {
                      _noReviewLimit = value;
                      _maxReviewsError = null;
                    }),
                    onPreset: (value) => setState(() {
                      _noReviewLimit = false;
                      _maxReviewsController.text = '$value';
                      _maxReviewsError = null;
                    }),
                  ),
                  const SizedBox(height: 16),
                  Text('New cards', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  const Text(
                    'Maximum number of never-seen cards you can start in any rolling 24-hour window. They are studied after your due reviews and do not use up the review limit. At 0, no new cards start, and Learn New Words is not offered.',
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _maxNewCardsController,
                    enabled: !_noNewCardLimit,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Max new cards per 24 hours',
                      border: const OutlineInputBorder(),
                      suffixText: 'cards',
                      errorText: _maxNewCardsError,
                    ),
                  ),
                  _limitRow(
                    noLimitKey: const ValueKey('no-new-card-limit'),
                    presets: const [0, 5, 10],
                    noLimit: _noNewCardLimit,
                    onNoLimit: (value) => setState(() {
                      _noNewCardLimit = value;
                      _maxNewCardsError = null;
                    }),
                    onPreset: (value) => setState(() {
                      _noNewCardLimit = false;
                      _maxNewCardsController.text = '$value';
                      _maxNewCardsError = null;
                    }),
                  ),
                  // Its AI instructions stay with the other AI settings,
                  // where AI features are turned on and off.
                  if (provider.showAi &&
                      _languageAiInstructionsController != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      '$_languageAiName AI instructions are below, under AI '
                      'features.',
                      key: const ValueKey('language-ai-note'),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 8),
                  const Divider(),
                  const SizedBox(height: 8),
                  Text(
                    'Backup and restore',
                    key: _backupKey,
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    WebDemo.enabled
                        ? 'Save your lessons and study progress to a file, or '
                              'restore them in this browser. The DeepSeek API '
                              'key is not included.'
                        : 'Save your lessons and study progress to a file, or restore them on this device. The DeepSeek API key and sync password are not included.',
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _saving ? null : _backupData,
                        icon: const Icon(Icons.download),
                        label: const Text('Back up'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _saving ? null : _restoreData,
                        icon: const Icon(Icons.upload),
                        label: const Text('Restore'),
                      ),
                      // Debug builds and REVIEW_LOG builds (#339, #361); the log is
                      // in backups too.
                      if (ReviewLog.enabled)
                        OutlinedButton.icon(
                          onPressed: _saving ? null : _exportReviewLog,
                          icon: const Icon(Icons.query_stats),
                          label: const Text('Export review log'),
                        ),
                      // Debug builds and QUESTION_LOG builds (#340); the log
                      // is in backups too.
                      if (QuestionLog.enabled)
                        OutlinedButton.icon(
                          onPressed: _saving ? null : _exportQuestionLog,
                          icon: const Icon(Icons.quiz_outlined),
                          label: const Text('Export question log'),
                        ),
                      // PERF_LOG profile and release builds (#367); kept on the
                      // device only, not in backups.
                      if (PerfLog.enabled)
                        OutlinedButton.icon(
                          onPressed: _saving ? null : _exportPerfLog,
                          icon: const Icon(Icons.speed),
                          label: const Text('Export performance log'),
                        ),
                    ],
                  ),
                  Consumer<AppProvider>(
                    builder: (context, provider, _) =>
                        _backupScheduleSettings(provider),
                  ),
                  const SizedBox(height: 16),
                  Text('Storage', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  const Text(
                    'Deleting a lesson or word also removes the sentences only '
                    'it used, and keeps its AI chats, unless you choose '
                    'otherwise. Remove the ones left behind here.',
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _saving ? null : _cleanUpStorage,
                    icon: const Icon(Icons.cleaning_services_outlined),
                    label: const Text('Clean up…'),
                  ),
                  const SizedBox(height: 24),
                  if (WebDemo.enabled) ...[
                    Text('Web version', style: theme.textTheme.titleSmall),
                    const SizedBox(height: 8),
                    const Text(WebDemo.settingsNote),
                    const SizedBox(height: 8),
                    const Text(WebDemo.visitsNote),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: WebDemo.openApp,
                          icon: const Icon(Icons.open_in_new),
                          label: const Text(WebDemo.appLinkLabel),
                        ),
                        OutlinedButton.icon(
                          onPressed: WebDemo.openRepo,
                          icon: const Icon(Icons.code),
                          label: const Text(WebDemo.repoLinkLabel),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                  ],
                  if (!WebDemo.enabled &&
                      (SyncPairing.defaultEndpoint != null ||
                          syncPairing != null)) ...[
                    Text('Sync', style: theme.textTheme.titleSmall),
                    const SizedBox(height: 8),
                    if (syncPairing == null)
                      AutofillGroup(
                        onDisposeAction: AutofillContextAction.cancel,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _recoveringSyncAccount
                                  ? 'Forgot your password? Enter your email, the '
                                        'recovery code you saved, and a new '
                                        'password. Your other devices will need '
                                        'the new password to sign in again.'
                                  : _creatingSyncAccount
                                  ? _awaitingSyncConfirmation
                                        ? 'Enter the confirmation code sent by '
                                              'email. If the address can be '
                                              'registered, the code will arrive '
                                              'shortly.'
                                        : 'Create an account with a strong '
                                              'passphrase. You must enter the '
                                              'emailed code and tap Confirm email '
                                              'before you can use it.'
                                  : 'Sign in with your email and password, or use '
                                        'a one-time pairing link from another '
                                        'device.',
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _syncEmailController,
                              enabled: !_awaitingSyncConfirmation,
                              keyboardType: TextInputType.emailAddress,
                              autocorrect: false,
                              enableSuggestions: false,
                              autofillHints: const [AutofillHints.email],
                              decoration: const InputDecoration(
                                labelText: 'Sync email',
                                border: OutlineInputBorder(),
                              ),
                            ),
                            if (_recoveringSyncAccount) ...[
                              const SizedBox(height: 12),
                              TextField(
                                controller: _syncRecoveryCodeController,
                                autocorrect: false,
                                enableSuggestions: false,
                                enableIMEPersonalizedLearning: false,
                                textCapitalization:
                                    TextCapitalization.characters,
                                onChanged: (_) =>
                                    setState(() => _syncError = null),
                                decoration: const InputDecoration(
                                  labelText: 'Recovery code',
                                  helperText:
                                      '32 letters and digits, such as '
                                      'XXXX-XXXX-…',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            TextField(
                              controller: _syncPasswordController,
                              enabled: !_awaitingSyncConfirmation,
                              obscureText: _obscureSyncPassword,
                              autocorrect: false,
                              enableSuggestions: false,
                              autofillHints: [
                                _creatingSyncAccount || _recoveringSyncAccount
                                    ? AutofillHints.newPassword
                                    : AutofillHints.password,
                              ],
                              onChanged: (_) =>
                                  setState(() => _syncError = null),
                              decoration: InputDecoration(
                                labelText:
                                    _creatingSyncAccount ||
                                        _recoveringSyncAccount
                                    ? 'New sync password'
                                    : 'Sync password',
                                border: const OutlineInputBorder(),
                                suffixIcon: _passwordVisibilityButton(
                                  _obscureSyncPassword,
                                  () => setState(
                                    () => _obscureSyncPassword =
                                        !_obscureSyncPassword,
                                  ),
                                ),
                              ),
                            ),
                            if (_choosingNewPassword) ...[
                              const SizedBox(height: 12),
                              TextField(
                                controller: _syncConfirmPasswordController,
                                obscureText: _obscureSyncConfirmPassword,
                                autocorrect: false,
                                enableSuggestions: false,
                                autofillHints: const [
                                  AutofillHints.newPassword,
                                ],
                                onChanged: (_) =>
                                    setState(() => _syncError = null),
                                decoration: InputDecoration(
                                  labelText: 'Confirm sync password',
                                  border: OutlineInputBorder(),
                                  suffixIcon: _passwordVisibilityButton(
                                    _obscureSyncConfirmPassword,
                                    () => setState(
                                      () => _obscureSyncConfirmPassword =
                                          !_obscureSyncConfirmPassword,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Use 15–64 characters. Avoid common or breached '
                                'passwords.',
                              ),
                              if (_syncPasswordController.text.isNotEmpty &&
                                  _newAccountPasswordError != null) ...[
                                const SizedBox(height: 6),
                                Text(
                                  _newAccountPasswordError!,
                                  style: TextStyle(
                                    color: theme.colorScheme.error,
                                  ),
                                ),
                              ],
                              if (_syncPasswordController.text.isNotEmpty &&
                                  _syncPasswordController.text !=
                                      _syncConfirmPasswordController.text) ...[
                                const SizedBox(height: 6),
                                Text(
                                  'Passwords do not match.',
                                  style: TextStyle(
                                    color: theme.colorScheme.error,
                                  ),
                                ),
                              ],
                              TextButton.icon(
                                onPressed: _saving
                                    ? null
                                    : _generateAccountPassphrase,
                                icon: const Icon(Icons.auto_awesome),
                                label: const Text('Generate passphrase'),
                              ),
                            ],
                            if (_creatingSyncAccount &&
                                _awaitingSyncConfirmation) ...[
                              const SizedBox(height: 12),
                              TextField(
                                controller: _syncConfirmationCodeController,
                                keyboardType: TextInputType.number,
                                textInputAction: TextInputAction.done,
                                autocorrect: false,
                                enableSuggestions: false,
                                autofillHints: const [
                                  AutofillHints.oneTimeCode,
                                ],
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(8),
                                ],
                                onChanged: (_) {
                                  setState(() {});
                                  if (_hasConfirmationCode && !_saving) {
                                    _confirmSyncAccount();
                                  }
                                },
                                onSubmitted: (_) {
                                  if (_hasConfirmationCode && !_saving) {
                                    _confirmSyncAccount();
                                  }
                                },
                                decoration: const InputDecoration(
                                  labelText: 'Email confirmation code',
                                  helperText: 'The 8-digit code from the email',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'You are signed in as soon as the 8-digit code is '
                                'entered. Saving the password in your password '
                                'manager does not confirm the account.',
                              ),
                            ],
                            if (_syncError != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                _syncError!,
                                style: TextStyle(
                                  color: theme.colorScheme.error,
                                ),
                              ),
                            ],
                            if (_creatingSyncAccount &&
                                _awaitingSyncConfirmation)
                              TextButton(
                                onPressed: _saving
                                    ? null
                                    : _deleteUnconfirmedAccount,
                                child: const Text('Delete unconfirmed account'),
                              ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              children: [
                                if (_recoveringSyncAccount)
                                  FilledButton(
                                    onPressed: _saving || !_canRecoverAccount
                                        ? null
                                        : _recoverSyncAccount,
                                    child: const Text('Recover account'),
                                  )
                                else if (_creatingSyncAccount)
                                  FilledButton(
                                    onPressed: _saving
                                        ? null
                                        : _awaitingSyncConfirmation
                                        ? (_hasConfirmationCode
                                              ? _confirmSyncAccount
                                              : null)
                                        : _canCreateAccount
                                        ? _createSyncAccount
                                        : null,
                                    child: Text(
                                      _awaitingSyncConfirmation
                                          ? 'Confirm email'
                                          : 'Create account',
                                    ),
                                  )
                                else ...[
                                  FilledButton(
                                    onPressed: _saving ? null : _signIn,
                                    child: const Text('Sign in'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _saving
                                        ? null
                                        : _signInWithCopiedLink,
                                    icon: const Icon(Icons.content_paste),
                                    label: const Text('Use copied link'),
                                  ),
                                ],
                              ],
                            ),
                            if (!_awaitingSyncConfirmation &&
                                !_recoveringSyncAccount)
                              TextButton(
                                onPressed: _saving
                                    ? null
                                    : () => setState(() {
                                        _creatingSyncAccount =
                                            !_creatingSyncAccount;
                                        _syncError = null;
                                        _syncPasswordController.clear();
                                        _syncConfirmPasswordController.clear();
                                      }),
                                child: Text(
                                  _creatingSyncAccount
                                      ? 'Already have an account? Sign in'
                                      : 'Create a sync account',
                                ),
                              ),
                            if (!_creatingSyncAccount)
                              TextButton(
                                onPressed: _saving
                                    ? null
                                    : () => setState(() {
                                        _recoveringSyncAccount =
                                            !_recoveringSyncAccount;
                                        _syncError = null;
                                        _syncPasswordController.clear();
                                        _syncConfirmPasswordController.clear();
                                        _syncRecoveryCodeController.clear();
                                      }),
                                child: Text(
                                  _recoveringSyncAccount
                                      ? 'Back to sign in'
                                      : 'Forgot password? Use recovery code',
                                ),
                              ),
                          ],
                        ),
                      )
                    else ...[
                      Text('Signed in as ${syncPairing.email}'),
                      if (syncPairing.endpoint != SyncPairing.defaultEndpoint)
                        Text(
                          'Server ${syncPairing.endpoint}',
                          style: theme.textTheme.bodySmall,
                        ),
                      const SizedBox(height: 4),
                      Text(
                        provider.isSyncing
                            ? 'Syncing…'
                            : provider.lastSyncedAt == null
                            ? 'Not synced yet on this device.'
                            : 'Last synced ${_syncTime(provider.lastSyncedAt!)}.',
                        style: theme.textTheme.bodySmall,
                      ),
                      if (provider.syncProblem != null)
                        Text(
                          provider.syncProblem!,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      if (_changingSyncPassword) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _currentSyncPasswordController,
                          obscureText: _obscureCurrentSyncPassword,
                          autocorrect: false,
                          enableSuggestions: false,
                          autofillHints: const [AutofillHints.password],
                          onChanged: (_) => setState(() {
                            _syncError = null;
                            _currentPasswordError = null;
                          }),
                          decoration: InputDecoration(
                            labelText: 'Current sync password',
                            border: const OutlineInputBorder(),
                            errorText: _currentPasswordError,
                            suffixIcon: _passwordVisibilityButton(
                              _obscureCurrentSyncPassword,
                              () => setState(
                                () => _obscureCurrentSyncPassword =
                                    !_obscureCurrentSyncPassword,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _newSyncPasswordController,
                          obscureText: _obscureNewSyncPassword,
                          autocorrect: false,
                          enableSuggestions: false,
                          autofillHints: const [AutofillHints.newPassword],
                          onChanged: (_) => setState(() => _syncError = null),
                          decoration: InputDecoration(
                            labelText: 'New sync password',
                            border: OutlineInputBorder(),
                            suffixIcon: _passwordVisibilityButton(
                              _obscureNewSyncPassword,
                              () => setState(
                                () => _obscureNewSyncPassword =
                                    !_obscureNewSyncPassword,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _newSyncConfirmPasswordController,
                          obscureText: _obscureNewSyncConfirmPassword,
                          autocorrect: false,
                          enableSuggestions: false,
                          autofillHints: const [AutofillHints.newPassword],
                          onChanged: (_) => setState(() => _syncError = null),
                          decoration: InputDecoration(
                            labelText: 'Confirm new sync password',
                            border: OutlineInputBorder(),
                            suffixIcon: _passwordVisibilityButton(
                              _obscureNewSyncConfirmPassword,
                              () => setState(
                                () => _obscureNewSyncConfirmPassword =
                                    !_obscureNewSyncConfirmPassword,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Use 15–64 characters and avoid common or breached '
                          'passwords. Your data is re-wrapped with the new '
                          'password; synced data is not re-encrypted.',
                        ),
                        if (_newSyncPasswordController.text.isNotEmpty &&
                            _changedPasswordError != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            _changedPasswordError!,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ],
                        if (_newSyncPasswordController.text.isNotEmpty &&
                            _newSyncPasswordController.text !=
                                _newSyncConfirmPasswordController.text) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Passwords do not match.',
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ],
                        TextButton.icon(
                          onPressed: _saving ? null : _generateNewPassphrase,
                          icon: const Icon(Icons.auto_awesome),
                          label: const Text('Generate passphrase'),
                        ),
                        if (_syncError != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _syncError!,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ],
                        Wrap(
                          spacing: 8,
                          children: [
                            FilledButton(
                              onPressed: _saving || !_canChangePassword
                                  ? null
                                  : () => _changeSyncPassword(syncPairing),
                              child: const Text('Save new password'),
                            ),
                            TextButton(
                              onPressed: _saving
                                  ? null
                                  : () => setState(() {
                                      _changingSyncPassword = false;
                                      _syncError = null;
                                      _currentPasswordError = null;
                                      _currentSyncPasswordController.clear();
                                      _newSyncPasswordController.clear();
                                      _newSyncConfirmPasswordController.clear();
                                    }),
                              child: const Text('Cancel'),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (_syncError != null && !_changingSyncPassword) ...[
                        Text(
                          _syncError!,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                        const SizedBox(height: 8),
                      ],
                      Wrap(
                        spacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: _saving || provider.isSyncing
                                ? null
                                : provider.syncNow,
                            icon: const Icon(Icons.sync),
                            label: const Text('Sync now'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _saving
                                ? null
                                : () => _checkSignIn(syncPairing),
                            icon: const Icon(Icons.verified_user_outlined),
                            label: const Text('Check sign-in'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _saving
                                ? null
                                : () => _showPairingInvite(syncPairing),
                            icon: const Icon(Icons.qr_code_2),
                            label: const Text('Pair another device'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _saving
                                ? null
                                : () => setState(() {
                                    _changingSyncPassword = true;
                                    _syncError = null;
                                  }),
                            icon: const Icon(Icons.password),
                            label: const Text('Change password'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _saving
                                ? null
                                : () => _createRecoveryCode(syncPairing),
                            icon: const Icon(Icons.key_outlined),
                            label: const Text('Recovery code'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _saving ? null : _signOut,
                            icon: const Icon(Icons.logout),
                            label: const Text('Sign out'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _saving
                                ? null
                                : () => _deleteSyncAccount(syncPairing),
                            icon: const Icon(Icons.delete_forever_outlined),
                            label: const Text('Delete account'),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 24),
                  ],
                  ..._aiSection(theme, provider),
                  const SizedBox(height: 24),
                  ..._aboutSection(theme, provider),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The name the language's AI instructions go by: Mandarin's regions share
  /// theirs, so it is *Mandarin Chinese* for each.
  String get _languageAiName => LanguageSelector.nameOf(
    AiQuestionSuggestions.learnerKey(_limitsLanguage!),
  );

  /// The installed version, with the commit and branch it was built from
  /// between releases (#567), the switch for the update check (#355), the
  /// documentation, the privacy policy and the dictionaries' credits.
  List<Widget> _aboutSection(ThemeData theme, AppProvider provider) => [
    Text('About', style: theme.textTheme.titleSmall),
    const SizedBox(height: 8),
    // Selectable, so the version, commit and branch can be copied into a
    // report.
    SelectableText(
      UpdateCheck.versionLabel(UpdateCheck.current),
      key: const ValueKey('app-version'),
    ),
    if (provider.updateCheckSupported)
      SwitchListTile(
        key: const ValueKey('update-check-switch'),
        contentPadding: EdgeInsets.zero,
        title: const Text('Check for new versions'),
        subtitle: const Text('Once a day, asks GitHub for the latest release.'),
        value: provider.updateCheckOn,
        onChanged: provider.setUpdateCheckOn,
      ),
    ListTile(
      key: const ValueKey('documentation'),
      contentPadding: EdgeInsets.zero,
      title: const Text('Documentation'),
      subtitle: const Text('How to use the app and write lessons.'),
      trailing: const Icon(Icons.open_in_new),
      onTap: () => DocsSite.open(DocsSite.home),
    ),
    ListTile(
      key: const ValueKey('your-language'),
      contentPadding: EdgeInsets.zero,
      title: const Text('Learning your language'),
      subtitle: const Text(
        'What the app does for it, and how to send feedback.',
      ),
      trailing: const Icon(Icons.open_in_new),
      onTap: () => DocsSite.open(DocsSite.yourLanguage),
    ),
    ListTile(
      key: const ValueKey('privacy-policy'),
      contentPadding: EdgeInsets.zero,
      title: const Text('Privacy policy'),
      subtitle: const Text('What the app stores, and what it sends.'),
      trailing: const Icon(Icons.open_in_new),
      onTap: () => DocsSite.open(DocsSite.privacyPolicy),
    ),
    // Its licence asks apps for this on a screen that is always there.
    ListTile(
      key: const ValueKey('jmdict-credit'),
      contentPadding: EdgeInsets.zero,
      title: const Text('JMdict dictionary'),
      subtitle: const Text(
        'By the Electronic Dictionary Research and Development Group, used '
        'under its licence (CC BY-SA 4.0).',
      ),
      trailing: const Icon(Icons.open_in_new),
      onTap: () => launchUrl(
        Uri.parse(JmdictStore.licenceUrl),
        mode: LaunchMode.externalApplication,
      ),
    ),
    ListTile(
      key: const ValueKey('tatoeba-credit'),
      contentPadding: EdgeInsets.zero,
      title: const Text('Example sentences in JMdict lessons'),
      subtitle: const Text(
        'From the Tatoeba Project, used under CC BY 2.0 FR. Each sentence '
        'links to its page there, which names its author.',
      ),
      trailing: const Icon(Icons.open_in_new),
      onTap: () => launchUrl(
        Uri.parse(JmdictStore.examplesLicenceUrl),
        mode: LaunchMode.externalApplication,
      ),
    ),
    ListTile(
      key: const ValueKey('krdict-credit'),
      contentPadding: EdgeInsets.zero,
      title: const Text('Korean Basic Dictionary (한국어기초사전)'),
      subtitle: const Text(
        'By the National Institute of Korean Language, used under CC BY-SA '
        '2.0 KR.',
      ),
      trailing: const Icon(Icons.open_in_new),
      onTap: () => launchUrl(
        Uri.parse(KrdictStore.licenceUrl),
        mode: LaunchMode.externalApplication,
      ),
    ),
    ListTile(
      key: const ValueKey('wiktionary-credit'),
      contentPadding: EdgeInsets.zero,
      title: const Text('Wiktionary'),
      subtitle: const Text(
        'Words of Mandarin, Cantonese, Spanish, French, German, Italian, '
        'Portuguese, Russian and Vietnamese, by the contributors of English '
        'Wiktionary, extracted by Kaikki and converted for this app, used '
        'under CC BY-SA 4.0. Each word links to its page.',
      ),
      trailing: const Icon(Icons.open_in_new),
      onTap: () => launchUrl(
        Uri.parse(WiktionaryStore.licenceUrl),
        mode: LaunchMode.externalApplication,
      ),
    ),
  ];

  List<Widget> _aiSection(ThemeData theme, AppProvider provider) => [
    Row(
      children: [
        Expanded(child: Text('AI features', style: theme.textTheme.titleSmall)),
        Switch(value: provider.showAi, onChanged: provider.setShowAi),
      ],
    ),
    const SizedBox(height: 8),
    if (!provider.showAi)
      const Text(
        'AI features are hidden: the Discussions tab, Ask AI and '
        'the AI suggestion buttons. Saved discussions are kept.',
      ),
    if (provider.showAi) ...[
      const AiKeyIntro(),
      const SizedBox(height: 16),
      AiSettingsFields(
        apiKeyController: _apiKeyController,
        instructionsController: _aiInstructionsController,
        languageInstructionsController: _languageAiInstructionsController,
        languageName: _limitsLanguage == null ? '' : _languageAiName,
        onRemoveApiKey: provider.deepSeekApiKey.isNotEmpty
            ? _removeApiKey
            : null,
        rememberApiKey: _rememberApiKey,
        onRememberApiKey: (remember) =>
            setState(() => _rememberApiKey = remember),
        enabled: !_saving,
      ),
    ],
  ];
}

/// A newer version on GitHub (#355), at the top of Settings until it is
/// installed. Tapping it opens the release's page, where the APK or the
/// Windows zip is.
class _UpdateAvailableCard extends StatelessWidget {
  const _UpdateAvailableCard({required this.update});

  final AvailableUpdate update;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      key: const ValueKey('update-available'),
      margin: EdgeInsets.zero,
      color: colors.primaryContainer,
      child: ListTile(
        leading: Icon(Icons.system_update_outlined, color: colors.primary),
        title: Text('Version ${update.version} is available'),
        subtitle: Text(
          'You have ${UpdateCheck.current}. Opens the download page on '
          'GitHub.',
        ),
        trailing: const Icon(Icons.open_in_new),
        onTap: () => launchUrl(
          Uri.parse(update.url),
          mode: LaunchMode.externalApplication,
        ),
      ),
    );
  }
}

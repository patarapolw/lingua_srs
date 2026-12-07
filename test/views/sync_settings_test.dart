import 'dart:io';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:lingua_srs/services/sync/sync_account_service.dart';
import 'package:lingua_srs/services/sync/sync_client.dart';
import 'package:lingua_srs/services/sync/sync_pairing.dart';
import 'package:lingua_srs/views/settings_view.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/debug_print_capture.dart';
import '../support/odd_text.dart';
import '../support/library_files.dart';
import '../support/secret_storage_mock.dart';

const _email = 'reader@example.com';
const _password = 'TEST-ONLY-SYNC-PASSWORD';
final _server = Uri.parse('https://sync.example.com');

class _FakeSyncAccountService extends SyncAccountService {
  _FakeSyncAccountService({
    this.pairingLink,
    this.unconfirmed = false,
    this.validateError,
    this.confirmError,
    this.redeemedPairing,
    this.recoveryError,
    this.recoverError,
  });

  final String? pairingLink;
  bool unconfirmed;
  final SyncException? validateError;
  final SyncException? confirmError;
  final SyncPairing? redeemedPairing;
  final SyncException? recoveryError;
  final SyncException? recoverError;
  String? recoveredWithCode;
  SyncPairing? recoveredPairing;
  int recoveryCodesCreated = 0;
  bool accountDeleted = false;
  bool credentialsValidated = false;
  String? confirmedCode;
  String? redeemedLink;
  String? changedTo;

  /// Checks the current password as the real service does, without the
  /// server.
  @override
  Future<SyncPairing> changePassword(
    SyncPairing current,
    String newPassword, {
    required String currentPassword,
  }) async {
    if (currentPassword != current.password) {
      throw const WrongCurrentPasswordException();
    }
    changedTo = newPassword;
    return SyncPairing(
      endpoint: current.endpoint,
      email: current.email,
      password: newPassword,
    );
  }

  @override
  Future<void> validateCredentials(SyncPairing pairing) async {
    final refused = validateError;
    if (refused != null) throw refused;
    if (unconfirmed) {
      throw const SyncException(
        'Sync request failed (403): {"error":"email_not_confirmed"}',
        statusCode: 403,
      );
    }
    credentialsValidated = true;
  }

  @override
  Future<void> createAccount(SyncPairing pairing) async {}

  @override
  Future<void> confirmAccount(SyncPairing pairing, String code) async {
    final refused = confirmError;
    if (refused != null) throw refused;
    confirmedCode = code;
  }

  @override
  Future<String> generatePassphrase() async =>
      'tongue glide bleak ancient chase';

  @override
  Future<String> createPairingLink(SyncPairing pairing) async =>
      pairingLink ?? 'linguasrs://pair?token=${'a' * 64}#${'b' * 43}';

  @override
  Future<SyncPairing> redeemPairingLink(String link) async {
    redeemedLink = link;
    return redeemedPairing ??
        SyncPairing(endpoint: _server, email: _email, password: _password);
  }

  @override
  Future<void> deleteAccount(SyncPairing pairing) async {
    accountDeleted = true;
  }

  @override
  Future<SyncPairing> recoverAccount(SyncPairing pairing, String code) async {
    final refused = recoverError;
    if (refused != null) throw refused;
    recoveredWithCode = code;
    recoveredPairing = pairing;
    return pairing;
  }

  @override
  Future<String> createRecoveryCode(SyncPairing pairing) async {
    final refused = recoveryError;
    if (refused != null) throw refused;
    recoveryCodesCreated++;
    return _recoveryCodes[(recoveryCodesCreated - 1) % _recoveryCodes.length];
  }
}

const _recoveryCodes = [
  '7K3M-0QWE-RTY1-2345-6789-ABCD-EFGH-JKMN',
  'PQRS-TVWX-YZ01-2345-6789-ABCD-EFGH-JK00',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(setUpSecretStorage);
  keepLibraryInPreferences();
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory storageDirectory;
  String? copied;
  String? clipboardText;

  late SyncPairing pairing;

  setUp(() {
    // These tests sign in and out through the UI, which loads and saves the
    // sync state; its file is written off the UI isolate, which never
    // finishes in testWidgets' fake-async zone.
    StorageService.syncStateInPreferencesForTesting = true;
    SyncPairing.defaultEndpoint = _server;
    pairing = SyncPairing(email: _email, password: _password);
    copied = null;
    clipboardText = null;
    storageDirectory = Directory.systemTemp.createTempSync(
      'lingua_srs_sync_settings_test_',
    );
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(pathProviderChannel, (call) async {
      if (call.method == 'getApplicationSupportDirectory') {
        return storageDirectory.path;
      }
      throw MissingPluginException('Unexpected method: ${call.method}');
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      } else if (call.method == 'Clipboard.getData') {
        return clipboardText == null ? null : {'text': clipboardText};
      }
      return null;
    });
  });

  tearDown(() async {
    StorageService.syncStateInPreferencesForTesting = false;
    SyncPairing.defaultEndpoint = null;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(pathProviderChannel, null);
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    if (storageDirectory.existsSync()) {
      await storageDirectory.delete(recursive: true);
    }
  });

  group('sync pairing storage', () {
    test('is unpaired by default', () async {
      SharedPreferences.setMockInitialValues({});

      expect(await StorageService.loadSyncPairing(), isNull);
    });

    test('keeps a password of any characters when saved and loaded', () async {
      SharedPreferences.setMockInitialValues({});
      for (var seed = 0; seed < 100; seed++) {
        final password = oddText(Random(seed));
        if (password.trim().isEmpty) continue;
        final saved = SyncPairing(email: _email, password: password);

        await StorageService.saveSyncPairing(saved);

        expect(
          await StorageService.loadSyncPairing(),
          saved,
          reason: 'seed $seed, code points ${hex(password)}',
        );
      }
    });

    test('a keychain that cannot be read counts as signed out', () async {
      SharedPreferences.setMockInitialValues({});
      StorageService.secretStorageForTesting = const BrokenSecretStorage();
      final printed = captureDebugPrints();

      expect(await StorageService.loadSyncPairing(), isNull);
      expect(await StorageService.loadDeepSeekApiKey(), '');
      expect(printed, [
        contains('Could not read lingua_srs_sync_pairing'),
        contains('Could not read lingua_srs_deepseek_api_key'),
      ]);
    });

    test('a sign-in stays in preferences while the keychain fails', () async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_sync_pairing': pairing.link,
      });
      StorageService.secretStorageForTesting = const BrokenSecretStorage(
        failReads: false,
      );
      final printed = captureDebugPrints();

      // It cannot be moved to the keychain yet, so it is used from where it is.
      expect(await StorageService.loadSyncPairing(), pairing);
      expect(printed, [contains('Could not move lingua_srs_sync_pairing')]);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('lingua_srs_sync_pairing'), pairing.link);

      // Once the keychain works, it is moved there and removed from preferences.
      final working = MemorySecretStorage();
      StorageService.secretStorageForTesting = working;
      expect(await StorageService.loadSyncPairing(), pairing);
      expect(prefs.getString('lingua_srs_sync_pairing'), isNull);
      expect(working.values['lingua_srs_sync_pairing'], pairing.link);
    });

    test('saves, loads and clears the pairing', () async {
      SharedPreferences.setMockInitialValues({});

      await StorageService.saveSyncPairing(pairing);
      expect(await StorageService.loadSyncPairing(), pairing);

      await StorageService.saveSyncPairing(null);
      expect(await StorageService.loadSyncPairing(), isNull);
    });

    test('an unreadable stored link counts as unpaired', () async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_syncpairing': 'garbage',
      });

      expect(await StorageService.loadSyncPairing(), isNull);
    });
  });

  group('Settings sync section', () {
    Future<AppProvider> loadedProvider(
      WidgetTester tester, [
      Map<String, Object> prefs = const {},
    ]) async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        ...prefs,
      });
      final provider = AppProvider();
      addTearDown(provider.dispose);
      for (var i = 0; i < 100 && provider.isLoading; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(provider.isLoading, isFalse, reason: 'provider never loaded');
      return provider;
    }

    Future<void> openSettings(
      WidgetTester tester,
      AppProvider provider, {
      SyncAccountService? syncAccountService,
    }) async {
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: provider,
          child: MaterialApp(
            theme: ThemeData(splashFactory: NoSplash.splashFactory),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SettingsView(
                        syncAccountService:
                            syncAccountService ?? _FakeSyncAccountService(),
                      ),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    final emailField = find.widgetWithText(TextField, 'Sync email');
    final passwordField = find.widgetWithText(TextField, 'Sync password');

    Future<void> tapText(WidgetTester tester, String text) async {
      final finder = find.text(text);
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets('DeepSeek key removal is beside its field', (tester) async {
      final provider = await loadedProvider(tester, {
        'lingua_srs_deepseek_api_key': 'existing-key',
      });
      await openSettings(tester, provider);

      final apiKeyField = find.widgetWithText(TextField, 'DeepSeek API key');
      expect(
        find.descendant(
          of: apiKeyField,
          matching: find.byTooltip('Remove API key'),
        ),
        findsOneWidget,
      );
      expect(find.text('Remove key'), findsNothing);
      await tester.ensureVisible(find.byTooltip('Remove API key'));
      await tester.tap(find.byTooltip('Remove API key'));
      await tester.pumpAndSettle();

      expect(provider.deepSeekApiKey, isEmpty);
      expect(find.byTooltip('Remove API key'), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('lingua_srs_deepseek_api_key'), isNull);
    });

    Future<void> typeCredentials(
      WidgetTester tester, {
      String email = _email,
      String password = _password,
    }) async {
      await tester.ensureVisible(emailField);
      await tester.enterText(emailField, email);
      await tester.enterText(passwordField, password);
    }

    testWidgets('a signed-out device can sign in with email and password', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final service = _FakeSyncAccountService();
      await openSettings(tester, provider, syncAccountService: service);

      expect(emailField, findsOneWidget);
      expect(find.text('Copy sign-in link'), findsNothing);

      await typeCredentials(tester, email: ' Reader@Example.com ');
      expect(tester.widget<TextField>(passwordField).autofillHints, [
        AutofillHints.password,
      ]);
      await tapText(tester, 'Sign in');

      expect(service.credentialsValidated, isTrue);
      expect(provider.syncPairing, pairing);
      expect(await tester.runAsync(StorageService.loadSyncPairing), pairing);
      expect(emailField, findsNothing);
      expect(find.text('Signed in as reader@example.com'), findsOneWidget);
      expect(find.textContaining('Server '), findsNothing);
    });

    testWidgets('the password is hidden until shown', (tester) async {
      final provider = await loadedProvider(tester);
      await openSettings(tester, provider);

      expect(tester.widget<TextField>(passwordField).obscureText, isTrue);

      await tester.ensureVisible(find.byTooltip('Show password'));
      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();

      expect(tester.widget<TextField>(passwordField).obscureText, isFalse);
    });

    testWidgets('a bad email or an empty password is rejected', (tester) async {
      final provider = await loadedProvider(tester);
      await openSettings(tester, provider);

      await typeCredentials(tester, email: 'not an email');
      await tapText(tester, 'Sign in');
      expect(find.text('Email is missing or invalid.'), findsOneWidget);

      await typeCredentials(tester, password: '');
      await tapText(tester, 'Sign in');
      expect(find.text('Password is missing.'), findsOneWidget);

      expect(provider.syncPairing, isNull);
      expect(await tester.runAsync(StorageService.loadSyncPairing), isNull);
    });

    testWidgets('a short password still signs in to an existing account', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      await openSettings(tester, provider);

      await typeCredentials(tester, password: 'old1');
      await tapText(tester, 'Sign in');

      expect(provider.syncPairing?.password, 'old1');
    });

    testWidgets('account creation enforces the new-password minimum', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      await openSettings(tester, provider);
      await tapText(tester, 'Create a sync account');

      await tester.enterText(emailField, _email);
      await tester.enterText(
        find.widgetWithText(TextField, 'New sync password'),
        'short',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Confirm sync password'),
        'short',
      );
      await tapText(tester, 'Create account');

      expect(find.text('Use at least 15 characters.'), findsOneWidget);
      expect(provider.syncPairing, isNull);
    });

    testWidgets('invalid password policy and confirmation are shown inline', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      await openSettings(tester, provider);
      await tapText(tester, 'Create a sync account');
      await tester.enterText(emailField, _email);
      await tester.enterText(
        find.widgetWithText(TextField, 'New sync password'),
        'short',
      );
      await tester.pumpAndSettle();

      expect(find.text('Use at least 15 characters.'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Create account'),
            )
            .onPressed,
        isNull,
      );
    });

    testWidgets('generated passphrase fills both account password fields', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      await openSettings(
        tester,
        provider,
        syncAccountService: _FakeSyncAccountService(),
      );
      await tapText(tester, 'Create a sync account');
      await tapText(tester, 'Generate passphrase');

      final password = tester
          .widget<TextField>(
            find.widgetWithText(TextField, 'New sync password'),
          )
          .controller!
          .text;
      final confirmation = tester
          .widget<TextField>(
            find.widgetWithText(TextField, 'Confirm sync password'),
          )
          .controller!
          .text;
      expect(password, isNotEmpty);
      expect(confirmation, password);
    });

    testWidgets('account password and confirmation reveal independently', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      await openSettings(tester, provider);
      await tapText(tester, 'Create a sync account');

      final passwordField = find.widgetWithText(TextField, 'New sync password');
      final confirmationField = find.widgetWithText(
        TextField,
        'Confirm sync password',
      );
      expect(tester.widget<TextField>(passwordField).obscureText, isTrue);
      expect(tester.widget<TextField>(confirmationField).obscureText, isTrue);

      await tester.tap(
        find.descendant(
          of: confirmationField,
          matching: find.byTooltip('Show password'),
        ),
      );
      await tester.pump();

      expect(tester.widget<TextField>(passwordField).obscureText, isTrue);
      expect(tester.widget<TextField>(confirmationField).obscureText, isFalse);
    });

    testWidgets('signed-in users can open the password-change form', (
      tester,
    ) async {
      final provider = await loadedProvider(tester, {
        'lingua_srs_sync_pairing': pairing.link,
      });
      await openSettings(tester, provider);
      await tapText(tester, 'Change password');

      expect(find.text('New sync password'), findsOneWidget);
      expect(find.text('Confirm new sync password'), findsOneWidget);
      expect(find.text('Save new password'), findsOneWidget);

      final passwordField = find.widgetWithText(TextField, 'New sync password');
      final confirmationField = find.widgetWithText(
        TextField,
        'Confirm new sync password',
      );
      expect(tester.widget<TextField>(passwordField).obscureText, isTrue);
      expect(tester.widget<TextField>(confirmationField).obscureText, isTrue);
      await tester.tap(
        find.descendant(
          of: passwordField,
          matching: find.byTooltip('Show password'),
        ),
      );
      await tester.pump();
      expect(tester.widget<TextField>(passwordField).obscureText, isFalse);
      expect(tester.widget<TextField>(confirmationField).obscureText, isTrue);

      await tester.enterText(passwordField, 'short');
      await tester.pumpAndSettle();
      expect(find.text('Use at least 15 characters.'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save new password'),
            )
            .onPressed,
        isNull,
      );
    });

    testWidgets('generated passphrase fills both password-change fields', (
      tester,
    ) async {
      final provider = await loadedProvider(tester, {
        'lingua_srs_sync_pairing': pairing.link,
      });
      await openSettings(
        tester,
        provider,
        syncAccountService: _FakeSyncAccountService(),
      );
      await tapText(tester, 'Change password');
      await tapText(tester, 'Generate passphrase');

      final password = tester
          .widget<TextField>(
            find.widgetWithText(TextField, 'New sync password'),
          )
          .controller!
          .text;
      final confirmation = tester
          .widget<TextField>(
            find.widgetWithText(TextField, 'Confirm new sync password'),
          )
          .controller!
          .text;
      expect(password, isNotEmpty);
      expect(confirmation, password);
    });

    group('changing the password (#437)', () {
      const newPassword = 'test-only-new-password-for-sync';
      final currentField = find.widgetWithText(
        TextField,
        'Current sync password',
      );
      Finder saveButton() =>
          find.widgetWithText(FilledButton, 'Save new password');

      Future<_FakeSyncAccountService> openForm(WidgetTester tester) async {
        final provider = await loadedProvider(tester, {
          'lingua_srs_sync_pairing': pairing.link,
        });
        final service = _FakeSyncAccountService();
        await openSettings(tester, provider, syncAccountService: service);
        await tapText(tester, 'Change password');
        await tester.enterText(
          find.widgetWithText(TextField, 'New sync password'),
          newPassword,
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Confirm new sync password'),
          newPassword,
        );
        await tester.pumpAndSettle();
        return service;
      }

      testWidgets('asks for the current password first', (tester) async {
        await openForm(tester);
        expect(currentField, findsOneWidget);
        expect(tester.widget<TextField>(currentField).obscureText, isTrue);
        // The new password alone is not enough.
        expect(tester.widget<FilledButton>(saveButton()).onPressed, isNull);

        await tester.enterText(currentField, _password);
        await tester.pumpAndSettle();
        expect(tester.widget<FilledButton>(saveButton()).onPressed, isNotNull);
      });

      testWidgets('a wrong current password is refused under its field', (
        tester,
      ) async {
        final service = await openForm(tester);
        await tester.enterText(currentField, 'not-the-current-password');
        await tester.pumpAndSettle();
        await tester.ensureVisible(saveButton());
        await tester.tap(saveButton());
        await tester.pumpAndSettle();

        expect(service.changedTo, isNull);
        expect(
          tester.widget<TextField>(currentField).decoration!.errorText,
          'That is not the current sync password.',
        );
        // Still open, to try again.
        expect(find.text('Save new password'), findsOneWidget);

        await tester.enterText(currentField, _password);
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextField>(currentField).decoration!.errorText,
          isNull,
        );
      });

      testWidgets('says when the password changed', (tester) async {
        final service = await openForm(tester);
        await tester.enterText(currentField, _password);
        await tester.pumpAndSettle();
        await tester.ensureVisible(saveButton());
        await tester.tap(saveButton());
        await tester.pumpAndSettle();

        expect(service.changedTo, newPassword);
        expect(find.textContaining('Sync password changed.'), findsOneWidget);
        expect(find.text('Save new password'), findsNothing);
      });
    });

    testWidgets('pair another device displays and copies a QR invite', (
      tester,
    ) async {
      final provider = await loadedProvider(tester, {
        'lingua_srs_sync_pairing': pairing.link,
      });
      final service = _FakeSyncAccountService(
        pairingLink: 'linguasrs://pair?token=${'c' * 64}#${'d' * 43}',
      );
      await openSettings(tester, provider, syncAccountService: service);
      await tapText(tester, 'Pair another device');

      expect(find.text('Pair another device'), findsNWidgets(2));
      expect(find.text('Copy one-time link'), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);
      await tapText(tester, 'Copy one-time link');
      expect(copied, service.pairingLink);
      // Shown on top of the pairing dialog, not under its barrier (#246).
      expect(
        find.textContaining('One-time pairing link copied').hitTestable(),
        findsOneWidget,
      );
    });

    testWidgets('deleting the account requires confirmation and signs out', (
      tester,
    ) async {
      final provider = await loadedProvider(tester, {
        'lingua_srs_sync_pairing': pairing.link,
      });
      final service = _FakeSyncAccountService();
      await openSettings(tester, provider, syncAccountService: service);
      await tapText(tester, 'Delete account');
      expect(find.text('Delete sync account?'), findsOneWidget);
      expect(service.accountDeleted, isFalse);
      final confirmDelete = find.text('Delete account').last;
      await tester.ensureVisible(confirmDelete);
      await tester.tap(confirmDelete);
      await tester.pumpAndSettle();

      expect(service.accountDeleted, isTrue);
      expect(provider.syncPairing, isNull);
    });

    testWidgets('sign-in sends unconfirmed accounts to email confirmation', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final service = _FakeSyncAccountService(unconfirmed: true);
      await openSettings(tester, provider, syncAccountService: service);
      await typeCredentials(tester);
      await tapText(tester, 'Sign in');

      expect(provider.syncPairing, isNull);
      expect(find.text('Email confirmation code'), findsOneWidget);
      expect(
        find.text(
          'This account still needs email confirmation. Enter the code from '
          'your email, then tap Confirm email.',
        ),
        findsOneWidget,
      );

      final codeField = find.widgetWithText(
        TextField,
        'Email confirmation code',
      );
      expect(tester.widget<TextField>(codeField).autofillHints, [
        AutofillHints.oneTimeCode,
      ]);
      final confirmButton = find.widgetWithText(FilledButton, 'Confirm email');
      expect(tester.widget<FilledButton>(confirmButton).onPressed, isNull);
      await tester.enterText(codeField, '1234 5678-9');
      await tester.pumpAndSettle();

      expect(service.confirmedCode, '12345678');
      expect(provider.syncPairing, pairing);
    });

    group('recovery code', () {
      Finder doneButton() => find.widgetWithText(FilledButton, 'Done');

      Future<void> confirmNewAccount(WidgetTester tester) async {
        await typeCredentials(tester);
        await tapText(tester, 'Sign in');
        await tester.enterText(
          find.widgetWithText(TextField, 'Email confirmation code'),
          '12345678',
        );
        await tester.pumpAndSettle();
      }

      testWidgets('a confirmed new account shows its code until the person '
          'says it is saved', (tester) async {
        final provider = await loadedProvider(tester);
        final service = _FakeSyncAccountService(unconfirmed: true);
        await openSettings(tester, provider, syncAccountService: service);

        await confirmNewAccount(tester);

        expect(provider.syncPairing, pairing);
        expect(service.recoveryCodesCreated, 1);
        expect(find.text('Your recovery code'), findsOneWidget);
        expect(find.text(_recoveryCodes[0]), findsOneWidget);
        expect(
          find.textContaining('Only the newest recovery code works'),
          findsOneWidget,
        );
        expect(tester.widget<FilledButton>(doneButton()).onPressed, isNull);

        // Tapping outside does not close it.
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(find.text('Your recovery code'), findsOneWidget);

        await tapText(tester, 'Copy code');
        expect(copied, _recoveryCodes[0]);
        // Shown on top of the code's dialog, not under its barrier (#246).
        expect(
          find.textContaining('Recovery code copied').hitTestable(),
          findsOneWidget,
        );

        await tapText(tester, 'I have saved my recovery code');
        await tester.tap(doneButton());
        await tester.pumpAndSettle();

        expect(find.text('Your recovery code'), findsNothing);
        expect(find.text(_recoveryCodes[0]), findsNothing);
      });

      testWidgets('a failed code still signs in and says how to try again', (
        tester,
      ) async {
        final provider = await loadedProvider(tester);
        final service = _FakeSyncAccountService(
          unconfirmed: true,
          recoveryError: const SyncException(
            'Sync request failed (500): {"error":"internal_error"}',
            statusCode: 500,
          ),
        );
        await openSettings(tester, provider, syncAccountService: service);

        await confirmNewAccount(tester);

        expect(provider.syncPairing, pairing);
        expect(find.text('Your recovery code'), findsNothing);
        expect(
          find.textContaining('a recovery code could not be created'),
          findsOneWidget,
        );
        expect(find.textContaining('internal_error'), findsNothing);
      });

      testWidgets('a signed-in device can replace the code from Settings, '
          'after a warning', (tester) async {
        final provider = await loadedProvider(tester, {
          'lingua_srs_sync_pairing': pairing.link,
        });
        final service = _FakeSyncAccountService();
        await openSettings(tester, provider, syncAccountService: service);

        await tapText(tester, 'Recovery code');
        expect(find.text('Create a new recovery code?'), findsOneWidget);
        expect(find.textContaining('stops working'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.text('Create a new recovery code?'), findsNothing);
        expect(service.recoveryCodesCreated, 0);

        await tapText(tester, 'Recovery code');
        await tapText(tester, 'Create code');

        expect(service.recoveryCodesCreated, 1);
        expect(find.text(_recoveryCodes[0]), findsOneWidget);
        await tapText(tester, 'I have saved my recovery code');
        await tester.tap(doneButton());
        await tester.pumpAndSettle();

        await tapText(tester, 'Recovery code');
        await tapText(tester, 'Create code');
        expect(service.recoveryCodesCreated, 2);
        expect(find.text(_recoveryCodes[1]), findsOneWidget);
      });

      testWidgets('a refused code is explained in Settings', (tester) async {
        final provider = await loadedProvider(tester, {
          'lingua_srs_sync_pairing': pairing.link,
        });
        final service = _FakeSyncAccountService(
          recoveryError: const SyncException(
            'Sync request failed (401): {"error":"invalid_credentials"}',
            statusCode: 401,
          ),
        );
        await openSettings(tester, provider, syncAccountService: service);

        await tapText(tester, 'Recovery code');
        await tapText(tester, 'Create code');

        expect(find.text('Your recovery code'), findsNothing);
        expect(
          find.textContaining('no longer accepts this sign-in'),
          findsOneWidget,
        );
      });
    });

    group('recovering an account', () {
      const usedCode = 'ABCD-EFGH-JKMN-PQRS-TVWX-YZ01-2345-6789';
      final codeField = find.widgetWithText(TextField, 'Recovery code');
      final newPasswordField = find.widgetWithText(
        TextField,
        'New sync password',
      );
      final confirmField = find.widgetWithText(
        TextField,
        'Confirm sync password',
      );
      Finder recoverButton() =>
          find.widgetWithText(FilledButton, 'Recover account');

      Future<void> fillRecovery(WidgetTester tester) async {
        await tapText(tester, 'Forgot password? Use recovery code');
        await tester.enterText(emailField, _email);
        await tester.enterText(codeField, usedCode);
        await tester.enterText(newPasswordField, _password);
        await tester.enterText(confirmField, _password);
        await tester.pumpAndSettle();
      }

      testWidgets('a signed-out device recovers with the code and a new '
          'password, then gets a new code', (tester) async {
        final provider = await loadedProvider(tester);
        final service = _FakeSyncAccountService();
        await openSettings(tester, provider, syncAccountService: service);

        await fillRecovery(tester);
        await tester.ensureVisible(recoverButton());
        await tester.tap(recoverButton());
        await tester.pumpAndSettle();

        expect(service.recoveredWithCode, usedCode);
        expect(service.recoveredPairing, pairing);
        expect(provider.syncPairing, pairing);
        // The old code is used up, so a new one is shown at once.
        expect(service.recoveryCodesCreated, 1);
        expect(find.text('Your recovery code'), findsOneWidget);
        expect(find.text(_recoveryCodes[0]), findsOneWidget);
        expect(find.textContaining('has been used'), findsOneWidget);
        // The typed code is not kept in the form.
        expect(find.text(usedCode), findsNothing);
      });

      testWidgets('Recover account waits for a code and matching new '
          'passwords', (tester) async {
        final provider = await loadedProvider(tester);
        await openSettings(tester, provider);
        await tapText(tester, 'Forgot password? Use recovery code');

        expect(find.text('Sign in'), findsNothing);
        expect(find.text('Create a sync account'), findsNothing);
        expect(tester.widget<FilledButton>(recoverButton()).onPressed, isNull);

        await tester.enterText(emailField, _email);
        await tester.enterText(newPasswordField, _password);
        await tester.enterText(confirmField, _password);
        await tester.pumpAndSettle();
        expect(tester.widget<FilledButton>(recoverButton()).onPressed, isNull);

        await tester.enterText(codeField, usedCode);
        await tester.enterText(confirmField, '${_password}x');
        await tester.pumpAndSettle();
        expect(tester.widget<FilledButton>(recoverButton()).onPressed, isNull);
        expect(find.text('Passwords do not match.'), findsOneWidget);

        await tester.enterText(confirmField, _password);
        await tester.pumpAndSettle();
        expect(
          tester.widget<FilledButton>(recoverButton()).onPressed,
          isNotNull,
        );

        await tapText(tester, 'Back to sign in');
        expect(codeField, findsNothing);
        expect(find.text('Sign in'), findsOneWidget);
      });

      testWidgets('a refused code is explained and signs nobody in', (
        tester,
      ) async {
        final provider = await loadedProvider(tester);
        final service = _FakeSyncAccountService(
          recoverError: const SyncException(
            'Sync request failed (400): {"error":"invalid_recovery"}',
            statusCode: 400,
          ),
        );
        await openSettings(tester, provider, syncAccountService: service);

        await fillRecovery(tester);
        await tester.ensureVisible(recoverButton());
        await tester.tap(recoverButton());
        await tester.pumpAndSettle();

        expect(provider.syncPairing, isNull);
        expect(service.recoveryCodesCreated, 0);
        expect(
          find.textContaining("recovery code didn't work"),
          findsOneWidget,
        );
        expect(find.textContaining('invalid_recovery'), findsNothing);
      });

      testWidgets('a failed new code still signs in and says what to do', (
        tester,
      ) async {
        final provider = await loadedProvider(tester);
        final service = _FakeSyncAccountService(
          recoveryError: const SyncException(
            'Sync request failed (500): {"error":"internal_error"}',
            statusCode: 500,
          ),
        );
        await openSettings(tester, provider, syncAccountService: service);

        await fillRecovery(tester);
        await tester.ensureVisible(recoverButton());
        await tester.tap(recoverButton());
        await tester.pumpAndSettle();

        expect(provider.syncPairing, pairing);
        expect(find.text('Your recovery code'), findsNothing);
        expect(
          find.textContaining('a new one could not be created'),
          findsOneWidget,
        );
      });
    });

    testWidgets('a wrong email or password is explained plainly', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final service = _FakeSyncAccountService(
        validateError: const SyncException(
          'Sync request failed (401): {"error":"invalid_credentials"}',
          statusCode: 401,
        ),
      );
      await openSettings(tester, provider, syncAccountService: service);
      await typeCredentials(tester);
      await tapText(tester, 'Sign in');

      expect(
        find.textContaining('Wrong email or password, or this account'),
        findsOneWidget,
      );
      expect(provider.syncPairing, isNull);
    });

    testWidgets('a signed-in device can check that the server accepts it', (
      tester,
    ) async {
      final provider = await loadedProvider(tester, {
        'lingua_srs_sync_pairing': pairing.link,
      });
      final service = _FakeSyncAccountService();
      await openSettings(tester, provider, syncAccountService: service);

      await tapText(tester, 'Check sign-in');

      expect(service.credentialsValidated, isTrue);
      // Shown on top of Settings, not under its barrier (#246).
      expect(
        find.text('The server accepts this sign-in.').hitTestable(),
        findsOneWidget,
      );
    });

    testWidgets('a sign-in the server rejects is explained, not removed', (
      tester,
    ) async {
      final provider = await loadedProvider(tester, {
        'lingua_srs_sync_pairing': pairing.link,
      });
      final service = _FakeSyncAccountService(
        validateError: const SyncException(
          'Sync request failed (401): {"error":"invalid_credentials"}',
          statusCode: 401,
        ),
      );
      await openSettings(tester, provider, syncAccountService: service);

      await tapText(tester, 'Check sign-in');

      expect(
        find.textContaining('no longer accepts this sign-in'),
        findsOneWidget,
      );
      expect(find.textContaining('still on this device'), findsOneWidget);
      // The person decides: nothing signs this device out by itself.
      expect(provider.syncPairing, pairing);
      expect(find.text('Sign out'), findsOneWidget);
    });

    testWidgets('a refused code signs in if the account is already confirmed', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final service = _FakeSyncAccountService(
        unconfirmed: true,
        confirmError: const SyncException(
          'Sync request failed (400): {"error":"invalid_code"}',
          statusCode: 400,
        ),
      );
      await openSettings(tester, provider, syncAccountService: service);
      await typeCredentials(tester);
      await tapText(tester, 'Sign in');
      // The account is confirmed after all (a first attempt got through, but
      // this device never saw the answer), so the credentials now work.
      service.unconfirmed = false;

      await tester.enterText(
        find.widgetWithText(TextField, 'Email confirmation code'),
        '12345678',
      );
      await tester.pumpAndSettle();

      expect(provider.syncPairing, pairing);
    });

    testWidgets('a wrong code is reported as a wrong code', (tester) async {
      final provider = await loadedProvider(tester);
      final service = _FakeSyncAccountService(
        unconfirmed: true,
        confirmError: const SyncException(
          'Sync request failed (400): {"error":"invalid_code"}',
          statusCode: 400,
        ),
      );
      await openSettings(tester, provider, syncAccountService: service);
      await typeCredentials(tester);
      await tapText(tester, 'Sign in');

      await tester.enterText(
        find.widgetWithText(TextField, 'Email confirmation code'),
        '12345678',
      );
      await tester.pumpAndSettle();

      expect(find.textContaining("didn't confirm this signup"), findsOneWidget);
      expect(provider.syncPairing, isNull);
    });

    testWidgets('an unconfirmed account can be deleted from confirmation', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final service = _FakeSyncAccountService(unconfirmed: true);
      await openSettings(tester, provider, syncAccountService: service);
      await typeCredentials(tester);
      await tapText(tester, 'Sign in');
      await tapText(tester, 'Delete unconfirmed account');

      expect(find.text('Delete unconfirmed account?'), findsOneWidget);
      await tapText(tester, 'Delete account');

      expect(service.accountDeleted, isTrue);
      expect(provider.syncPairing, isNull);
      expect(find.text('Unconfirmed account deleted.'), findsOneWidget);
    });

    testWidgets('a copied link to another server keeps that server', (
      tester,
    ) async {
      final local = SyncPairing(
        endpoint: Uri.parse('http://localhost:8787'),
        email: _email,
        password: _password,
      );
      clipboardText = 'linguasrs://pair?token=${'a' * 64}#${'b' * 43}';
      final provider = await loadedProvider(tester);
      final service = _FakeSyncAccountService(redeemedPairing: local);
      await openSettings(tester, provider, syncAccountService: service);

      await tapText(tester, 'Use copied link');
      // The server is shown before anything is saved.
      expect(find.textContaining('localhost:8787'), findsOneWidget);
      await tapText(tester, 'Pair');

      expect(provider.syncPairing, local);
      expect(find.text('Server http://localhost:8787'), findsOneWidget);
    });

    testWidgets('a copied pairing link asks before it signs in', (
      tester,
    ) async {
      final link = 'linguasrs://pair?token=${'a' * 64}#${'b' * 43}';
      clipboardText = link;
      final provider = await loadedProvider(tester);
      final service = _FakeSyncAccountService();
      await openSettings(tester, provider, syncAccountService: service);

      await tapText(tester, 'Use copied link');

      expect(service.redeemedLink, link);
      expect(find.text('Pair this device?'), findsOneWidget);
      expect(find.textContaining('reader@example.com'), findsOneWidget);
      expect(find.textContaining('sync.example.com'), findsOneWidget);
      expect(provider.syncPairing, isNull);

      await tapText(tester, 'Pair');

      expect(provider.syncPairing, pairing);
      expect(find.text('Signed in as reader@example.com'), findsOneWidget);
    });

    testWidgets('a pairing link that is declined signs nobody in', (
      tester,
    ) async {
      clipboardText = 'linguasrs://pair?token=${'a' * 64}#${'b' * 43}';
      final provider = await loadedProvider(tester);
      await openSettings(tester, provider);

      await tapText(tester, 'Use copied link');
      await tester.tap(find.widgetWithText(TextButton, 'Cancel').last);
      await tester.pumpAndSettle();

      expect(find.text('Pair this device?'), findsNothing);
      expect(provider.syncPairing, isNull);
      expect(emailField, findsOneWidget);
    });

    testWidgets('a link that carries the password itself is not accepted', (
      tester,
    ) async {
      clipboardText = pairing.link;
      final provider = await loadedProvider(tester);
      await openSettings(tester, provider);

      await tapText(tester, 'Use copied link');

      expect(find.text('Not a LinguaSRS pairing link.'), findsOneWidget);
      expect(provider.syncPairing, isNull);
    });

    testWidgets('copied text that is not a sign-in link is rejected', (
      tester,
    ) async {
      clipboardText = 'https://example.com';
      final provider = await loadedProvider(tester);
      await openSettings(tester, provider);

      await tapText(tester, 'Use copied link');

      expect(find.text('Not a LinguaSRS pairing link.'), findsOneWidget);
      expect(provider.syncPairing, isNull);
    });

    testWidgets('an empty clipboard is rejected', (tester) async {
      final provider = await loadedProvider(tester);
      await openSettings(tester, provider);

      await tapText(tester, 'Use copied link');

      expect(find.text('Not a LinguaSRS pairing link.'), findsOneWidget);
      expect(provider.syncPairing, isNull);
    });

    testWidgets('a signed-in device can copy a one-time pairing link', (
      tester,
    ) async {
      final provider = await loadedProvider(tester, {
        'lingua_srs_sync_pairing': pairing.link,
      });
      final service = _FakeSyncAccountService(
        pairingLink: 'linguasrs://pair?token=${'e' * 64}#${'f' * 43}',
      );
      await openSettings(tester, provider, syncAccountService: service);

      expect(emailField, findsNothing);
      expect(find.text('Signed in as reader@example.com'), findsOneWidget);
      expect(find.text('Copy password'), findsNothing);

      await tapText(tester, 'Pair another device');
      await tapText(tester, 'Copy one-time link');

      expect(copied, service.pairingLink);
      expect(
        find.textContaining('One-time pairing link copied'),
        findsOneWidget,
      );
    });

    testWidgets('signing out asks first and keeps the sign-in on Cancel', (
      tester,
    ) async {
      final provider = await loadedProvider(tester, {
        'lingua_srs_sync_pairing': pairing.link,
      });
      await openSettings(tester, provider);

      await tapText(tester, 'Sign out');
      expect(find.text('Sign out of sync?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel').last);
      await tester.pumpAndSettle();

      expect(find.text('Sign out of sync?'), findsNothing);
      expect(provider.syncPairing, pairing);
    });

    testWidgets('confirming Sign out forgets the account', (tester) async {
      final provider = await loadedProvider(tester, {
        'lingua_srs_sync_pairing': pairing.link,
      });
      await openSettings(tester, provider);

      await tapText(tester, 'Sign out');
      await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
      await tester.pumpAndSettle();

      expect(provider.syncPairing, isNull);
      expect(await tester.runAsync(StorageService.loadSyncPairing), isNull);
      expect(emailField, findsOneWidget);
    });

    testWidgets('a build without a sync server has no Sync section', (
      tester,
    ) async {
      SyncPairing.defaultEndpoint = null;
      final provider = await loadedProvider(tester);
      await openSettings(tester, provider);

      expect(find.text('Sync'), findsNothing);
      expect(emailField, findsNothing);
    });

    testWidgets('a signed-in device keeps its Sync section without a server', (
      tester,
    ) async {
      final provider = await loadedProvider(tester, {
        'lingua_srs_sync_pairing': pairing.link,
      });
      SyncPairing.defaultEndpoint = null;
      await openSettings(tester, provider);

      expect(find.text('Sync'), findsOneWidget);
      expect(find.text('Signed in as reader@example.com'), findsOneWidget);
    });
  });
}

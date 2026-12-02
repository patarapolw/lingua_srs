import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/storage/secret_storage.dart';

/// Checks on the desktop platforms' configuration and native runners. The
/// runners are native code, which these tests cannot run, so they check its
/// source instead; what it does was checked by hand on each platform.
///
/// - A second start must not open a second copy on the same data folder
///   (#104).
/// - Each window has a minimum size of 360 × 480 logical pixels for the
///   Flutter content, so no screen is laid out narrower than the phone widths
///   it was designed for (#184).

/// Whether the plist at [path] sets boolean [key] to true.
bool _entitlementEnabled(String path, String key) {
  final plist = File(path).readAsStringSync();
  return RegExp('<key>${RegExp.escape(key)}</key>\\s*<true/>').hasMatch(plist);
}

void main() {
  group('macOS', () {
    const entitlements = [
      'macos/Runner/DebugProfile.entitlements',
      'macos/Runner/Release.entitlements',
    ];

    for (final path in entitlements) {
      test('$path allows outgoing connections', () {
        // The app sandbox blocks outgoing connections without this, so sync,
        // DeepSeek, audio and images would all fail on macOS.
        expect(
          _entitlementEnabled(path, 'com.apple.security.network.client'),
          isTrue,
        );
      });
    }

    test('secrets need no keychain-access-groups entitlement', () {
      expect(
        PlatformSecretStorage.macOsOptions.usesDataProtectionKeychain,
        isFalse,
      );
    });

    test('the window has a minimum content size', () {
      final source = File('macos/Runner/MainFlutterWindow.swift')
          .readAsStringSync();

      expect(
        source,
        contains('self.contentMinSize = NSSize(width: 360, height: 480)'),
      );
    });
  });

  group('Linux runner', () {
    final source = File('linux/runner/my_application.cc').readAsStringSync();

    test('the application is unique, found by its application id', () {
      expect(source, isNot(contains('G_APPLICATION_NON_UNIQUE')));
      expect(source, contains('"application-id", APPLICATION_ID'));
    });

    test('a second activation presents the open window', () {
      final activate = source.indexOf('static void my_application_activate(');
      final existing = source.indexOf('gtk_application_get_windows(', activate);
      final present = source.indexOf('gtk_window_present(', activate);
      final create = source.indexOf('gtk_application_window_new(', activate);

      expect(activate, isNot(-1));
      expect(existing, isNot(-1));
      expect(present, isNot(-1));
      expect(create, isNot(-1));
      expect(existing, lessThan(create));
      expect(present, lessThan(create));
    });

    test('the Flutter view requests the minimum size', () {
      expect(source, contains('kMinimumWidth = 360;'));
      expect(source, contains('kMinimumHeight = 480;'));
      expect(
        source,
        contains(
          'gtk_widget_set_size_request(GTK_WIDGET(view), kMinimumWidth, '
          'kMinimumHeight);',
        ),
      );
    });
  });

  group('Windows runner', () {
    final main = File('windows/runner/main.cpp').readAsStringSync();

    test('a second start is stopped before it opens a window', () {
      final guard = main.indexOf('ERROR_ALREADY_EXISTS');
      final window = main.indexOf('window.Create(');

      expect(main, contains('CreateMutex('));
      expect(guard, isNot(-1));
      expect(window, isNot(-1));
      expect(guard, lessThan(window));
    });

    test('the guard is named after the app, per Windows session', () {
      expect(main, contains(r'L"Local\\cc.polv.lingua.srs.single-instance"'));
    });

    test('the copy already running is brought to the front', () {
      expect(main, contains('ShowRunningInstance();'));
      expect(main, contains('SetForegroundWindow('));
    });

    test('WM_GETMINMAXINFO sets the minimum, scaled by DPI', () {
      final source = File('windows/runner/win32_window.cpp').readAsStringSync();

      expect(source, contains('kMinimumClientWidth = 360;'));
      expect(source, contains('kMinimumClientHeight = 480;'));

      final handler = source.indexOf('case WM_GETMINMAXINFO:');
      expect(handler, isNot(-1));
      final end = source.indexOf('case ', handler + 1);
      final body = source.substring(handler, end);

      expect(body, contains('FlutterDesktopGetDpiForHWND(hwnd)'));
      expect(body, contains('ptMinTrackSize.x'));
      expect(body, contains('ptMinTrackSize.y'));
      expect(body, contains('Scale(kMinimumClientWidth, scale_factor)'));
      expect(body, contains('Scale(kMinimumClientHeight, scale_factor)'));
    });
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/update/update_check.dart';

/// The Windows release zip (#483): `tool/package_windows.ps1` names it so
/// that the update check finds it on a release, and packages it as
/// docs/release.md says.
void main() {
  final script = File('tool/package_windows.ps1').readAsStringSync();

  test('names the zip as the update check looks for it', () {
    final name = RegExp(r'LinguaSRS-\$version-windows-x64\.zip')
        .firstMatch(script)
        ?.group(0);
    expect(name, isNotNull, reason: 'the zip name in the script changed');
    final asset = name!.replaceAll(r'$version', '1.2.3');
    expect(ReleasePlatform.windows.isAsset(asset), isTrue);
    expect(ReleasePlatform.android.isAsset(asset), isFalse);
  });

  test('builds the release clean, without sync, and with the commit', () {
    expect(script, contains("@('clean')"));
    expect(script, contains("'build', 'windows', '--release'"));
    expect(script, contains('GIT_DESCRIBE='));
    expect(script, contains('GIT_BRANCH='));
    expect(script, contains('git branch --show-current'));
    expect(script, isNot(contains('dart-define-from-file')));
  });

  test('ships the Visual C++ runtime next to the app', () {
    for (final dll in [
      'msvcp140.dll',
      'vcruntime140.dll',
      'vcruntime140_1.dll',
    ]) {
      expect(script, contains("'$dll'"), reason: dll);
    }
  });

  test('names zip entries with slashes, in any PowerShell', () {
    // Compress-Archive in Windows PowerShell 5.1, which docs/release.md runs,
    // writes backslashes into entry names.
    expect(script, isNot(contains('Compress-Archive -')));
    expect(script, contains(r"Replace('\', '/')"));
  });

  test('CI runs the script on Windows', () {
    final workflow = File('.github/workflows/desktop.yml').readAsStringSync();
    expect(workflow, contains('runs-on: windows-latest'));
    expect(workflow, contains('./tool/package_windows.ps1 -NoClean'));
  });
}

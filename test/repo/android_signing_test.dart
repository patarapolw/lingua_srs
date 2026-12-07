import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Android builds are signed with the release key named in the git-ignored
/// android/key.properties when it exists, every build type alike, so check
/// builds and released APKs update each other; without it they fall back to
/// the debug key, so CI and fresh clones still build (#268, docs/release.md).
/// These tests read the Gradle script and the ignore files, which they cannot
/// run; a signed build was checked by hand with apksigner.
void main() {
  final gradle = File('android/app/build.gradle.kts')
      .readAsStringSync()
      .replaceAll('\r\n', '\n');

  test('reads the release key from android/key.properties', () {
    expect(gradle, contains('rootProject.file("key.properties")'));
    for (final name in ['storeFile', 'storePassword', 'keyAlias']) {
      expect(gradle, contains('releaseKeyProperty("$name")'), reason: name);
    }
  });

  test('uses the store password for the key when keyPassword is left out', () {
    // keytool makes PKCS12 keystores, with one password for both.
    expect(gradle, contains('getProperty("keyPassword")'));
    expect(gradle, contains('?: storePassword'));
  });

  test('signs every build type with the same key', () {
    // Flutter's plugin makes profile as a copy of debug before this script
    // runs, so setting release and debug alone would leave profile on the
    // debug key.
    final buildTypes = gradle.indexOf('buildTypes {');
    expect(buildTypes, isNot(-1));
    expect(gradle.indexOf('configureEach {', buildTypes), isNot(-1));
    expect(
      gradle,
      contains(
        'signingConfig = signingConfigs.getByName('
        'if (hasReleaseKey) "release" else "debug")',
      ),
    );
    // No build type sets its own signing config after that.
    expect(RegExp('signingConfig = ').allMatches(gradle), hasLength(1));
  });

  test('warns when a release build falls back to the debug key', () {
    expect(gradle, contains('if (!hasReleaseKey) {'));
    expect(gradle, contains('logger.warn('));
  });

  test('keeps the key and its passwords out of git', () {
    final ignores =
        File('.gitignore').readAsStringSync() +
        File('android/.gitignore').readAsStringSync();
    for (final pattern in ['key.properties', '*.jks', '*.keystore']) {
      expect(ignores, contains(pattern), reason: pattern);
    }
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// android/gradle.properties settings that a build on one machine relies on
/// and CI would not notice missing.
void main() {
  final properties = File('android/gradle.properties')
      .readAsLinesSync()
      .map((line) => line.trim());

  test('builds Kotlin non-incrementally', () {
    // With the project and the pub cache on different Windows drives, Kotlin's
    // incremental compiler fails on every plugin with "different roots";
    // CI keeps both on one drive, so only a local build shows it.
    expect(properties, contains('kotlin.incremental=false'));
  });
}

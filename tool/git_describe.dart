/// Writes `build/git_describe.json`, `{"GIT_DESCRIBE": "…"}` with the output
/// of `git describe --tags --always --dirty`, for builds to pass with
/// `--dart-define-from-file=build/git_describe.json`. *About* in Settings
/// then shows which commit the build is from (docs/release.md). The editors'
/// launch configurations and build tasks run it first.
///
/// Run from the repository root: `dart tool/git_describe.dart`. Without git,
/// or outside a repository, it writes an empty value, and the build shows
/// the version alone.
library;

import 'dart:convert';
import 'dart:io';

/// Where the file is written, from the repository root.
const outputPath = 'build/git_describe.json';

void main() {
  var describe = '';
  try {
    final result = Process.runSync('git', [
      'describe',
      '--tags',
      '--always',
      '--dirty',
    ]);
    if (result.exitCode == 0) describe = (result.stdout as String).trim();
  } on ProcessException {
    // No git: the build shows the version alone.
  }
  File(outputPath)
    ..createSync(recursive: true)
    ..writeAsStringSync(jsonEncode({'GIT_DESCRIBE': describe}));
  stdout.writeln('$outputPath: ${describe.isEmpty ? '(none)' : describe}');
}

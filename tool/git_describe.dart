/// Writes `build/git_describe.json`, `{"GIT_DESCRIBE": "…", "GIT_BRANCH":
/// "…"}`: the output of `git describe --tags --always --dirty` and the branch
/// checked out, for builds to pass with
/// `--dart-define-from-file=build/git_describe.json`. *About* in Settings
/// then shows which commit and branch the build is from (docs/release.md,
/// #567). The editors' launch configurations and build tasks run it first.
///
/// Run from the repository root: `dart tool/git_describe.dart`. Without git,
/// or outside a repository, it writes empty values, and the build shows the
/// version alone.
library;

import 'dart:convert';
import 'dart:io';

/// Where the file is written, from the repository root.
const outputPath = 'build/git_describe.json';

/// The trimmed output of `git` with [args], or empty when it fails.
String _git(List<String> args) {
  try {
    final result = Process.runSync('git', args);
    if (result.exitCode == 0) return (result.stdout as String).trim();
  } on ProcessException {
    // No git: the build shows the version alone.
  }
  return '';
}

/// The branch a build is from: the one checked out, else, in GitHub Actions,
/// the pull request's branch. A pull request's run checks out a merge commit
/// with no branch, while a push to a branch checks that branch out. Empty on
/// any other detached HEAD, such as a tag checked out for a release.
String branchOf(String checkedOut, Map<String, String> environment) {
  if (checkedOut.isNotEmpty) return checkedOut;
  return (environment['GITHUB_HEAD_REF'] ?? '').trim();
}

void main() {
  final describe = _git(['describe', '--tags', '--always', '--dirty']);
  final branch = branchOf(
    _git(['branch', '--show-current']),
    Platform.environment,
  );
  File(outputPath)
    ..createSync(recursive: true)
    ..writeAsStringSync(
      jsonEncode({'GIT_DESCRIBE': describe, 'GIT_BRANCH': branch}),
    );
  stdout.writeln(
    '$outputPath: ${describe.isEmpty ? '(none)' : describe}'
    '${branch.isEmpty ? '' : ' on $branch'}',
  );
}

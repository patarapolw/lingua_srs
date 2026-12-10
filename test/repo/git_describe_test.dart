import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The editors' configurations that build an app to keep (with the sync
/// server or the logs) pass `build/git_describe.json`, which
/// `tool/git_describe.dart` writes first, so *About* shows the commit a build
/// is from (docs/release.md).
void main() {
  const fromFile = '--dart-define-from-file=build/git_describe.json';
  const task = 'Flutter: write git describe';

  /// A configuration someone installs and keeps: it passes the sync server
  /// or the logs.
  bool kept(String args) =>
      args.contains('env.json') || args.contains('REVIEW_LOG');

  /// The JSON of a VS Code file, without its `//` comment lines.
  Object? vsCodeJson(String path) => jsonDecode(
    File(path)
        .readAsLinesSync()
        .where((line) => !line.trimLeft().startsWith('//'))
        .join('\n'),
  );

  test('the VS Code launch configurations run the task and pass the file', () {
    final launch = vsCodeJson('.vscode/launch.json') as Map;
    final configurations = (launch['configurations'] as List).cast<Map>();
    final keptOnes = [
      for (final c in configurations)
        if (kept(jsonEncode(c['toolArgs'] ?? []))) c,
    ];
    expect(keptOnes, hasLength(greaterThanOrEqualTo(5)));
    for (final c in keptOnes) {
      expect(c['preLaunchTask'], task, reason: c['name'] as String);
      expect(c['toolArgs'], contains(fromFile), reason: c['name'] as String);
    }
    // The plain ones need nothing but Flutter.
    final plain = configurations.firstWhere((c) => c['name'] == 'lingua_srs');
    expect(plain['preLaunchTask'], isNull);
  });

  test('the VS Code build tasks run the task and pass the file', () {
    final tasks = ((vsCodeJson('.vscode/tasks.json') as Map)['tasks'] as List)
        .cast<Map>();
    expect(tasks.map((t) => t['label']), contains(task));
    final keptBuilds = [
      for (final t in tasks)
        if ('${t['command']}'.startsWith('flutter build') &&
            kept('${t['command']}'))
          t,
    ];
    expect(keptBuilds, hasLength(greaterThanOrEqualTo(2)));
    for (final t in keptBuilds) {
      expect('${t['command']}', contains(fromFile), reason: '${t['label']}');
      expect(t['dependsOn'], contains(task), reason: '${t['label']}');
    }
  });

  test('the Android Studio and IntelliJ configurations do the same', () {
    final files = Directory('.idea/runConfigurations')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.xml'));
    final describe = files.singleWhere(
      (f) => f.readAsStringSync().contains('tool/git_describe.dart'),
    );
    expect(describe.readAsStringSync(), contains('name="git describe"'));
    final keptOnes = [
      for (final f in files)
        if (kept(f.readAsStringSync())) f,
    ];
    expect(keptOnes, hasLength(greaterThanOrEqualTo(5)));
    for (final f in keptOnes) {
      final xml = f.readAsStringSync();
      expect(xml, contains(fromFile), reason: f.path);
      expect(
        xml,
        contains('run_configuration_name="git describe"'),
        reason: f.path,
      );
    }
  });

  test('the tool writes GIT_DESCRIBE from git', () {
    // `dart` is a batch file on Windows, which only a shell runs.
    final result = Process.runSync('dart', [
      'tool/git_describe.dart',
    ], runInShell: true);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    final written =
        jsonDecode(File('build/git_describe.json').readAsStringSync()) as Map;
    final git = Process.runSync('git', [
      'describe',
      '--tags',
      '--always',
      '--dirty',
    ]);
    expect(written.keys, ['GIT_DESCRIBE']);
    if (git.exitCode == 0) {
      expect(written['GIT_DESCRIBE'], (git.stdout as String).trim());
    }
  });
}

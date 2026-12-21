import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

import '../../tool/git_describe.dart' show branchOf;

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

  test('the tool writes GIT_DESCRIBE and GIT_BRANCH from git', () {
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
    expect(written.keys, ['GIT_DESCRIBE', 'GIT_BRANCH']);
    if (git.exitCode == 0) {
      expect(written['GIT_DESCRIBE'], (git.stdout as String).trim());
    }
    final branch = Process.runSync('git', ['branch', '--show-current']);
    final checkedOut = (branch.stdout as String).trim();
    // CI's pull request runs are on a merge commit with no branch.
    if (branch.exitCode == 0 && checkedOut.isNotEmpty) {
      expect(written['GIT_BRANCH'], checkedOut);
    }
  });

  // #567: About says whether a build is from main or a working branch.
  test('the branch is the one checked out, else the pull request\'s', () {
    const pr = {'GITHUB_HEAD_REF': 'feat-567-about-shows-branch'};
    expect(branchOf('main', pr), 'main');
    expect(branchOf('', pr), 'feat-567-about-shows-branch');
    // A push's run has no head ref: GitHub sets it empty.
    expect(branchOf('main', {'GITHUB_HEAD_REF': ''}), 'main');
    // A tag checked out for a release has no branch.
    expect(branchOf('', {'GITHUB_HEAD_REF': ''}), '');
    expect(branchOf('', {}), '');
  });

  /// The steps of [job] in the workflow at [path].
  List<Map> steps(String path, String job) =>
      ((((loadYaml(File(path).readAsStringSync()) as Map)['jobs'] as Map)[job]
                  as Map)['steps']
              as List)
          .cast<Map>();

  /// That [steps] fetch the tags, write the file and build with it.
  void expectDescribed(List<Map> steps, String path) {
    final checkout = steps.firstWhere(
      (s) => '${s['uses']}'.startsWith('actions/checkout'),
    );
    expect((checkout['with'] as Map)['fetch-depth'], 0, reason: path);
    final runs = [for (final s in steps) '${s['run'] ?? ''}'];
    final describe = runs.indexWhere((r) => r.contains('tool/git_describe'));
    final build = runs.indexWhere((r) => r.contains('flutter build web'));
    expect(describe, isNonNegative, reason: path);
    expect(build, greaterThan(describe), reason: path);
    expect(runs[build], contains(fromFile), reason: path);
  }

  test('the web demo builds show the commit they are from', () {
    expectDescribed(steps('.github/workflows/ci.yml', 'web'), 'ci.yml');
    expectDescribed(
      steps('.github/workflows/web-demo.yml', 'deploy'),
      'web-demo.yml',
    );
  });

  // CI deploys a push to main before the release's tag exists, so the demo
  // showed `1.1.0 (v1.0.0-73-gbe90eb8)` after v1.1.0 was published.
  test('publishing a release deploys the demo again, from main', () {
    const path = '.github/workflows/web-demo.yml';
    final workflow = loadYaml(File(path).readAsStringSync()) as Map;
    final on = workflow['on'] as Map;
    expect((on['release'] as Map)['types'], ['published']);
    expect(on.containsKey('workflow_dispatch'), isTrue);
    final checkout = steps(
      path,
      'deploy',
    ).firstWhere((s) => '${s['uses']}'.startsWith('actions/checkout'));
    // Not the tag: a release of an older commit must not roll the demo back.
    expect(
      (checkout['with'] as Map)['ref'],
      r'${{ github.event.repository.default_branch }}',
    );
  });
}

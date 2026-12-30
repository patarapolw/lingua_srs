import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The scripts in `tool/` run with plain `dart`, which has no Flutter: an
/// import of it anywhere in the app's code they use stops them. A deploy only
/// runs some when their source has changed, so it would show much later.
void main() {
  final directive = RegExp(
    r'''^(?:import|export|part)\s+['"]([^'"]+)['"]''',
    multiLine: true,
  );

  /// The way from [file] to an import of Flutter, or null.
  List<String>? wayToFlutter(File file, Set<String> seen) {
    if (!seen.add(file.absolute.uri.normalizePath().path)) return null;
    for (final match in directive.allMatches(file.readAsStringSync())) {
      final uri = match[1]!;
      if (uri == 'dart:ui' || uri.startsWith('package:flutter')) {
        return [file.path, uri];
      }
      const app = 'package:lingua_srs/';
      final next = uri.startsWith(app)
          ? File('lib/${uri.substring(app.length)}')
          : uri.contains(':')
          ? null
          : File.fromUri(file.uri.resolve(uri));
      if (next == null) continue;
      if (wayToFlutter(next, seen) case final way?) return [file.path, ...way];
    }
    return null;
  }

  // device_checks run in the app, with `flutter drive`.
  final tools = [
    for (final entity in Directory('tool').listSync(recursive: true))
      if (entity is File &&
          entity.path.endsWith('.dart') &&
          !entity.path.contains('device_checks'))
        entity,
  ];

  test('there are tools to check', () => expect(tools, isNotEmpty));

  for (final tool in tools) {
    test('${tool.path} needs no Flutter', () {
      expect(wayToFlutter(tool, {}), isNull);
    });
  }
}

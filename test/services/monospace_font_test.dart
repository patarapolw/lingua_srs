import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/monospace_font.dart';

void main() {
  late List<Uri> fetched;
  late Map<String, Uint8List> registered;
  setUp(() {
    fetched = [];
    registered = {};
  });

  Future<void> load({required bool enabled, bool offline = false}) =>
      MonospaceFont.load(
        enabled: enabled,
        fetch: (url) async {
          fetched.add(url);
          if (offline) throw 'offline';
          return Uint8List(4);
        },
        register: (family, bytes) async => registered[family] = bytes,
      );

  test('on the web, registers the font under the name code asks for', () async {
    await load(enabled: true);
    expect(fetched, [MonospaceFont.url]);
    expect(registered.keys, ['monospace']);
  });

  test('off the web, leaves code to the system\'s font', () async {
    await load(enabled: false);
    expect(fetched, isEmpty);
    expect(registered, isEmpty);
  });

  test('a failed download is no error', () async {
    await load(enabled: true, offline: true);
    expect(registered, isEmpty);
  });
}

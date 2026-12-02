// Runs in a browser: `flutter test --platform chrome
// test/services/storage/indexed_db_preferences_store_test.dart`. The VM run skips it.
@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/storage/indexed_db_preferences_store.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:web/web.dart' as web;

void main() {
  var databases = 0;
  late String name;
  final opened = <IndexedDbPreferencesStore>[];

  IndexedDbPreferencesStore store([SharedPreferencesStorePlatform? legacy]) {
    final store = IndexedDbPreferencesStore(
      legacy: legacy ?? InMemorySharedPreferencesStore.empty(),
      databaseName: name,
    );
    opened.add(store);
    return store;
  }

  setUp(() => name = 'lingua_srs_test_${databases++}');

  tearDown(() async {
    for (final store in opened) {
      await store.close();
    }
    opened.clear();
    final deleted = Completer<void>();
    web.window.indexedDB.deleteDatabase(name).onsuccess = ((
      web.Event _,
    ) => deleted.complete()).toJS;
    await deleted.future;
  });

  test('keeps a value larger than localStorage allows', () async {
    // localStorage allows about five million characters per site.
    final lessons = 'x' * 20000000;
    await store().setValue('String', 'flutter.lessons', lessons);

    final values = await store().getAll();
    expect((values['flutter.lessons']! as String).length, lessons.length);
  });

  test('keeps each type', () async {
    final first = store();
    await first.setValue('String', 'flutter.s', 'text');
    await first.setValue('Bool', 'flutter.b', true);
    await first.setValue('Int', 'flutter.i', 3);
    await first.setValue('Double', 'flutter.d', 2.5);
    await first.setValue('StringList', 'flutter.l', ['a', 'b']);

    expect(await store().getAll(), {
      'flutter.s': 'text',
      'flutter.b': true,
      'flutter.i': 3,
      'flutter.d': 2.5,
      'flutter.l': ['a', 'b'],
    });
  });

  test('removes and clears', () async {
    final first = store();
    await first.setValue('String', 'flutter.a', 'a');
    await first.setValue('String', 'flutter.b', 'b');
    await first.setValue('String', 'other.c', 'c');
    await first.remove('flutter.a');
    await first.clear();

    expect(await store().getAllWithPrefix(''), {'other.c': 'c'});
  });

  test('moves the values kept in localStorage', () async {
    final legacy = InMemorySharedPreferencesStore.withData({
      'flutter.lessons': '[]',
      'flutter.count': 4,
    });

    expect(await store(legacy).getAll(), {
      'flutter.lessons': '[]',
      'flutter.count': 4,
    });
    // Read back from IndexedDB, not from localStorage.
    expect(await store().getAll(), {
      'flutter.lessons': '[]',
      'flutter.count': 4,
    });
  });
}

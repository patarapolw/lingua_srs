import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:web/web.dart' as web;

/// Puts [IndexedDbPreferencesStore] in front of the plugin's store.
void installWebPreferencesStore() {
  SharedPreferencesStorePlatform.instance = IndexedDbPreferencesStore(
    legacy: SharedPreferencesStorePlatform.instance,
  );
}

/// The preferences store on the web.
///
/// The plugin keeps preferences in localStorage, which a browser caps at
/// about five million characters per site. The app keeps its lessons,
/// vocabulary and sentences in preferences, and a real backup holds about 25
/// million, so restoring one failed with a QuotaExceededError (#277).
///
/// This store keeps each preference as one IndexedDB record, which browsers
/// allow far more room. It reads every record once, like the plugin, and
/// writes only the record that changed. Each value is stored with its type,
/// since a JavaScript number does not say whether it was an int or a double.
class IndexedDbPreferencesStore extends SharedPreferencesStorePlatform {
  IndexedDbPreferencesStore({
    required this.legacy,
    this.databaseName = 'lingua_srs',
  });

  /// The plugin's localStorage store, read once to move its values here.
  final SharedPreferencesStorePlatform legacy;

  final String databaseName;

  static const _storeName = 'preferences';

  Future<web.IDBDatabase>? _opened;
  Future<web.IDBDatabase> get _database => _opened ??= _open();

  Future<Map<String, Object>>? _loaded;
  Future<Map<String, Object>> get _values => _loaded ??= _load();

  /// Closes the database, so a test can delete it.
  @visibleForTesting
  Future<void> close() async => (await _database).close();

  Future<web.IDBDatabase> _open() {
    final request = web.window.indexedDB.open(databaseName, 1);
    request.onupgradeneeded = ((web.Event _) {
      (request.result as web.IDBDatabase).createObjectStore(_storeName);
    }).toJS;
    return _result(request).then((db) => db as web.IDBDatabase);
  }

  Future<Map<String, Object>> _load() async {
    final db = await _database;
    final store = db
        .transaction(_storeName.toJS, 'readonly')
        .objectStore(_storeName);
    // Both are made before either is awaited, so the transaction stays open.
    final keysRequest = store.getAllKeys();
    final recordsRequest = store.getAll();
    final keys = (await _result(keysRequest) as JSArray<JSString>).toDart;
    final records = (await _result(recordsRequest) as JSArray<JSArray>).toDart;
    if (keys.isEmpty) return _migrate();
    return {
      for (var i = 0; i < keys.length; i++) keys[i].toDart: _decode(records[i]),
    };
  }

  /// Moves the values the plugin kept in localStorage here, the first time
  /// the IndexedDB database is empty, and returns them.
  Future<Map<String, Object>> _migrate() async {
    final everything = PreferencesFilter(prefix: '');
    final values = await legacy.getAllWithParameters(
      GetAllParameters(filter: everything),
    );
    if (values.isEmpty) return values;
    try {
      await _putAll(values);
    } catch (error) {
      // Keep localStorage and use its values; the next start tries again.
      debugPrint('Moving preferences to IndexedDB failed: $error');
      return values;
    }
    // Only once IndexedDB has them all, so a failed copy loses nothing.
    await legacy.clearWithParameters(ClearParameters(filter: everything));
    return values;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    final values = await _values;
    final old = values[key];
    // A review saves lessons and sentences again unchanged.
    if (old == value ||
        (old is List && value is List && listEquals(old, value))) {
      return true;
    }
    values[key] = value;
    await _write((store) => store.put(_encode(valueType, value), key.toJS));
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    (await _values).remove(key);
    await _write((store) => store.delete(key.toJS));
    return true;
  }

  @override
  Future<bool> clear() => clearWithPrefix('flutter.');

  @override
  Future<bool> clearWithPrefix(String prefix) => clearWithParameters(
    ClearParameters(filter: PreferencesFilter(prefix: prefix)),
  );

  @override
  Future<bool> clearWithParameters(ClearParameters parameters) async {
    final values = await _values;
    final removed = values.keys.where(_matches(parameters.filter)).toList();
    if (removed.isEmpty) return true;
    removed.forEach(values.remove);
    await _write((store) {
      for (final key in removed) {
        store.delete(key.toJS);
      }
    });
    return true;
  }

  @override
  Future<Map<String, Object>> getAll() => getAllWithPrefix('flutter.');

  @override
  Future<Map<String, Object>> getAllWithPrefix(String prefix) =>
      getAllWithParameters(
        GetAllParameters(filter: PreferencesFilter(prefix: prefix)),
      );

  @override
  Future<Map<String, Object>> getAllWithParameters(
    GetAllParameters parameters,
  ) async {
    final values = await _values;
    return {
      for (final key in values.keys.where(_matches(parameters.filter)))
        key: values[key]!,
    };
  }

  static bool Function(String) _matches(PreferencesFilter filter) =>
      (key) =>
          key.startsWith(filter.prefix) &&
          (filter.allowList?.contains(key) ?? true);

  /// Writes every value in [values] in one transaction.
  Future<void> _putAll(Map<String, Object> values) => _write((store) {
    for (final entry in values.entries) {
      store.put(_encode(_typeOf(entry.value), entry.value), entry.key.toJS);
    }
  });

  /// Runs [change] in a read-write transaction and completes when the
  /// browser has stored it, or fails with the browser's reason, such as
  /// running out of room.
  Future<void> _write(void Function(web.IDBObjectStore store) change) async {
    final transaction = (await _database).transaction(
      _storeName.toJS,
      'readwrite',
    );
    final done = Completer<void>();
    transaction.oncomplete = ((web.Event _) => done.complete()).toJS;
    void fail(web.Event _) {
      if (!done.isCompleted) {
        done.completeError(_error(transaction.error, 'Saving failed'));
      }
    }

    transaction.onerror = fail.toJS;
    transaction.onabort = fail.toJS;
    change(transaction.objectStore(_storeName));
    return done.future;
  }

  static Future<JSAny?> _result(web.IDBRequest request) {
    final done = Completer<JSAny?>();
    request.onsuccess = ((web.Event _) => done.complete(request.result)).toJS;
    request.onerror = ((web.Event _) => done.completeError(
      _error(request.error, 'Reading failed'),
    )).toJS;
    return done.future;
  }

  static Exception _error(web.DOMException? error, String fallback) =>
      Exception(error == null ? fallback : '${error.name}: ${error.message}');

  static String _typeOf(Object value) => switch (value) {
    String() => 'String',
    bool() => 'Bool',
    int() => 'Int',
    double() => 'Double',
    _ => 'StringList',
  };

  /// A `[type, value]` record.
  static JSArray _encode(String valueType, Object value) => [
    valueType.toJS,
    switch (value) {
      String() => value.toJS,
      bool() => value.toJS,
      num() => value.toJS,
      List() => [for (final item in value) (item as String).toJS].toJS,
      _ => throw ArgumentError.value(value, 'value', 'Not a preference'),
    },
  ].toJS;

  static Object _decode(JSArray record) {
    final [type, value] = record.toDart;
    return switch ((type as JSString).toDart) {
      'String' => (value as JSString).toDart,
      'Bool' => (value as JSBoolean).toDart,
      'Int' => (value as JSNumber).toDartInt,
      'Double' => (value as JSNumber).toDartDouble,
      _ => [
        for (final item in (value as JSArray<JSString>).toDart) item.toDart,
      ],
    };
  }
}

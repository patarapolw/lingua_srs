import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'library_records.dart';

/// Opens the library's records in the IndexedDB database [name], making its
/// stores the first time.
Future<LibraryRecords> openIndexedDbLibraryRecords(String name) async {
  final request = web.window.indexedDB.open(name, 1);
  request.onupgradeneeded = ((web.Event _) {
    final db = request.result as web.IDBDatabase;
    for (final store in LibraryRecords.stores) {
      if (!db.objectStoreNames.contains(store)) db.createObjectStore(store);
    }
  }).toJS;
  return IndexedDbLibraryRecords._(await _result(request) as web.IDBDatabase);
}

/// Deletes the IndexedDB database [name], for tests.
Future<void> deleteIndexedDbLibraryRecords(String name) async {
  await _result(web.window.indexedDB.deleteDatabase(name));
}

/// The library's records on the web, straight in IndexedDB (#486): an object
/// store per kind of record, each record the JSON text of its value. A save
/// writes its changes as plain puts and deletes in one transaction, all
/// asked for at once. sembast_web, tried first, kept a log of entries,
/// looking up and replacing each record's entry one batch at a time, which
/// took about 2 ms a record: 15 s to import 3000 words.
///
/// Each store is read once, the first time it is asked for, and kept in
/// memory, decoded, so a save compares with what it holds rather than read
/// and decode every record again. Only this page writes the database: a
/// second tab of the demo would not see this one's saves until it reloads,
/// as with the preferences before.
class IndexedDbLibraryRecords implements LibraryRecords {
  IndexedDbLibraryRecords._(this._db);

  final web.IDBDatabase _db;
  final _kept = <String, Map<String, Object?>>{};

  @override
  Future<Map<String, Object?>> all(String store) async =>
      Map.of(_kept[store] ??= await _readAll(store));

  Future<Map<String, Object?>> _readAll(String store) async {
    final objects = _db.transaction(store.toJS, 'readonly').objectStore(store);
    // Both are asked for before either is awaited, so the transaction
    // stays open for the second.
    final keysRequest = objects.getAllKeys();
    final valuesRequest = objects.getAll();
    final keys = (await _result(keysRequest) as JSArray<JSString>).toDart;
    final values = (await _result(valuesRequest) as JSArray<JSString>).toDart;
    return {
      for (var i = 0; i < keys.length; i++)
        keys[i].toDart: jsonDecode(values[i].toDart),
    };
  }

  @override
  Future<Object?> get(String store, String key) async {
    final kept = _kept[store];
    if (kept != null) return kept[key];
    final value = await _result(
      _db.transaction(store.toJS, 'readonly').objectStore(store).get(key.toJS),
    );
    return value == null ? null : jsonDecode((value as JSString).toDart);
  }

  @override
  Future<void> commit({
    List<String> clears = const [],
    List<(String, String)> deletes = const [],
    List<(String, String, Object?)> puts = const [],
  }) {
    final stores = {
      ...clears,
      for (final (store, _) in deletes) store,
      for (final (store, _, _) in puts) store,
    };
    if (stores.isEmpty) return Future.value();
    final transaction = _db.transaction(
      [for (final store in stores) store.toJS].toJS,
      'readwrite',
    );
    final done = Completer<void>();
    transaction.oncomplete = ((web.Event _) {
      // Kept once IndexedDB has them, so a failed save leaves what it had.
      for (final store in clears) {
        _kept[store]?.clear();
      }
      for (final (store, key) in deletes) {
        _kept[store]?.remove(key);
      }
      for (final (store, key, value) in puts) {
        _kept[store]?[key] = value;
      }
      done.complete();
    }).toJS;
    void fail(web.Event _) {
      if (!done.isCompleted) {
        done.completeError(_error(transaction.error, 'Saving failed'));
      }
    }

    transaction.onerror = fail.toJS;
    transaction.onabort = fail.toJS;
    // Every request is made now, before anything is awaited: the browser
    // ends a transaction once it has none left to run.
    for (final store in clears) {
      transaction.objectStore(store).clear();
    }
    for (final (store, key) in deletes) {
      transaction.objectStore(store).delete(key.toJS);
    }
    for (final (store, key, value) in puts) {
      transaction.objectStore(store).put(jsonEncode(value).toJS, key.toJS);
    }
    return done.future;
  }

  @override
  Future<void> close() async => _db.close();
}

Future<JSAny?> _result(web.IDBRequest request) {
  final done = Completer<JSAny?>();
  request.onsuccess = ((web.Event _) => done.complete(request.result)).toJS;
  request.onerror = ((web.Event _) => done.completeError(
    _error(request.error, 'Reading failed'),
  )).toJS;
  return done.future;
}

Exception _error(web.DOMException? error, String fallback) =>
    Exception(error == null ? fallback : '${error.name}: ${error.message}');

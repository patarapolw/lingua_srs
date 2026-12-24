/// Where the web demo keeps a downloaded dictionary: an IndexedDB database
/// of its own, apart from the library's, which stays until it is removed or
/// the browser's data for the site is cleared.
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// The address its files are downloaded from: the page's own site, as a
/// browser lets a page read files of another only if that site says so.
Uri dictionarySource() => Uri.base.resolve('dictionaries/');

const _database = 'lingua_srs_dictionaries';
const _files = 'files';

Future<JSAny?> _done(web.IDBRequest request) {
  final done = Completer<JSAny?>();
  request.onsuccess = ((web.Event _) => done.complete(request.result)).toJS;
  request.onerror = ((web.Event _) => done.completeError(
    Exception(request.error?.message ?? 'The browser\'s storage failed.'),
  )).toJS;
  return done.future;
}

Future<T> _withFiles<T>(
  String mode,
  Future<T> Function(web.IDBObjectStore files) use,
) async {
  final open = web.window.indexedDB.open(_database, 1);
  open.onupgradeneeded = ((web.Event _) {
    (open.result as web.IDBDatabase).createObjectStore(_files);
  }).toJS;
  final database = await _done(open) as web.IDBDatabase;
  try {
    final transaction = database.transaction(_files.toJS, mode);
    final ended = Completer<void>();
    void fail(web.Event _) {
      if (ended.isCompleted) return;
      // A full disk shows here, not on the request.
      ended.completeError(
        Exception(
          transaction.error?.message ?? 'The browser\'s storage failed.',
        ),
      );
    }

    transaction.oncomplete = ((web.Event _) => ended.complete()).toJS;
    transaction.onerror = fail.toJS;
    transaction.onabort = fail.toJS;
    final (result, _) = await (
      use(transaction.objectStore(_files)),
      ended.future,
    ).wait;
    return result;
  } finally {
    database.close();
  }
}

/// The kept file [name], or null when there is none.
Future<Uint8List?> readDictionary(String name) =>
    _withFiles('readonly', (files) async {
      final value = await _done(files.get(name.toJS));
      return (value as JSUint8Array?)?.toDart;
    });

Future<void> writeDictionary(String name, Uint8List bytes) =>
    _withFiles('readwrite', (files) => _done(files.put(bytes.toJS, name.toJS)));

Future<void> deleteDictionary(String name) =>
    _withFiles('readwrite', (files) => _done(files.delete(name.toJS)));

/// Unzips with the browser's own code, which doesn't hold up the page.
Future<Uint8List> gunzip(Uint8List bytes) async {
  final gzip = web.DecompressionStream('gzip');
  final unzipped = web.Blob([bytes.toJS].toJS).stream().pipeThrough(
    web.ReadableWritablePair(readable: gzip.readable, writable: gzip.writable),
  );
  final buffer = await web.Response(unzipped).arrayBuffer().toDart;
  return buffer.toDart.asUint8List();
}

/// The web has no isolates: [work] runs here, and pauses by itself.
Future<T> inBackground<T>(Future<T> Function() work) => work();

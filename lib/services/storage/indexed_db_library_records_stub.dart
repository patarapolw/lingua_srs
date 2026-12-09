import 'library_records.dart';

/// The library's records are in IndexedDB only on the web.
Future<LibraryRecords> openIndexedDbLibraryRecords(String name) =>
    throw UnsupportedError('IndexedDB is only on the web.');

/// The library's records are in IndexedDB only on the web.
Future<void> deleteIndexedDbLibraryRecords(String name) =>
    throw UnsupportedError('IndexedDB is only on the web.');

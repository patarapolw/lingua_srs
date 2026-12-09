// The IndexedDB records need package:web, which only compiles for the web.
export 'indexed_db_library_records_stub.dart'
    if (dart.library.js_interop) 'indexed_db_library_records.dart';

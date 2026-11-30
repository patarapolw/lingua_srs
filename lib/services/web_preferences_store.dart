// The IndexedDB store needs package:web, which only compiles for the web.
export 'web_preferences_store_stub.dart'
    if (dart.library.js_interop) 'indexed_db_preferences_store.dart';

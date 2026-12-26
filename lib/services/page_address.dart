/// Changes the address the browser shows, for the web demo. The apps have
/// none, so there it does nothing.
library;

// package:web only compiles for the web.
export 'page_address_stub.dart'
    if (dart.library.js_interop) 'page_address_web.dart';

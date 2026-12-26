/// Makes the web engine decode each font once, so that the demo's many font
/// slices load quickly. The apps have no such engine, so there it does
/// nothing.
library;

// dart:js_interop only compiles for the web.
export 'typeface_cache_stub.dart'
    if (dart.library.js_interop) 'typeface_cache_web.dart';

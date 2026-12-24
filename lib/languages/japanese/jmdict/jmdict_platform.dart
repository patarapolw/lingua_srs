/// What JMdict needs of the platform: where to download it from, where to
/// keep it, unzipping, and work off the UI.
library;

export 'jmdict_platform_io.dart'
    if (dart.library.js_interop) 'jmdict_platform_web.dart';

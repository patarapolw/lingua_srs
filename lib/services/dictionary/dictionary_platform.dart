/// What a downloaded dictionary (JMdict, krdict) needs of the platform:
/// where to download it from, where to keep it, unzipping, and work off the
/// UI.
library;

export 'dictionary_platform_io.dart'
    if (dart.library.js_interop) 'dictionary_platform_web.dart';

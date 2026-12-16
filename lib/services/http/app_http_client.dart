/// Runs the app with HTTPS that works on a fresh Windows PC (#543).
///
/// Off Windows, and on the web, [runWithAppHttpClient] just runs its body.
library;

export 'app_http_client_stub.dart'
    if (dart.library.ffi) 'app_http_client_io.dart';

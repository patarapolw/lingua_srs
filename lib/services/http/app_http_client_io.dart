/// [runWithAppHttpClient] for platforms with `dart:io`: on Windows, every
/// HTTPS request lets Windows fetch a missing root certificate and tries
/// again (#543).
library;

import 'dart:io';
import 'dart:isolate';

import 'package:http/http.dart' as http;

import 'root_warming_client.dart';
import 'windows_root_warmup.dart';

/// Runs [body], the whole of `main`, and returns what it returns, so that on
/// Windows:
///
/// - each `http.Client()` and `http.get` in it is a [RootWarmingClient],
///   through `package:http`'s [http.runWithClient], so code that makes its
///   own client needs no change;
/// - each `HttpClient` (`Image.network`'s too) gets [RootTrust.context],
///   the Windows roots as of the last warm-up, and reports the certificates
///   TLS rejects, through [HttpOverrides.global].
///
/// Elsewhere it just runs [body]: macOS, Linux, Android and iOS verify
/// against roots that are all on the device. [windows] overrides the platform
/// check, for tests.
R runWithAppHttpClient<R>(R Function() body, {bool? windows}) {
  if (!(windows ?? Platform.isWindows)) return body();
  final trust = RootTrust(
    warmRoot: (certificate) =>
        Isolate.run(() => warmWindowsRootFor(certificate)),
  );
  HttpOverrides.global = _RootTrustOverrides(trust);
  return http.runWithClient(body, () => RootWarmingClient(trust));
}

class _RootTrustOverrides extends HttpOverrides {
  _RootTrustOverrides(this._trust);

  final RootTrust _trust;

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context ?? _trust.context)
        ..badCertificateCallback = _trust.reject;
}

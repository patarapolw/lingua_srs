/// An HTTP client that, when TLS rejects a server, lets Windows fetch the
/// root certificate it's missing and sends the request again (#543).
///
/// [RootTrust] holds the [SecurityContext] every `HttpClient` gets, notes the
/// certificates TLS rejects, and builds a new context once Windows has fetched
/// what they were missing: Dart reads the roots of the Windows store only when
/// a context is made, so the old one never sees a root fetched after it.
/// [RootWarmingClient] sends a request again once, on that new context.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// Runs Windows' chain building for a DER certificate off the UI isolate;
/// see `warmWindowsRootFor`.
typedef WarmRoot = Future<bool> Function(Uint8List certificate);

/// The roots the app's TLS trusts, refreshed after Windows fetches one.
class RootTrust {
  RootTrust({required this._warmRoot, SecurityContext Function()? newContext})
    : _newContext =
          newContext ?? (() => SecurityContext(withTrustedRoots: true)) {
    _context = _newContext();
  }

  final WarmRoot _warmRoot;
  final SecurityContext Function() _newContext;
  late SecurityContext _context;
  int _generation = 0;

  /// One warm-up per certificate, kept for the session, so a server Windows
  /// can't vouch for either costs a chain build only once.
  final Map<String, Future<void>> _warmUps = {};

  /// The context for new `HttpClient`s: the Windows roots as of the last
  /// warm-up.
  SecurityContext get context => _context;

  /// Goes up each time [context] is replaced.
  int get generation => _generation;

  /// For `HttpClient.badCertificateCallback`: notes a certificate TLS
  /// rejected and starts Windows' warm-up for it. Returns false, so the
  /// connection still fails: Dart's own check is the one that decides.
  bool reject(X509Certificate certificate, String host, int port) {
    noteRejected(certificate.der);
    return false;
  }

  /// Starts the warm-up for a rejected DER certificate, once per
  /// certificate.
  void noteRejected(Uint8List certificate) {
    _warmUps.putIfAbsent(base64.encode(certificate), () async {
      try {
        if (!await _warmRoot(certificate)) return;
      } catch (_) {
        return;
      }
      _context = _newContext();
      _generation++;
    });
  }

  /// Completes when every warm-up started so far has finished.
  Future<void> settled() => Future.wait(_warmUps.values.toList());
}

/// Sends requests through an [IOClient] on [RootTrust.context], and sends a
/// request again once when TLS rejected the server and Windows fetched a
/// root since it was sent.
class RootWarmingClient extends http.BaseClient {
  RootWarmingClient(this._trust, {http.Client Function()? newInner})
    : _newInner =
          newInner ??
          (() => IOClient(
            HttpClient(context: _trust.context)
              ..badCertificateCallback = _trust.reject,
          )) {
    _openInner();
  }

  final RootTrust _trust;
  final http.Client Function() _newInner;
  late http.Client _inner;
  late int _innerGeneration;

  void _openInner() {
    _innerGeneration = _trust.generation;
    _inner = _newInner();
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (_innerGeneration != _trust.generation) {
      _inner.close();
      _openInner();
    }
    // The body is read once, so that a retry can send it again.
    final body = await request.finalize().toBytes();
    final sentOn = _innerGeneration;
    try {
      return await _inner.send(_copy(request, body));
    } on HandshakeException {
      await _trust.settled();
      if (_trust.generation == sentOn) rethrow;
      if (_innerGeneration != _trust.generation) {
        _inner.close();
        _openInner();
      }
      return _inner.send(_copy(request, body));
    }
  }

  static http.Request _copy(http.BaseRequest request, Uint8List body) =>
      http.Request(request.method, request.url)
        ..headers.addAll(request.headers)
        ..followRedirects = request.followRedirects
        ..maxRedirects = request.maxRedirects
        ..persistentConnection = request.persistentConnection
        ..bodyBytes = body;

  @override
  void close() => _inner.close();
}

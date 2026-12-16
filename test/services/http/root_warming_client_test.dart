import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:lingua_srs/services/http/root_warming_client.dart';

/// Stands in for an IOClient: [handle] answers each request, and may note a
/// rejected certificate and throw, as TLS does for a missing root.
class _FakeInner extends http.BaseClient {
  _FakeInner(this.handle);

  final Future<http.StreamedResponse> Function(http.BaseRequest request) handle;
  bool closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      handle(request);

  @override
  void close() => closed = true;
}

http.StreamedResponse _ok([String body = 'ok']) =>
    http.StreamedResponse(Stream.value(utf8.encode(body)), 200);

final _certificate = Uint8List.fromList([1, 2, 3]);
final _otherCertificate = Uint8List.fromList([4, 5, 6]);

void main() {
  late int warmUps;
  late int contexts;
  late bool warmSucceeds;

  RootTrust newTrust({Future<bool> Function(Uint8List)? warmRoot}) => RootTrust(
    warmRoot:
        warmRoot ??
        (certificate) async {
          warmUps++;
          return warmSucceeds;
        },
    newContext: () {
      contexts++;
      return SecurityContext(withTrustedRoots: false);
    },
  );

  setUp(() {
    warmUps = 0;
    contexts = 0;
    warmSucceeds = true;
  });

  test('sends a request again, whole, once Windows fetched the root', () async {
    final trust = newTrust();
    final inners = <_FakeInner>[];
    final seen = <http.BaseRequest>[];
    final bodies = <String>[];
    final client = RootWarmingClient(
      trust,
      newInner: () {
        final first = inners.isEmpty;
        final inner = _FakeInner((request) async {
          seen.add(request);
          bodies.add(utf8.decode(await request.finalize().toBytes()));
          if (first) {
            trust.noteRejected(_certificate);
            throw const HandshakeException('CERTIFICATE_VERIFY_FAILED');
          }
          return _ok('second');
        });
        inners.add(inner);
        return inner;
      },
    );

    final response = await client.post(
      Uri.parse('https://example.com/api'),
      headers: {'Authorization': 'Bearer t'},
      body: 'hello',
    );

    expect(response.body, 'second');
    expect(warmUps, 1);
    // One context when the trust was made, one after the warm-up.
    expect(contexts, 2);
    expect(trust.generation, 1);
    expect(inners, hasLength(2));
    expect(inners.first.closed, isTrue);
    expect(seen.map((r) => r.method), ['POST', 'POST']);
    expect(seen.last.url, Uri.parse('https://example.com/api'));
    expect(seen.last.headers['Authorization'], 'Bearer t');
    expect(bodies, ['hello', 'hello']);
  });

  test('rethrows a handshake error when no certificate was rejected', () async {
    final trust = newTrust();
    var sends = 0;
    final client = RootWarmingClient(
      trust,
      newInner: () => _FakeInner((request) async {
        sends++;
        throw const HandshakeException('connection reset');
      }),
    );

    await expectLater(
      client.get(Uri.parse('https://example.com/')),
      throwsA(isA<HandshakeException>()),
    );
    expect(sends, 1);
    expect(warmUps, 0);
  });

  test('rethrows when Windows could not build the chain', () async {
    warmSucceeds = false;
    final trust = newTrust();
    var sends = 0;
    final client = RootWarmingClient(
      trust,
      newInner: () => _FakeInner((request) async {
        sends++;
        trust.noteRejected(_certificate);
        throw const HandshakeException('CERTIFICATE_VERIFY_FAILED');
      }),
    );

    await expectLater(
      client.get(Uri.parse('https://example.com/')),
      throwsA(isA<HandshakeException>()),
    );
    expect(sends, 1);
    expect(warmUps, 1);
    expect(trust.generation, 0);
  });

  test('rethrows when the warm-up itself fails', () async {
    final trust = newTrust(
      warmRoot: (certificate) async => throw StateError('no crypt32'),
    );
    final client = RootWarmingClient(
      trust,
      newInner: () => _FakeInner((request) async {
        trust.noteRejected(_certificate);
        throw const HandshakeException('CERTIFICATE_VERIFY_FAILED');
      }),
    );

    await expectLater(
      client.get(Uri.parse('https://example.com/')),
      throwsA(isA<HandshakeException>()),
    );
    expect(trust.generation, 0);
  });

  test(
    'warms a certificate once: a server still rejected fails at once',
    () async {
      final trust = newTrust();
      var sends = 0;
      final client = RootWarmingClient(
        trust,
        newInner: () => _FakeInner((request) async {
          sends++;
          trust.noteRejected(_certificate);
          throw const HandshakeException('CERTIFICATE_VERIFY_FAILED');
        }),
      );

      // First request: warm-up, a retry on the new context, which fails too.
      await expectLater(
        client.get(Uri.parse('https://example.com/')),
        throwsA(isA<HandshakeException>()),
      );
      expect(sends, 2);
      // Second request: the same certificate isn't warmed again or retried.
      await expectLater(
        client.get(Uri.parse('https://example.com/')),
        throwsA(isA<HandshakeException>()),
      );
      expect(sends, 3);
      expect(warmUps, 1);
    },
  );

  test('a new certificate gets its own warm-up', () async {
    final trust = newTrust();
    trust.noteRejected(_certificate);
    trust.noteRejected(_certificate);
    trust.noteRejected(_otherCertificate);
    await trust.settled();
    expect(warmUps, 2);
    expect(trust.generation, 2);
  });

  test(
    'requests that fail together share one warm-up and both retry',
    () async {
      final warm = Completer<bool>();
      final trust = newTrust(
        warmRoot: (certificate) {
          warmUps++;
          return warm.future;
        },
      );
      final client = RootWarmingClient(
        trust,
        newInner: () {
          final generation = trust.generation;
          return _FakeInner((request) async {
            if (generation == 0) {
              trust.noteRejected(_certificate);
              throw const HandshakeException('CERTIFICATE_VERIFY_FAILED');
            }
            return _ok(request.url.path);
          });
        },
      );

      final first = client.get(Uri.parse('https://example.com/a'));
      final second = client.get(Uri.parse('https://example.com/b'));
      await pumpEventQueue();
      warm.complete(true);

      expect((await first).body, '/a');
      expect((await second).body, '/b');
      expect(warmUps, 1);
    },
  );

  test(
    'a client opened before a warm-up uses the new context next time',
    () async {
      final trust = newTrust();
      final generations = <int>[];
      final client = RootWarmingClient(
        trust,
        newInner: () {
          generations.add(trust.generation);
          return _FakeInner((request) async => _ok());
        },
      );

      await client.get(Uri.parse('https://example.com/'));
      // Another client's request had a root fetched.
      trust.noteRejected(_certificate);
      await trust.settled();
      await client.get(Uri.parse('https://example.com/'));

      expect(generations, [0, 1]);
    },
  );
}

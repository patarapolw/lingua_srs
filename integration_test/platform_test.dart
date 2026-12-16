// Runs on a real desktop build, not in `flutter test`'s host VM, to check what
// unit tests cannot: the OS keychain, on macOS the sandbox entitlements, and on
// Windows the CryptoAPI calls that fetch missing root certificates (#543).
//
//   flutter test integration_test -d macos
//   flutter test integration_test -d linux   # needs an unlocked keyring
//   flutter test integration_test -d windows
//
// CI runs it in .github/workflows/desktop.yml.
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:lingua_srs/services/http/app_http_client.dart';
import 'package:lingua_srs/services/http/windows_root_warmup.dart';
import 'package:lingua_srs/services/storage/secret_storage.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const key = 'lingua_srs_integration_test_secret';
  const storage = PlatformSecretStorage();

  tearDown(() => storage.delete(key));

  test('stores, reads back and deletes a secret in the OS keychain', () async {
    await storage.delete(key);
    expect(await storage.read(key), isNull);

    await storage.write(key, 'first value');
    expect(await storage.read(key), 'first value');

    await storage.write(key, 'second value');
    expect(await storage.read(key), 'second value');

    await storage.delete(key);
    expect(await storage.read(key), isNull);
  });

  test('can make an outgoing HTTPS request', () async {
    // On macOS the app sandbox blocks this without the
    // com.apple.security.network.client entitlement. On Windows it goes
    // through the client that fetches missing roots, as the app's do.
    final response = await runWithAppHttpClient(
      () => http
          .get(Uri.parse('https://example.com/'))
          .timeout(const Duration(seconds: 30)),
    );
    expect(response.statusCode, 200);
  });

  test("Windows builds a server certificate's chain with CryptoAPI", () async {
    final socket = await SecureSocket.connect(
      'example.com',
      443,
      timeout: const Duration(seconds: 30),
    );
    final certificate = socket.peerCertificate!.der;
    socket.destroy();

    expect(await Isolate.run(() => warmWindowsRootFor(certificate)), isTrue);
    // Bytes that aren't a certificate: Windows can't read them.
    expect(warmWindowsRootFor(Uint8List.fromList([1, 2, 3])), isFalse);
  }, skip: !Platform.isWindows);
}

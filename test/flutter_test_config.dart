// Run by `flutter test` before each test file in test/.
import 'dart:async';

import 'package:lingua_srs/services/update/update_check.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  // Tests run as on no released platform, as on Linux CI, whatever the
  // machine: on Windows (#530) every AppProvider would otherwise start an
  // update check, which can end after its test has disposed the provider,
  // and a release would be offered only with a Windows file. Tests of the
  // check set the platform they need (`debugPlatform`, `debugSupported`).
  UpdateCheck.debugPlatform = null;
  await testMain();
}

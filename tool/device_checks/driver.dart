// The host side of `flutter drive` for the checks in this folder: it waits
// for the target to finish and saves its reportData to
// build/integration_response_data.json.
import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver();

// Helpers for the store-screenshot test in integration_test/.
import 'package:flutter/foundation.dart';
import 'package:integration_test/integration_test.dart';

/// First line of the test's `main()`: initialises the binding with an
/// unthrottled `debugPrint`.
///
/// The binding makes the `debugPrint` it finds at start-up the one the test
/// framework reports failures through, and the default one throttles to 12 kB
/// per second, so a red test could end with its failure dump still queued.
/// Synchronous printing has no queue, so nothing can be lost or lag.
IntegrationTestWidgetsFlutterBinding initE2eBinding() {
  debugPrint = debugPrintSynchronously;
  return IntegrationTestWidgetsFlutterBinding.ensureInitialized();
}

/// One machine-readable line; the capture script reads these from logcat.
///
/// `print`, not `debugPrint`: `debugPrint` does not reach logcat in a profile
/// build, so a marker sent through it would never be seen by the runner.
void metric(String name, Object value) =>
    // ignore: avoid_print
    print('E2E_METRIC $name=$value');

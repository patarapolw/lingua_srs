import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/widgets/auto_backup_scheduler.dart';
import 'package:material_ui/material_ui.dart';

class _Host extends ChangeNotifier {
  bool loaded = false;
  int backups = 0;

  void finishLoading() {
    loaded = true;
    notifyListeners();
  }
}

Future<_Host> _pump(WidgetTester tester, {bool loaded = false}) async {
  final host = _Host()..loaded = loaded;
  await tester.pumpWidget(
    AutoBackupScheduler(
      changes: host,
      isLoaded: () => host.loaded,
      backup: () async => host.backups++,
      child: const SizedBox(),
    ),
  );
  await tester.pump();
  return host;
}

void main() {
  testWidgets('asks once the app has loaded', (tester) async {
    final host = await _pump(tester);
    expect(host.backups, 0);
    host.finishLoading();
    await tester.pump();
    expect(host.backups, 1);
    // Later changes are not a reason to ask.
    host.finishLoading();
    await tester.pump();
    expect(host.backups, 1);
  });

  testWidgets('asks when the app goes to the background', (tester) async {
    final host = await _pump(tester, loaded: true);
    expect(host.backups, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    expect(host.backups, 2);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(host.backups, 2);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(host.backups, 2);
  });

  testWidgets('not while loading', (tester) async {
    final host = await _pump(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    expect(host.backups, 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });
}

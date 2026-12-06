// Times frames of the lesson list on the real library, with sync off (#396).
//
// It reads and writes the app's real data, so back it up first and restore
// it after, with windows_data.sh (AGENTS.md, "Automated device checks"):
//
//   tool/device_checks/windows_data.sh backup
//   flutter drive --profile -d windows //     --driver=tool/device_checks/driver.dart //     --target=tool/device_checks/lesson_list_frames.dart
//   tool/device_checks/windows_data.sh restore
//
// The times are printed on a LESSON_LIST_FRAMES line and written to
// build/integration_response_data.json. Run it on main and on a branch,
// restoring in between, to compare the two on the same data.
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lingua_srs/main.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/services/storage/coalescing_preferences_store.dart';
import 'package:lingua_srs/services/storage/timed_preferences_store.dart';
import 'package:lingua_srs/services/sync/sync_engine.dart';
import 'package:lingua_srs/views/lesson/lesson_list_view.dart';
import 'package:lingua_srs/views/study_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// The app's provider with sync turned off.
class _NoSyncProvider extends AppProvider {
  @override
  Future<SyncResult?> syncNow() async => null;

  /// Tells the screens to rebuild, as the end of a sync or an edit does.
  void notifyAsAfterSync() => notifyListeners();
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('lesson list frames on the real library', (tester) async {
    CoalescingPreferencesStore.install();
    TimedPreferencesStore.install();
    final provider = _NoSyncProvider();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppProvider>.value(value: provider),
          ChangeNotifierProvider(create: (_) => AudioService()),
        ],
        child: const LinguaSrsApp(),
      ),
    );
    for (var i = 0; i < 600 && provider.isLoading; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(provider.isLoading, isFalse, reason: 'library never loaded');
    await tester.pumpAndSettle();
    expect(find.byType(LessonListView), findsOneWidget);

    final timings = <FrameTiming>[];
    void collect(List<FrameTiming> frames) => timings.addAll(frames);
    SchedulerBinding.instance.addTimingsCallback(collect);

    /// Times the frame after [change]: build, layout and paint.
    Future<double> timeFrame(void Function() change) async {
      change();
      final stopwatch = Stopwatch()..start();
      await tester.pump();
      return stopwatch.elapsedMicroseconds / 1000;
    }

    final afterNotify = <double>[];
    for (var i = 0; i < 10; i++) {
      afterNotify.add(await timeFrame(provider.notifyAsAfterSync));
      await tester.pump(const Duration(milliseconds: 100));
    }

    // Into a review and back, as after a study session.
    final navigator = Navigator.of(tester.element(find.byType(LessonListView)));
    navigator.push(MaterialPageRoute<void>(builder: (_) => const StudyView()));
    await tester.pumpAndSettle();
    final backFrames = <double>[];
    navigator.pop();
    for (var i = 0; i < 40; i++) {
      final stopwatch = Stopwatch()..start();
      await tester.pump(const Duration(milliseconds: 16));
      backFrames.add(stopwatch.elapsedMicroseconds / 1000);
    }
    await tester.pumpAndSettle();
    afterNotify.add(await timeFrame(provider.notifyAsAfterSync));

    await tester.pump(const Duration(seconds: 1));
    SchedulerBinding.instance.removeTimingsCallback(collect);

    double worst(Iterable<double> ms) => ms.fold(0.0, (a, b) => a > b ? a : b);
    final buildMs = [
      for (final frame in timings) frame.buildDuration.inMicroseconds / 1000,
    ];
    final report = {
      'lessons': provider.activeLessons.length,
      'afterNotifyMs': [for (final ms in afterNotify) ms.toStringAsFixed(1)],
      'worstAfterNotifyMs': worst(afterNotify).toStringAsFixed(1),
      'worstBackFrameMs': worst(backFrames).toStringAsFixed(1),
      'engineFrames': buildMs.length,
      'worstEngineBuildMs': worst(buildMs).toStringAsFixed(1),
    };
    binding.reportData = report;
    debugPrint('LESSON_LIST_FRAMES $report');
  });
}

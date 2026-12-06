// Times frames of a review started on the real library, with sync off
// (#403): opening the study screen as the lesson list's banner does, then
// showing the answer and rating Good on the first few cards.
//
// It reads and writes the app's real data (a rating saves), so back it up
// first and restore it after, with windows_data.sh (AGENTS.md, "Automated
// device checks"):
//
//   tool/device_checks/windows_data.sh backup
//   flutter drive --profile -d windows \
//     --driver=tool/device_checks/driver.dart \
//     --target=tool/device_checks/study_start_frames.dart
//   tool/device_checks/windows_data.sh restore
//
// The times are printed on a STUDY_START_FRAMES line and written to
// build/integration_response_data.json. Run it on main and on a branch,
// restoring in between, to compare the two on the same data. Compare
// worstUiFrameMs, the UI thread's longest frame in each step, read from the
// timeline: what the performance log calls a frame's build. The other times
// include the test's own pumping. It prefetches audio, so it may download
// TTS into the audio cache. With --dart-define=TRACE=true (add
// --endless-trace-buffer) it also saves the timeline, with every widget's
// build, layout and paint, for finding what the time goes on.
import 'dart:developer' show Timeline;

import 'package:flutter/rendering.dart'
    show debugProfileLayoutsEnabled, debugProfilePaintsEnabled;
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
}

/// Whether to record a timeline of the review, with every widget's build:
/// `--dart-define=TRACE=true`.
const _trace = bool.fromEnvironment('TRACE');

/// How many cards the check shows the answer of and rates.
const _cards = 5;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('study screen frames on the real library', (tester) async {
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
    // Audio would play on the device: keep the check quiet.
    if (provider.autoplayAudio) provider.toggleAutoplay();
    await tester.pumpAndSettle();

    /// Milliseconds [run] takes.
    double timed(void Function() run) {
      final stopwatch = Stopwatch()..start();
      run();
      return stopwatch.elapsedMicroseconds / 1000;
    }

    // The queue a review starts with, built before the review opens: the
    // first time, as when a review opens, and then on average.
    final firstQueueMs = timed(provider.getStudyQueue);
    final queueStopwatch = Stopwatch()..start();
    for (var i = 0; i < 10; i++) {
      provider.getStudyQueue();
    }
    final calls = <String, String>{
      'firstQueueMs': firstQueueMs.toStringAsFixed(1),
      'queueMs': (queueStopwatch.elapsedMicroseconds / 10000).toStringAsFixed(
        1,
      ),
    };

    final timings = <FrameTiming>[];
    void collect(List<FrameTiming> frames) => timings.addAll(frames);
    SchedulerBinding.instance.addTimingsCallback(collect);

    /// Pumps frames for [duration], each one timed: build, layout and paint.
    Future<List<double>> frames(Duration duration) async {
      final times = <double>[];
      final end = DateTime.now().add(duration);
      while (DateTime.now().isBefore(end)) {
        final stopwatch = Stopwatch()..start();
        await tester.pump(const Duration(milliseconds: 16));
        times.add(stopwatch.elapsedMicroseconds / 1000);
      }
      return times;
    }

    var openFrames = <double>[];
    final answerFrames = <List<double>>[];
    final rateFrames = <List<double>>[];
    var rated = 0;
    Future<void> review() async {
      // Into a review as from the banner.
      final navigator = Navigator.of(
        tester.element(find.byType(LessonListView)),
      );
      Timeline.instantSync('check: open');
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const StudyView()),
      );
      openFrames = await frames(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      for (; rated < _cards; rated++) {
        final showAnswer = find.textContaining('Show Answer').hitTestable();
        if (showAnswer.evaluate().isEmpty) break;
        Timeline.instantSync('check: show answer $rated');
        await tester.tap(showAnswer);
        answerFrames.add(await frames(const Duration(milliseconds: 500)));
        await tester.pumpAndSettle();
        Timeline.instantSync('check: rate $rated');
        await tester.tap(find.textContaining(RegExp('^Good')).hitTestable());
        rateFrames.add(await frames(const Duration(milliseconds: 500)));
        await tester.pumpAndSettle();
      }
    }

    if (_trace) {
      // Each widget's build, layout and paint on the timeline, saved under
      // "timeline" in the report: slower, so its frame times say less.
      debugProfileBuildsEnabled = true;
      debugProfileLayoutsEnabled = true;
      debugProfilePaintsEnabled = true;
    }
    final timeline = await binding.traceTimeline(
      review,
      streams: _trace ? const ['all'] : const ['Dart', 'Embedder'],
    );
    final events = [
      for (final event in timeline.traceEvents!)
        if (event.json!['ts'] is int) event.json!,
    ];
    final uiFrames = _uiFramesBySteps(events);
    await tester.pump(const Duration(seconds: 1));
    SchedulerBinding.instance.removeTimingsCallback(collect);

    double worst(Iterable<double> ms) => ms.fold(0.0, (a, b) => a > b ? a : b);
    String ms(double value) => value.toStringAsFixed(1);
    final buildMs = [
      for (final frame in timings) frame.buildDuration.inMicroseconds / 1000,
    ];
    final report = {
      if (_trace) 'timeline': timeline.toJson(),
      'lessons': provider.activeLessons.length,
      ...calls,
      // The UI thread's work in each frame, from the timeline: what the
      // performance log calls a frame's build, and what to compare.
      'worstUiFrameMs': {
        for (final MapEntry(:key, :value) in uiFrames.entries)
          key: ms(worst(value)),
      },
      'worstOpenFrameMs': ms(worst(openFrames)),
      'cardsRated': rated,
      'worstAnswerFrameMs': [for (final f in answerFrames) ms(worst(f))],
      'worstRateFrameMs': [for (final f in rateFrames) ms(worst(f))],
      'engineFrames': buildMs.length,
      'engineBuildsOver16Ms': buildMs.where((b) => b > 16).length,
      'worstEngineBuildMs': ms(worst(buildMs)),
    };
    binding.reportData = report;
    debugPrint('STUDY_START_FRAMES ${{...report}..remove('timeline')}');
  });
}

/// The UI thread's frames (`Animator::BeginFrame`) in [events], in
/// milliseconds, by the step of the check they fall in: the steps are the
/// `check: …` marks, with the number of the card dropped.
Map<String, List<double>> _uiFramesBySteps(List<Map<String, dynamic>> events) {
  events.sort((a, b) => (a['ts'] as int).compareTo(b['ts'] as int));
  final frames = <String, List<double>>{};
  var step = 'before';
  final begun = <Object?, int>{};
  for (final event in events) {
    final name = event['name'];
    if (name is String && name.startsWith('check: ')) {
      step = name.substring('check: '.length).replaceAll(RegExp(r' \d+$'), '');
    }
    if (name != 'Animator::BeginFrame') continue;
    final thread = event['tid'];
    if (event['ph'] == 'B') {
      begun[thread] = event['ts'] as int;
    } else if (event['ph'] == 'E') {
      final start = begun.remove(thread);
      if (start == null) continue;
      frames
          .putIfAbsent(step, () => [])
          .add(((event['ts'] as int) - start) / 1000);
    }
  }
  return frames;
}

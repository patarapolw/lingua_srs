// Times a Pleco export's import into the real library, with sync off
// (#345): reading the file into lessons in the background, as Add Lessons
// does for a picked file, importing them all, putting their study progress
// on the cards, reading the same file again, when every lesson should be
// unchanged, and importing it again as a later export would be, when every
// lesson is merged into the one it made.
//
// It writes the app's real data (65 lessons and their progress), so back it
// up first and restore it after, with windows_data.sh (AGENTS.md, "Automated
// device checks"). The export is given by its path:
//
//   tool/device_checks/windows_data.sh backup
//   flutter drive --profile -d windows \
//     --driver=tool/device_checks/driver.dart \
//     --target=tool/device_checks/pleco_import.dart \
//     --dart-define=PLECO_XML=C:/path/to/flash-2612031019.xml
//   tool/device_checks/windows_data.sh restore
//
// On Android, give the file's name alone (PLECO_XML=flash-….xml): the
// check makes the app's external files folder and waits there for the
// file, printing a PLECO_WAITING line with the folder, for `adb push`.
// Only the app can make that folder: the app can't read one made by
// `adb shell`. `flutter drive` uninstalls the app first, which takes the
// folder with it, so build the APK instead (`flutter build apk --profile
// -t tool/device_checks/pleco_import.dart` with the define), install it
// with `adb install -r`, start it with `adb shell am start -n
// cc.polv.lingua.srs/.MainActivity`, and read the PLECO_IMPORT line from
// `adb logcat -s flutter`.
//
// The times are printed on a PLECO_IMPORT line and written to
// build/integration_response_data.json. Per step:
//
// - ms: the step's wall time.
// - worstStallMs: the longest the UI isolate went without running a 1 ms
//   timer, which is how long the screen could not draw a frame: under
//   about 50 ms, the progress bar keeps moving.
// - worstUiFrameMs: the UI thread's longest frame, from the timeline.
//
// For the import, worstLessonMs is the longest one lesson took (the
// import draws a frame after each), and finishMs is the time from the last
// lesson to the end: linking, saving and the lesson list's rebuild.
import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lingua_srs/languages/pleco/pleco_places.dart';
import 'package:lingua_srs/main.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/services/storage/coalescing_preferences_store.dart';
import 'package:lingua_srs/services/storage/timed_preferences_store.dart';
import 'package:lingua_srs/views/lesson/lesson_list_view.dart';
import 'package:lingua_srs/views/yaml_import_view.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import 'check_provider.dart';

/// The path of the Pleco export to import: `--dart-define=PLECO_XML=…`.
const _xmlPath = String.fromEnvironment('PLECO_XML');

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Pleco import on the real library', (tester) async {
    expect(_xmlPath, isNotEmpty, reason: 'give --dart-define=PLECO_XML=');
    CoalescingPreferencesStore.install();
    TimedPreferencesStore.install();
    final provider = DeviceCheckProvider();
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
    final lessonsBefore = provider.lessons.length;

    final file = await _exportFile();
    final source = PickedMarkdownSource(
      name: file.uri.pathSegments.last,
      sourceKey: file.uri.toString(),
      bytes: await file.readAsBytes(),
    );

    final steps = <String, Map<String, Object>>{};

    /// Runs [work] while drawing frames, as the app would, and records its
    /// times under [step].
    Future<T> timed<T>(String step, Future<T> Function() work) async {
      final stall = _StallWatch()..start();
      final frames = <double>[];
      void collect(List<FrameTiming> timings) => frames.addAll([
        for (final timing in timings)
          timing.buildDuration.inMicroseconds / 1000,
      ]);
      SchedulerBinding.instance.addTimingsCallback(collect);
      final stopwatch = Stopwatch()..start();
      var done = false;
      late T result;
      final running = work().then((value) {
        result = value;
        done = true;
      });
      while (!done) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await running;
      final ms = stopwatch.elapsedMicroseconds / 1000;
      await tester.pump(const Duration(milliseconds: 100));
      stall.stop();
      SchedulerBinding.instance.removeTimingsCallback(collect);
      steps[step] = {
        'ms': _ms(ms),
        'worstStallMs': _ms(stall.worstMs),
        'worstUiFrameMs': _ms(_worst(frames)),
      };
      return result;
    }

    // Reading the file, as a picked file is read: in another isolate.
    final read = await timed('read', () => _readInBackground(source, const {}));
    expect(read.errors, isEmpty);
    final words = read.imports.fold<int>(
      0,
      (sum, file) => sum + file.preview.lesson.vocabularies.length,
    );
    final reviews = [for (final file in read.imports) ...file.reviews];

    // Importing them all, each lesson's time from the progress it reports.
    final lessonMs = <double>[];
    final lessonWatch = Stopwatch();
    var finishMs = 0.0;
    final finishStall = _StallWatch();
    final titlesBefore = {for (final lesson in provider.lessons) lesson.id};
    final imported = await timed('import', () async {
      lessonWatch.start();
      final lessons = await provider.importParsedLessons(
        [for (final file in read.imports) file.preview],
        onProgress: (current, total) {
          lessonMs.add(lessonWatch.elapsedMicroseconds / 1000);
          lessonWatch.reset();
          if (current == total) finishStall.start();
        },
      );
      finishMs = lessonWatch.elapsedMicroseconds / 1000;
      finishStall.stop();
      return lessons;
    });
    steps['import']!
      ..['worstLessonMs'] = _ms(_worst(lessonMs))
      ..['finishMs'] = _ms(finishMs)
      ..['finishWorstStallMs'] = _ms(finishStall.worstMs)
      ..['lessonMs'] = [for (final ms in lessonMs) ms.round()];

    final changed = await timed(
      'reviews',
      () => provider.applyImportedReviews(
        reviews,
        exported: exportedWordIds(read.imports),
      ),
    );

    // The same file again: it was imported, so its lessons are unchanged.
    final places = PlecoPlaces.of(provider.lessons);
    final again = await timed(
      'again',
      () => _readInBackground(source, {
        for (final file in read.imports) file.sourceKey: file.sourceHash,
      }, places),
    );
    // A later export, which updates the lessons it made: the same file read
    // as if it had changed, so every lesson is merged into the saved one.
    final reread = await _readInBackground(source, const {}, places);
    final updateLessonMs = <double>[];
    final updateWatch = Stopwatch();
    await timed('update', () {
      updateWatch.start();
      return provider.importParsedLessons(
        [for (final file in reread.imports) file.preview],
        onProgress: (current, total) {
          updateLessonMs.add(updateWatch.elapsedMicroseconds / 1000);
          updateWatch.reset();
        },
      );
    });
    steps['update']!['worstLessonMs'] = _ms(_worst(updateLessonMs));
    await tester.pumpAndSettle();

    final report = {
      'fileBytes': source.bytes.length,
      'lessonsBefore': lessonsBefore,
      'lessonsRead': read.imports.length,
      'words': words,
      'reviewsRead': reviews.length,
      'imported': imported.length,
      'newLessons': provider.lessons.length - lessonsBefore,
      'cardsChanged': changed,
      'againOffered': again.imports.length,
      'againUnchanged': again.unchanged,
      ...steps,
    };
    binding.reportData = report;
    debugPrint('PLECO_IMPORT $report');
    for (final (index, lesson) in imported.indexed) {
      debugPrint(
        'PLECO_LESSON $index ${lessonMs[index].round()} ms '
        '${titlesBefore.contains(lesson.id) ? 'merged' : 'new'} '
        '${lesson.vocabularies.length} words ${lesson.title}',
      );
    }
  });
}

/// The export [_xmlPath] names: a path, or on Android a file name in the
/// app's external files folder, waited for there.
Future<File> _exportFile() async {
  if (!Platform.isAndroid || _xmlPath.contains('/')) return File(_xmlPath);
  final folder = (await getExternalStorageDirectory())!;
  final file = File('${folder.path}/$_xmlPath');
  debugPrint('PLECO_WAITING ${folder.path}');
  for (var i = 0; i < 300 && !file.existsSync(); i++) {
    await Future<void>.delayed(const Duration(seconds: 1));
  }
  // The push may still be writing it.
  await Future<void>.delayed(const Duration(seconds: 2));
  return file;
}

/// Reads [source] in another isolate, as Add Lessons reads a picked file.
/// A top-level function, so the isolate is sent only what it reads.
Future<MarkdownDirectoryResult> _readInBackground(
  PickedMarkdownSource source,
  Map<String, String> importedSources, [
  PlecoPlaces places = PlecoPlaces.none,
]) => Isolate.run(
  () => parsePickedMarkdownSources(
    [source],
    importedSources,
    plecoPlaces: places,
  ),
);

/// Measures the longest the isolate went without running a 1 ms periodic
/// timer: how long it was busy, unable to draw a frame or handle input.
class _StallWatch {
  final _clock = Stopwatch();
  Timer? _timer;
  var _last = 0;
  var _worst = 0;

  void start() {
    _clock.start();
    _timer = Timer.periodic(const Duration(milliseconds: 1), (_) {
      final now = _clock.elapsedMicroseconds;
      if (now - _last > _worst) _worst = now - _last;
      _last = now;
    });
  }

  void stop() => _timer?.cancel();

  double get worstMs => _worst / 1000;
}

double _worst(Iterable<double> ms) => ms.fold(0.0, (a, b) => a > b ? a : b);

String _ms(double value) => value.toStringAsFixed(1);

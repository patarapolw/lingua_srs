/// The performance log (#367): what took long enough to feel like lag, kept
/// on the device so a build can record it for days without `adb` or DevTools
/// attached.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show FrameTiming, PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart'
    show AppLifecycleListener, AppLifecycleState, WidgetsBinding;
import 'package:path_provider/path_provider.dart';

/// Where [PerfLog] keeps its lines.
abstract interface class PerfLogSink {
  /// Adds [lines], each ending in a newline, after those already kept.
  Future<void> append(String lines);

  /// Every line kept, oldest first.
  Future<String> read();
}

/// Keeps the log in a file of its own, not in preferences: preferences hold
/// the lessons and are already tens of megabytes, and each change to them is
/// written whole.
class FilePerfLogSink implements PerfLogSink {
  FilePerfLogSink(
    this._file, {
    this.maxBytes = 4 * 1024 * 1024,
    this.keepBytes = 2 * 1024 * 1024,
  });

  final Future<File> Function() _file;

  /// The size past which the oldest lines are dropped, down to [keepBytes],
  /// the first time the file is written in a run.
  final int maxBytes;
  final int keepBytes;

  bool _trimmed = false;

  @override
  Future<void> append(String lines) async {
    final file = await _file();
    if (!_trimmed) {
      _trimmed = true;
      await _trim(file);
    }
    await file.writeAsString(lines, mode: FileMode.append, flush: true);
  }

  Future<void> _trim(File file) async {
    if (!await file.exists() || await file.length() <= maxBytes) return;
    final bytes = await file.readAsBytes();
    var start = bytes.length - keepBytes;
    // Keep whole lines only.
    while (start < bytes.length && bytes[start - 1] != 0x0A) {
      start++;
    }
    await file.writeAsBytes(bytes.sublist(start), flush: true);
  }

  @override
  Future<String> read() async {
    final file = await _file();
    return await file.exists() ? file.readAsString() : '';
  }
}

/// Counts of one kind of operation over a period.
class _Stat {
  int count = 0;
  int totalUs = 0;
  int maxUs = 0;
  int? chars;

  void add(int us, int? chars) {
    count++;
    totalUs += us;
    if (us > maxUs) maxUs = us;
    if (chars != null) this.chars = (this.chars ?? 0) + chars;
  }

  Map<String, Object> toJson() => {
    'count': count,
    'ms': PerfLog.ms(totalUs),
    'maxMs': PerfLog.ms(maxUs),
    'chars': ?chars,
  };
}

/// Records how long the app takes at what it does, in builds made with
/// `--dart-define=PERF_LOG=true` ([buildFlag]), to find what feels slow on a
/// phone used for days, without `adb` attached (#367).
///
/// Each line of the log is a JSON object with a `kind` and the time `at`, in
/// UTC:
/// - `session`: a run started: the build mode, the platform and the
///   display's frame budget.
/// - `prefs`: preferences were read at startup: how long that took and the
///   size of each large value, in characters.
/// - `span`: one operation (startup, loading, a sync, an import, a backup), or
///   a frequent one such as a save that took at least [slowSpan].
/// - `frame`: a frame that took at least [slowFrame] from its vsync to its
///   raster, with its build, raster and wait times.
/// - `summary`: totals since the last summary, written when the app goes to
///   the background and every [summaryEvery]: frames drawn, frames that
///   missed the budget, the slowest frame, and per operation its count, total
///   and longest time (and characters, for preference writes).
///
/// Lines are kept in a file on the device, never in backups or synced, and
/// *Export performance log* in Settings saves them.
class PerfLog {
  PerfLog(
    this._sink, {
    DateTime Function()? now,
    this.slowSpan = const Duration(milliseconds: 100),
    this.slowFrame = const Duration(milliseconds: 50),
    this.maxFramesPerSummary = 200,
    this.frameBudget = const Duration(microseconds: 16667),
  }) : _now = now ?? DateTime.now;

  /// Whether the app was built with `--dart-define=PERF_LOG=true`. Public
  /// releases are built without it.
  static const buildFlag = bool.fromEnvironment('PERF_LOG');

  /// The file name the export is offered under.
  static const exportFileName = 'lingua_srs_performance_log.jsonl';

  /// How often totals are written while the app stays open.
  static const summaryEvery = Duration(minutes: 10);

  /// The log being recorded, or null when this build records none.
  static PerfLog? current;

  /// Whether this run records the log, which also shows its export.
  static bool get enabled => current != null;

  final PerfLogSink _sink;
  final DateTime Function() _now;

  /// Operations at least this long get a line of their own.
  final Duration slowSpan;

  /// Frames at least this long get a line of their own.
  final Duration slowFrame;

  /// At most this many frame lines between summaries; the rest are counted.
  final int maxFramesPerSummary;

  /// How long a frame may take to build or to raster without missing the
  /// display's refresh.
  final Duration frameBudget;

  final _pending = StringBuffer();
  final _stats = <String, _Stat>{};
  DateTime? _periodStart;
  int _frames = 0;
  int _missedFrames = 0;
  int _slowFrames = 0;
  int _worstFrameUs = 0;
  Future<void> _flushing = Future.value();

  // Kept so the timer and the lifecycle listener stay registered.
  Timer? _timer;
  AppLifecycleListener? _lifecycle;

  /// Whether a build records the log: one made with [buildFlag], unless it
  /// is a [debug] build or runs on the [web].
  @visibleForTesting
  static bool shouldRecord({
    required bool buildFlag,
    required bool debug,
    required bool web,
  }) => buildFlag && !debug && !web;

  /// Starts recording when this build was made with [buildFlag], except in
  /// debug builds, whose timings say little about a release, and on the web.
  /// [started] is when `main` began.
  static void install(Stopwatch started) {
    if (!shouldRecord(buildFlag: buildFlag, debug: kDebugMode, web: kIsWeb)) {
      return;
    }
    final display = PlatformDispatcher.instance.displays.firstOrNull;
    final refreshRate = display?.refreshRate ?? 0;
    final log = PerfLog(
      FilePerfLogSink(() async {
        final directory = await getApplicationSupportDirectory();
        return File(
          '${directory.path}${Platform.pathSeparator}performance_log.jsonl',
        );
      }),
      frameBudget: refreshRate > 0
          ? Duration(microseconds: (1e6 / refreshRate).round())
          : const Duration(microseconds: 16667),
    );
    current = log;
    log.recordSession(
      mode: kReleaseMode ? 'release' : 'profile',
      refreshRate: refreshRate,
    );
    SchedulerBinding.instance.addTimingsCallback(log.addFrameTimings);
    unawaited(
      WidgetsBinding.instance.waitUntilFirstFrameRasterized.then((_) {
        log.recordSpan('startup', started.elapsed, always: true);
      }),
    );
    log._timer = Timer.periodic(summaryEvery, (_) => unawaited(log.flush()));
    log._lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        if (state != AppLifecycleState.resumed &&
            state != AppLifecycleState.inactive) {
          unawaited(log.flush());
        }
      },
    );
  }

  /// [us] microseconds in milliseconds, to a tenth.
  static double ms(int us) => (us / 100).round() / 10;

  /// Runs [task] and records how long it took as [name]: a line of its own
  /// when [always] or when it took at least [slowSpan], and in the summary's
  /// totals either way. [detail] adds fields to that line from the result.
  /// Without a [current] log, only runs [task].
  static Future<T> time<T>(
    String name,
    Future<T> Function() task, {
    bool always = false,
    Map<String, Object?> Function(T result)? detail,
  }) async {
    final log = current;
    if (log == null) return task();
    final stopwatch = Stopwatch()..start();
    final T result;
    try {
      result = await task();
    } catch (error) {
      // A failure is recorded too, or a sync that keeps failing would leave
      // no line at all.
      log.recordSpan(
        name,
        stopwatch.elapsed,
        always: always,
        detail: {'error': errorText(error)},
      );
      rethrow;
    }
    log.recordSpan(
      name,
      stopwatch.elapsed,
      always: always,
      detail: detail?.call(result),
    );
    return result;
  }

  /// [error] as a line of the log keeps it: its type and the start of its
  /// message.
  static String errorText(Object error) {
    final text = '${error.runtimeType}: $error';
    return text.length > 200 ? '${text.substring(0, 200)}…' : text;
  }

  /// Records an operation that took [duration]; see [time].
  void recordSpan(
    String name,
    Duration duration, {
    bool always = false,
    int? chars,
    Map<String, Object?>? detail,
  }) {
    final us = duration.inMicroseconds;
    _periodStart ??= _now();
    _stats.putIfAbsent(name, _Stat.new).add(us, chars);
    if (always || duration >= slowSpan) {
      _add({
        'kind': 'span',
        'at': _time(_now().subtract(duration)),
        'name': name,
        'ms': ms(us),
        'chars': ?chars,
        ...?detail,
      });
    }
  }

  /// Records the start of a run.
  void recordSession({required String mode, required double refreshRate}) {
    _add({
      'kind': 'session',
      'at': _time(_now()),
      'mode': mode,
      'os': Platform.operatingSystem,
      'osVersion': Platform.operatingSystemVersion,
      'refreshRate': refreshRate,
      'frameBudgetMs': ms(frameBudget.inMicroseconds),
    });
  }

  /// Records reading every preference at startup: how long it took and, for
  /// each value of at least [minChars] characters, its size.
  void recordPrefsLoad(
    Duration duration,
    Map<String, Object> values, {
    int minChars = 10000,
  }) {
    final sizes = {
      for (final entry in values.entries) entry.key: charsOf(entry.value),
    };
    final large =
        sizes.entries.where((entry) => entry.value >= minChars).toList()
          ..sort((a, b) => b.value.compareTo(a.value));
    _add({
      'kind': 'prefs',
      'at': _time(_now().subtract(duration)),
      'ms': ms(duration.inMicroseconds),
      'keys': values.length,
      'chars': sizes.values.fold<int>(0, (sum, size) => sum + size),
      'large': {for (final entry in large) entry.key: entry.value},
    });
  }

  /// The length of a preference value, in characters.
  static int charsOf(Object? value) => switch (value) {
    String() => value.length,
    List() => value.fold<int>(0, (sum, item) => sum + '$item'.length),
    _ => '$value'.length,
  };

  /// Takes the engine's frame timings.
  void addFrameTimings(List<FrameTiming> timings) {
    for (final timing in timings) {
      recordFrame(
        total: timing.totalSpan,
        build: timing.buildDuration,
        raster: timing.rasterDuration,
        wait: timing.vsyncOverhead,
      );
    }
  }

  /// Records one frame: [total] from its vsync to the end of its raster,
  /// [wait] from the vsync to the start of its build, which grows when the
  /// UI isolate is busy with something else.
  void recordFrame({
    required Duration total,
    required Duration build,
    required Duration raster,
    Duration wait = Duration.zero,
  }) {
    _periodStart ??= _now();
    _frames++;
    if (build > frameBudget || raster > frameBudget) _missedFrames++;
    final us = total.inMicroseconds;
    if (us > _worstFrameUs) _worstFrameUs = us;
    if (total < slowFrame) return;
    _slowFrames++;
    if (_slowFrames > maxFramesPerSummary) return;
    _add({
      'kind': 'frame',
      'at': _time(_now().subtract(total)),
      'ms': ms(us),
      'buildMs': ms(build.inMicroseconds),
      'rasterMs': ms(raster.inMicroseconds),
      'waitMs': ms(wait.inMicroseconds),
    });
  }

  /// Adds the totals since the last summary, if anything happened, and saves
  /// every line not saved yet.
  Future<void> flush() {
    _summarize();
    if (_pending.isEmpty) return _flushing;
    final lines = _pending.toString();
    _pending.clear();
    return _flushing = _flushing.then((_) async {
      try {
        await _sink.append(lines);
      } catch (error) {
        debugPrint('Could not save the performance log: $error');
      }
    });
  }

  void _summarize() {
    final from = _periodStart;
    if (from == null) return;
    _add({
      'kind': 'summary',
      'at': _time(from),
      'to': _time(_now()),
      'frames': _frames,
      'missedFrames': _missedFrames,
      'slowFrames': _slowFrames,
      'worstFrameMs': ms(_worstFrameUs),
      'spans': {
        for (final entry in _stats.entries) entry.key: entry.value.toJson(),
      },
    });
    _periodStart = null;
    _stats.clear();
    _frames = _missedFrames = _slowFrames = _worstFrameUs = 0;
  }

  /// Every line saved so far and those not saved yet, oldest first.
  Future<String> read() async {
    await flush();
    return _sink.read();
  }

  /// Stops the periodic summary; for tests.
  @visibleForTesting
  void dispose() {
    _timer?.cancel();
    _lifecycle?.dispose();
  }

  void _add(Map<String, Object?> line) {
    _pending.writeln(jsonEncode(line));
  }

  static String _time(DateTime time) => time.toUtc().toIso8601String();
}

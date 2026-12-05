import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/perf_log.dart';

class _MemorySink implements PerfLogSink {
  final buffer = StringBuffer();
  int appends = 0;

  @override
  Future<void> append(String lines) async {
    appends++;
    buffer.write(lines);
  }

  @override
  Future<String> read() async => buffer.toString();
}

void main() {
  late _MemorySink sink;
  late DateTime now;
  late PerfLog log;

  setUp(() {
    sink = _MemorySink();
    now = DateTime.utc(2026, 12, 5, 10);
    log = PerfLog(sink, now: () => now);
  });

  tearDown(() => PerfLog.current = null);

  Future<List<Map<String, dynamic>>> lines() async {
    final text = await log.read();
    return [
      for (final line in const LineSplitter().convert(text))
        jsonDecode(line) as Map<String, dynamic>,
    ];
  }

  Iterable<Map<String, dynamic>> ofKind(
    List<Map<String, dynamic>> lines,
    String kind,
  ) => lines.where((line) => line['kind'] == kind);

  group('recording', () {
    test('only in builds with the flag, not debug or web', () {
      expect(
        PerfLog.shouldRecord(buildFlag: true, debug: false, web: false),
        isTrue,
      );
      expect(
        PerfLog.shouldRecord(buildFlag: false, debug: false, web: false),
        isFalse,
      );
      expect(
        PerfLog.shouldRecord(buildFlag: true, debug: true, web: false),
        isFalse,
      );
      expect(
        PerfLog.shouldRecord(buildFlag: true, debug: false, web: true),
        isFalse,
      );
    });

    test('is off unless PERF_LOG is defined', () {
      // `flutter test` runs without --dart-define, like a public release.
      expect(PerfLog.buildFlag, isFalse);
      expect(PerfLog.enabled, isFalse);
    });

    test('time runs the task and records nothing without a log', () async {
      expect(await PerfLog.time('load', () async => 3, always: true), 3);
      expect(sink.buffer.toString(), isEmpty);
    });
  });

  group('spans', () {
    test('an operation marked always gets its own line', () async {
      PerfLog.current = log;
      final result = await PerfLog.time(
        'sync',
        () async => 'done',
        always: true,
        detail: (result) => {'outcome': result},
      );
      expect(result, 'done');

      final span = ofKind(await lines(), 'span').single;
      expect(span['name'], 'sync');
      expect(span['outcome'], 'done');
      expect(span['ms'], isA<num>());
      // When it started: the time it ended, less how long it took.
      expect(DateTime.parse(span['at'] as String).isAfter(now), isFalse);
    });

    test('a failed operation is recorded with its error', () async {
      PerfLog.current = log;
      await expectLater(
        PerfLog.time(
          'sync',
          () async => throw const FormatException('bad reply'),
          always: true,
        ),
        throwsFormatException,
      );
      final span = ofKind(await lines(), 'span').single;
      expect(span['name'], 'sync');
      expect(span['error'], contains('bad reply'));
    });

    test(
      'a fast frequent one is only counted, a slow one has a line',
      () async {
        log.recordSpan('save.lessons', const Duration(milliseconds: 20));
        log.recordSpan('save.lessons', const Duration(milliseconds: 30));
        log.recordSpan('save.lessons', const Duration(milliseconds: 250));

        final all = await lines();
        final spans = ofKind(all, 'span').toList();
        expect(spans, hasLength(1));
        expect(spans.single['ms'], 250);
        final totals = ofKind(all, 'summary').single['spans']['save.lessons'];
        expect(totals, {'count': 3, 'ms': 300, 'maxMs': 250});
      },
    );

    test('a write keeps its size in characters', () async {
      log.recordSpan(
        'write:lessons',
        const Duration(milliseconds: 5),
        chars: 1000,
      );
      log.recordSpan(
        'write:lessons',
        const Duration(milliseconds: 5),
        chars: 500,
      );
      final summary = ofKind(await lines(), 'summary').single;
      expect(summary['spans']['write:lessons']['chars'], 1500);
    });
  });

  group('frames', () {
    void frame(int totalMs, {int buildMs = 1, int rasterMs = 1}) =>
        log.recordFrame(
          total: Duration(milliseconds: totalMs),
          build: Duration(milliseconds: buildMs),
          raster: Duration(milliseconds: rasterMs),
          wait: Duration(milliseconds: totalMs - buildMs - rasterMs),
        );

    test('counts frames that miss the budget and lists slow ones', () async {
      frame(10);
      frame(20, buildMs: 18);
      frame(120, buildMs: 5, rasterMs: 5);

      final all = await lines();
      final slow = ofKind(all, 'frame').single;
      expect(slow['ms'], 120);
      expect(slow['waitMs'], 110);
      final summary = ofKind(all, 'summary').single;
      expect(summary['frames'], 3);
      expect(summary['missedFrames'], 1);
      expect(summary['slowFrames'], 1);
      expect(summary['worstFrameMs'], 120);
    });

    test('lists at most a set number of slow frames per summary', () async {
      log = PerfLog(sink, now: () => now, maxFramesPerSummary: 2);
      for (var i = 0; i < 5; i++) {
        frame(80);
      }
      final all = await lines();
      expect(ofKind(all, 'frame'), hasLength(2));
      expect(ofKind(all, 'summary').single['slowFrames'], 5);
    });
  });

  group('summaries', () {
    test('cover the time since the last one, and start over', () async {
      log.recordSpan('sync.track', const Duration(milliseconds: 5));
      now = now.add(const Duration(minutes: 3));
      await log.flush();
      log.recordSpan('save.sentences', const Duration(milliseconds: 5));
      await log.flush();

      final summaries = ofKind(await lines(), 'summary').toList();
      expect(summaries, hasLength(2));
      expect(summaries[0]['at'], '2026-12-05T10:00:00.000Z');
      expect(summaries[0]['to'], '2026-12-05T10:03:00.000Z');
      expect((summaries[0]['spans'] as Map).keys, ['sync.track']);
      expect((summaries[1]['spans'] as Map).keys, ['save.sentences']);
    });

    test('nothing happened, nothing written', () async {
      await log.flush();
      expect(sink.appends, 0);
    });
  });

  test('preferences read at startup list their large values', () async {
    log.recordPrefsLoad(const Duration(milliseconds: 900), {
      'lessons': 'x' * 20000,
      'sentences': 'y' * 15000,
      'autoplay': true,
      'list': ['ab', 'cd'],
    }, minChars: 10000);
    final prefs = ofKind(await lines(), 'prefs').single;
    expect(prefs['ms'], 900);
    expect(prefs['keys'], 4);
    expect(prefs['chars'], 20000 + 15000 + 4 + 4);
    expect(prefs['large'], {'lessons': 20000, 'sentences': 15000});
    expect((prefs['large'] as Map).keys.first, 'lessons');
  });

  group('FilePerfLogSink', () {
    late Directory directory;
    late File file;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('perf_log_test');
      file = File('${directory.path}${Platform.pathSeparator}perf.jsonl');
    });

    tearDown(() => directory.delete(recursive: true));

    test('appends lines and reads them back', () async {
      final sink = FilePerfLogSink(() async => file);
      expect(await sink.read(), isEmpty);
      await sink.append('{"a":1}\n');
      await sink.append('{"b":2}\n');
      expect(await sink.read(), '{"a":1}\n{"b":2}\n');
    });

    test('drops the oldest whole lines once the file is too large', () async {
      final old = [for (var i = 0; i < 100; i++) '{"n":$i}\n'].join();
      await file.writeAsString(old);
      final sink = FilePerfLogSink(
        () async => file,
        maxBytes: 500,
        keepBytes: 200,
      );
      await sink.append('{"n":"new"}\n');

      final kept = const LineSplitter().convert(await sink.read());
      expect(kept.last, '{"n":"new"}');
      for (final line in kept) {
        expect(jsonDecode(line), isA<Map>());
      }
      expect(kept.first, isNot('{"n":0}'));
      expect(await file.length(), lessThan(250));
    });
  });
}

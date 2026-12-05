import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/perf_log.dart';
import 'package:lingua_srs/services/storage/timed_preferences_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class _MemorySink implements PerfLogSink {
  final buffer = StringBuffer();

  @override
  Future<void> append(String lines) async => buffer.write(lines);

  @override
  Future<String> read() async => buffer.toString();
}

void main() {
  late PerfLog log;

  setUp(() {
    SharedPreferences.resetStatic();
    SharedPreferences.setMockInitialValues({
      'lingua_srs_lessons': 'x' * 12000,
      'lingua_srs_autoplay': true,
    });
    log = PerfLog(_MemorySink(), now: () => DateTime.utc(2026, 12, 5));
  });

  tearDown(() {
    PerfLog.current = null;
    SharedPreferences.resetStatic();
  });

  Future<List<Map<String, dynamic>>> lines() async => [
    for (final line in const LineSplitter().convert(await log.read()))
      jsonDecode(line) as Map<String, dynamic>,
  ];

  test('installs only while the log records', () {
    final before = SharedPreferencesStorePlatform.instance;
    TimedPreferencesStore.install();
    expect(SharedPreferencesStorePlatform.instance, same(before));

    PerfLog.current = log;
    TimedPreferencesStore.install();
    expect(
      SharedPreferencesStorePlatform.instance,
      isA<TimedPreferencesStore>(),
    );
    SharedPreferencesStorePlatform.instance = before;
  });

  test('times the first read and each write, by key and size', () async {
    final before = SharedPreferencesStorePlatform.instance;
    SharedPreferencesStorePlatform.instance = TimedPreferencesStore(
      before,
      log,
    );
    addTearDown(() => SharedPreferencesStorePlatform.instance = before);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('lingua_srs_sentences', 'abc');
    await prefs.setString('lingua_srs_sentences', 'abcdef');
    expect(prefs.getString('lingua_srs_sentences'), 'abcdef');
    expect(prefs.getBool('lingua_srs_autoplay'), isTrue);

    final all = await lines();
    final read = all.singleWhere((line) => line['kind'] == 'prefs');
    expect(read['keys'], 2);
    expect(read['large'], {'lessons': 12000});
    final summary = all.singleWhere((line) => line['kind'] == 'summary');
    final writes = summary['spans']['write:sentences'];
    expect(writes['count'], 2);
    expect(writes['chars'], 9);
  });
}

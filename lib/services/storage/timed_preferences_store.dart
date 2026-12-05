import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import '../perf_log.dart';

/// Times the preferences store for the performance log (#367): how long
/// reading every value takes at startup, and how long each write takes, by
/// key, with its size. Everything else is passed through unchanged.
///
/// A write's time covers handing the value to the platform, which on Android
/// copies it over a platform channel, and waiting for the platform to save
/// it. Lessons and sentences are saved whole on each review, so their size
/// is what this watches.
class TimedPreferencesStore extends SharedPreferencesStorePlatform {
  TimedPreferencesStore(this._inner, this._log);

  final SharedPreferencesStorePlatform _inner;
  final PerfLog _log;
  bool _loaded = false;

  /// Puts this store in front of whichever store is installed, while
  /// [PerfLog.current] records. Call it after the other stores are installed.
  static void install() {
    final log = PerfLog.current;
    if (log == null) return;
    SharedPreferencesStorePlatform.instance = TimedPreferencesStore(
      SharedPreferencesStorePlatform.instance,
      log,
    );
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    final stopwatch = Stopwatch()..start();
    final result = await _inner.setValue(valueType, key, value);
    _log.recordSpan(
      'write:${_shortKey(key)}',
      stopwatch.elapsed,
      chars: PerfLog.charsOf(value),
    );
    return result;
  }

  @override
  Future<bool> remove(String key) => _inner.remove(key);

  @override
  Future<bool> clear() => clearWithPrefix('flutter.');

  @override
  Future<bool> clearWithPrefix(String prefix) => clearWithParameters(
    ClearParameters(filter: PreferencesFilter(prefix: prefix)),
  );

  @override
  Future<bool> clearWithParameters(ClearParameters parameters) =>
      _inner.clearWithParameters(parameters);

  @override
  Future<Map<String, Object>> getAll() => getAllWithPrefix('flutter.');

  @override
  Future<Map<String, Object>> getAllWithPrefix(String prefix) =>
      getAllWithParameters(
        GetAllParameters(filter: PreferencesFilter(prefix: prefix)),
      );

  @override
  Future<Map<String, Object>> getAllWithParameters(
    GetAllParameters parameters,
  ) => _timedLoad(() => _inner.getAllWithParameters(parameters));

  /// Records the first read of every value, which is the one at startup.
  Future<Map<String, Object>> _timedLoad(
    Future<Map<String, Object>> Function() load,
  ) async {
    if (_loaded) return load();
    _loaded = true;
    final stopwatch = Stopwatch()..start();
    final values = await load();
    _log.recordPrefsLoad(stopwatch.elapsed, {
      for (final entry in values.entries) _shortKey(entry.key): entry.value,
    });
    return values;
  }

  /// [key] without the prefixes every key of the app shares.
  static String _shortKey(String key) {
    var short = key;
    if (short.startsWith('flutter.')) short = short.substring(8);
    if (short.startsWith('lingua_srs_')) short = short.substring(11);
    return short;
  }
}

import 'dart:convert';

/// Encodes a large value as JSON text a piece at a time, so that saving the
/// library does not hold the UI isolate for its whole length (#393).
///
/// With a [slice], the event loop is let run, and frames drawn, whenever
/// encoding has taken that long since it last was. Without one, it encodes
/// in one go, as `jsonEncode` would. Either way the text is the same as
/// `jsonEncode` gives for the same value.
class JsonSlices {
  JsonSlices({this.slice});

  final Duration? slice;
  final _watch = Stopwatch()..start();

  /// [items] as a JSON array, each encoded from what [toJson] returns for
  /// it when its turn comes.
  Future<String> list<T>(List<T> items, Object? Function(T item) toJson) async {
    final text = StringBuffer('[');
    for (var i = 0; i < items.length; i++) {
      await _breathe();
      if (i > 0) text.write(',');
      text.write(jsonEncode(toJson(items[i])));
    }
    text.write(']');
    return text.toString();
  }

  /// [entries] as a JSON object, each value encoded from what [toJson]
  /// returns for it when its turn comes.
  Future<String> map<T>(
    List<MapEntry<String, T>> entries,
    Object? Function(T value) toJson,
  ) => mapOfJson(entries, (value) => jsonEncode(toJson(value)));

  /// [entries] as a JSON object, each value given as JSON text by [encode]
  /// when its turn comes, which may reuse text it encoded before.
  Future<String> mapOfJson<T>(
    List<MapEntry<String, T>> entries,
    String Function(T value) encode,
  ) async {
    final text = StringBuffer('{');
    for (var i = 0; i < entries.length; i++) {
      await _breathe();
      if (i > 0) text.write(',');
      text
        ..write(jsonEncode(entries[i].key))
        ..write(':')
        ..write(encode(entries[i].value));
    }
    text.write('}');
    return text.toString();
  }

  Future<void> _breathe() async {
    final slice = this.slice;
    if (slice == null || _watch.elapsed < slice) return;
    await Future<void>.delayed(Duration.zero);
    _watch.reset();
  }
}

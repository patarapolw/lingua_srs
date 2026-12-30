/// Downloads a dictionary from the web demo's site and keeps it on the
/// device, so that later sessions use it offline (JMdict, krdict).
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'dictionary_file.dart';
import 'dictionary_platform.dart' as platform;

/// The version of a dictionary that can be downloaded, from the small JSON
/// file next to it.
class DictionaryRelease {
  /// The date the dictionary was made, `2026-12-24`.
  final String date;

  /// The size of the download.
  final int bytes;
  final String sha256;

  const DictionaryRelease({
    required this.date,
    required this.bytes,
    required this.sha256,
  });

  /// Throws a [FormatException] for a file of another [format] than this
  /// version of the app reads.
  factory DictionaryRelease.fromJson(Object? json, {required int format}) =>
      switch (json) {
        {
          'format': final int found,
          'date': final String date,
          'bytes': final int bytes,
          'sha256': final String sha256,
        }
            when found == format =>
          DictionaryRelease(date: date, bytes: bytes, sha256: sha256),
        _ => throw const FormatException(
          'This version of the app can\'t read the dictionary offered. '
          'Update the app and try again.',
        ),
      };
}

/// A dictionary on this device: per device, for no lesson or account, and
/// neither synced nor backed up, as it can be downloaded again. [I] is its
/// index of tags, [H] its file's header and [E] an entry.
abstract class DictionaryStore<H, I, E> {
  /// How long the server can stay silent before a request fails.
  static const timeout = Duration(seconds: 30);

  final http.Client Function() _newClient;

  DictionaryStore({http.Client Function()? newClient})
    : _newClient = newClient ?? http.Client.new;

  /// What its files' names start with: `jmdict`.
  String get stem;

  /// The name of the file kept. Without the format, so that a new format's
  /// file replaces the old one.
  String get file => '$stem.jsonl.gz';

  /// The version of the file's format this app reads.
  int get format;

  /// Makes the builder of the index. A static function or a constructor,
  /// as it runs in another isolate: so are [readHeader] and [readEntry].
  DictionaryLines<I> Function() get newIndex;

  /// Reads the file's first line.
  H Function(String line) get readHeader;

  /// Reads an entry of the file, as JSON ([DictionaryFile.rows]).
  E Function(List<Object?> row, H header) get readEntry;

  /// How an entry of the file writes its word, as JSON: in kanji and in
  /// kana, say. A static function, as [readHeader] is.
  Iterable<String> Function(List<Object?> row) get readWords;

  /// The kept file, or null when it isn't downloaded.
  @protected
  Future<Uint8List?> read() => platform.readDictionary(file);

  @protected
  Future<void> write(Uint8List bytes) => platform.writeDictionary(file, bytes);

  Future<void> remove() => platform.deleteDictionary(file);

  /// What can be downloaded.
  Future<DictionaryRelease> latest() async {
    final client = _newClient();
    try {
      final response = await client
          .get(
            platform.dictionarySource().resolve(
              DictionaryFile.hostedRelease(stem, format),
            ),
          )
          .timeout(timeout);
      if (response.statusCode != 200) {
        throw http.ClientException('HTTP ${response.statusCode}');
      }
      return DictionaryRelease.fromJson(
        jsonDecode(response.body),
        format: format,
      );
    } finally {
      client.close();
    }
  }

  /// Whether the kept file is [release]. By its contents: a file made another
  /// way, as with its words in a better order, has the same date.
  Future<bool> keeps(DictionaryRelease release) async {
    final bytes = await read();
    if (bytes == null || bytes.length != release.bytes) return false;
    return _hasHash(bytes, release.sha256);
  }

  static Future<bool> _hasHash(Uint8List bytes, String hash) => platform
      .inBackground(() async => sha256.convert(bytes).toString() == hash);

  /// Downloads [release] and keeps it in place of the one before, once it
  /// is whole and readable. [onProgress] gets the bytes so far. Completes
  /// with null, keeping nothing, once [cancelled] says so.
  Future<I?> download(
    DictionaryRelease release, {
    required void Function(int bytes) onProgress,
    required bool Function() cancelled,
  }) async {
    final client = _newClient();
    try {
      final response = await client
          .send(
            http.Request(
              'GET',
              platform.dictionarySource().resolve(
                DictionaryFile.hosted(stem, format),
              ),
            ),
          )
          .timeout(timeout);
      if (response.statusCode != 200) {
        throw http.ClientException('HTTP ${response.statusCode}');
      }
      final received = BytesBuilder(copy: false);
      await for (final chunk in response.stream.timeout(timeout)) {
        if (cancelled()) return null;
        received.add(chunk);
        onProgress(received.length);
      }
      final bytes = received.takeBytes();
      if (sha256.convert(bytes).toString() != release.sha256) {
        throw const FormatException(
          'The download was damaged on the way. Try again.',
        );
      }
      final index = await _index(bytes, newIndex);
      if (cancelled()) return null;
      await write(bytes);
      return index;
    } finally {
      client.close();
    }
  }

  /// The tags of the kept dictionary, or null when it isn't downloaded.
  Future<I?> load() async {
    final bytes = await read();
    return bytes == null ? null : _index(bytes, newIndex);
  }

  /// The entries at [places] in the kept file, in that order.
  Future<List<E>> entries(List<int> places) async {
    final bytes = await read();
    if (bytes == null) return const [];
    return _entries(bytes, places, readHeader, readEntry);
  }

  /// The entries of [words], in the file's order, with the file's header, or
  /// null when it isn't downloaded. Reads the whole file, however few the
  /// words: ask for all of a lesson's at once.
  Future<(H, List<E>)?> find(Set<String> words) async {
    final bytes = await read();
    if (bytes == null) return null;
    return _find(bytes, words, readHeader, readEntry, readWords);
  }

  // Static, so that the isolate they run in gets only what they are given.
  static Future<(H, List<E>)> _find<H, E>(
    Uint8List bytes,
    Set<String> words,
    H Function(String line) readHeader,
    E Function(List<Object?> row, H header) readEntry,
    Iterable<String> Function(List<Object?> row) readWords,
  ) => platform.inBackground(() async {
    final lines = DictionaryFile.lines(await platform.gunzip(bytes)).iterator;
    if (!lines.moveNext()) {
      throw const FormatException('The dictionary\'s file is empty.');
    }
    final header = readHeader(lines.current);
    final found = <E>[];
    while (lines.moveNext()) {
      for (final row in DictionaryFile.rows(lines.current)) {
        if (readWords(row).any(words.contains)) {
          found.add(readEntry(row, header));
        }
      }
      await _pause();
    }
    return (header, found);
  });

  static Future<I> _index<I>(
    Uint8List bytes,
    DictionaryLines<I> Function() newIndex,
  ) => platform.inBackground(() async {
    final builder = newIndex();
    for (final line in DictionaryFile.lines(await platform.gunzip(bytes))) {
      builder.add(line);
      await _pause();
    }
    return builder.build();
  });

  static Future<List<E>> _entries<H, E>(
    Uint8List bytes,
    List<int> places,
    H Function(String line) readHeader,
    E Function(List<Object?> row, H header) readEntry,
  ) => platform.inBackground(() async {
    final byLine = <int, List<int>>{};
    for (final place in places) {
      (byLine[place ~/ DictionaryFile.lineEntries] ??= []).add(place);
    }
    final found = <int, E>{};
    late H header;
    var number = -1;
    for (final line in DictionaryFile.lines(await platform.gunzip(bytes))) {
      if (number < 0) {
        header = readHeader(line);
      } else if (byLine[number] case final wanted?) {
        final rows = DictionaryFile.rows(line);
        for (final place in wanted) {
          found[place] = readEntry(
            rows[place % DictionaryFile.lineEntries],
            header,
          );
        }
        await _pause();
      }
      number++;
    }
    return [
      for (final place in places)
        if (found.containsKey(place)) found[place] as E,
    ];
  });

  /// Lets the web page draw between lines; an isolate has nothing to draw.
  static Future<void> _pause() =>
      kIsWeb ? Future<void>.delayed(Duration.zero) : Future.value();
}

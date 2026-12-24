/// Downloads JMdict and keeps it on the device, so that later sessions use
/// it offline.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'jmdict_data.dart';
import 'jmdict_index.dart';
import 'jmdict_platform.dart' as platform;

/// The version of JMdict that can be downloaded, from `jmdict.json`.
class JmdictRelease {
  /// The date JMdict was made, `2026-12-24`.
  final String date;

  /// The size of the download.
  final int bytes;
  final String sha256;

  const JmdictRelease({
    required this.date,
    required this.bytes,
    required this.sha256,
  });

  /// Throws a [FormatException] for a file this version of the app can't
  /// read.
  factory JmdictRelease.fromJson(Object? json) => switch (json) {
    {
      'format': JmdictHeader.format,
      'date': final String date,
      'bytes': final int bytes,
      'sha256': final String sha256,
    } =>
      JmdictRelease(date: date, bytes: bytes, sha256: sha256),
    _ => throw const FormatException(
      'This version of the app can\'t read the dictionary offered. '
      'Update the app and try again.',
    ),
  };
}

/// JMdict on this device: per device, for no lesson or account, and neither
/// synced nor backed up, as it can be downloaded again.
class JmdictStore {
  /// The store the app uses. Tests replace it.
  static JmdictStore instance = JmdictStore();

  /// The licence of JMdict, which its page and Settings link to.
  static const licenceUrl = 'https://www.edrdg.org/edrdg/licence.html';

  /// The terms of the Tatoeba Project, whose sentences the dictionary has
  /// as examples (CC BY 2.0 FR).
  static const examplesLicenceUrl = 'https://tatoeba.org/en/terms_of_use';

  static const fileName = 'jmdict.jsonl.gz';
  static const releaseName = 'jmdict.json';

  /// How long the server can stay silent before a request fails.
  static const timeout = Duration(seconds: 30);

  final http.Client Function() _newClient;

  JmdictStore({http.Client Function()? newClient})
    : _newClient = newClient ?? http.Client.new;

  /// The kept file, or null when it isn't downloaded.
  @protected
  Future<Uint8List?> read() => platform.readDictionary(fileName);

  @protected
  Future<void> write(Uint8List bytes) =>
      platform.writeDictionary(fileName, bytes);

  Future<void> remove() => platform.deleteDictionary(fileName);

  /// What can be downloaded.
  Future<JmdictRelease> latest() async {
    final client = _newClient();
    try {
      final response = await client
          .get(platform.jmdictSource().resolve(releaseName))
          .timeout(timeout);
      if (response.statusCode != 200) {
        throw http.ClientException('HTTP ${response.statusCode}');
      }
      return JmdictRelease.fromJson(jsonDecode(response.body));
    } finally {
      client.close();
    }
  }

  /// Downloads [release] and keeps it in place of the one before, once it
  /// is whole and readable. [onProgress] gets the bytes so far. Completes
  /// with null, keeping nothing, once [cancelled] says so.
  Future<JmdictIndex?> download(
    JmdictRelease release, {
    required void Function(int bytes) onProgress,
    required bool Function() cancelled,
  }) async {
    final client = _newClient();
    try {
      final response = await client
          .send(http.Request('GET', platform.jmdictSource().resolve(fileName)))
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
      final index = await _index(bytes);
      if (cancelled()) return null;
      await write(bytes);
      return index;
    } finally {
      client.close();
    }
  }

  /// The tags of the kept dictionary, or null when it isn't downloaded.
  Future<JmdictIndex?> load() async {
    final bytes = await read();
    return bytes == null ? null : _index(bytes);
  }

  /// The entries at [places] in the kept file, in that order.
  Future<List<JmdictEntry>> entries(List<int> places) async {
    final bytes = await read();
    if (bytes == null) return const [];
    return _entries(bytes, places);
  }

  // Static, so that the isolate they run in gets only what they are given.
  static Future<JmdictIndex> _index(Uint8List bytes) =>
      platform.inBackground(() async {
        final builder = JmdictIndexBuilder();
        for (final line in JmdictFormat.lines(await platform.gunzip(bytes))) {
          builder.add(line);
          await _pause();
        }
        return builder.build();
      });

  static Future<List<JmdictEntry>> _entries(
    Uint8List bytes,
    List<int> places,
  ) => platform.inBackground(() async {
    final byLine = <int, List<int>>{};
    for (final place in places) {
      (byLine[place ~/ JmdictFormat.lineEntries] ??= []).add(place);
    }
    final found = <int, JmdictEntry>{};
    JmdictHeader? header;
    var number = -1;
    for (final line in JmdictFormat.lines(await platform.gunzip(bytes))) {
      if (number < 0) {
        header = JmdictFormat.header(line);
      } else if (byLine[number] case final wanted?) {
        final rows = JmdictFormat.rows(line);
        for (final place in wanted) {
          found[place] = JmdictFormat.entry(
            rows[place % JmdictFormat.lineEntries],
            header!.tags,
          );
        }
        await _pause();
      }
      number++;
    }
    return [for (final place in places) ?found[place]];
  });

  /// Lets the web page draw between lines; an isolate has nothing to draw.
  static Future<void> _pause() =>
      kIsWeb ? Future<void>.delayed(Duration.zero) : Future.value();
}

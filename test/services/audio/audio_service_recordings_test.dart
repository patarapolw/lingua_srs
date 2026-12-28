import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';

/// Stands in for the audioplayers plugin: each clip ends as soon as it
/// starts, or fails to load when [error] is set, once [gate] opens.
class _FakePlayer implements AudioPlayer {
  final _complete = StreamController<void>.broadcast();
  final played = <Source>[];
  Object? error;
  Future<void>? gate;

  @override
  Stream<void> get onPlayerComplete => _complete.stream;

  @override
  Stream<PlayerState> get onPlayerStateChanged => const Stream.empty();

  Future<void> _play(Source source) async {
    played.add(source);
    final failure = error;
    await gate;
    if (failure != null) {
      // The plugin reports a failure on its event stream as well.
      _complete.addError(failure);
      throw failure;
    }
    _complete.add(null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => invocation.memberName == #play
      ? _play(invocation.positionalArguments.first as Source)
      : Future<void>.value();
}

class _FakeTts implements FlutterTts {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<dynamic>.value(1);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const link = 'http://example.com/sushi.mp3';
  const secureLink = 'https://example.com/sushi.mp3';
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory storage;
  late _FakePlayer player;
  late AudioService service;
  late List<String> requested;

  /// The file the server sends.
  late Stream<List<int>> Function() media;

  /// Where [secureLink] redirects to, if anywhere.
  String? redirectTo;

  /// Where the service saves [url].
  File savedCopy(String url) =>
      File('${storage.path}/audio_cache/${md5.convert(utf8.encode(url))}.mp3');

  Future<void> withServer(Future<void> Function() body) =>
      http.runWithClient(body, () {
        return MockClient.streaming((request, _) async {
          requested.add('${request.url}');
          if (redirectTo case final location?
              when '${request.url}' == secureLink) {
            return http.StreamedResponse(
              const Stream.empty(),
              302,
              headers: {'location': location},
            );
          }
          return http.StreamedResponse(media(), 200);
        });
      });

  Future<void> waitFor(File file) async {
    for (var i = 0; i < 200 && !file.existsSync(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(file.existsSync(), isTrue, reason: 'saved');
  }

  setUp(() async {
    storage = Directory.systemTemp.createTempSync('lingua_srs_recordings_');
    messenger.setMockMethodCallHandler(pathProvider, (_) async => storage.path);
    player = _FakePlayer();
    requested = [];
    redirectTo = null;
    media = () => Stream.value(List.filled(300, 1));
    service = AudioService.withPlayers(
      player: player,
      tts: _FakeTts(),
      offlineTts: false,
    );
    // The service opens its cache on its own.
    for (
      var i = 0;
      i < 200 && !Directory('${storage.path}/audio_cache').existsSync();
      i++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  });

  tearDown(() {
    service.dispose();
    messenger.setMockMethodCallHandler(pathProvider, null);
    storage.deleteSync(recursive: true);
  });

  group('an http:// recording (#643)', () {
    test('is downloaded over HTTPS and played, in one request', () async {
      await withServer(() => service.playAudio(link));

      // A server can take seconds to answer each request.
      expect(requested, [secureLink]);
      expect(
        (player.played.single as DeviceFileSource).path,
        savedCopy(link).path,
      );
    });

    test('that is long is streamed from where it redirects to, over '
        'HTTPS, while it downloads', () async {
      redirectTo = 'http://cdn.example.com/sushi.mp3';
      const end = 'https://cdn.example.com/sushi.mp3';
      final body = StreamController<List<int>>();
      media = () => body.stream;

      await withServer(() async {
        await service.playAudio(link);
        expect((player.played.single as UrlSource).url, end);
        expect(savedCopy(link).existsSync(), isFalse);

        body.add(List.filled(300, 1));
        unawaited(body.close());
        await waitFor(savedCopy(link));
      });

      expect(requested, [secureLink, end]);
    });

    test('is downloaded ahead over HTTPS, then found under its link', () async {
      await withServer(() async {
        service.prefetchAudios([link]);
        await waitFor(savedCopy(link));
        await service.playAudio(link);
      });

      expect(requested, [secureLink]);
      expect(player.played.single, isA<DeviceFileSource>());
    });

    test('still plays from a copy saved before', () async {
      savedCopy(link).writeAsBytesSync(List.filled(300, 1));

      await withServer(() => service.playAudio(link));

      expect(
        (player.played.single as DeviceFileSource).path,
        savedCopy(link).path,
      );
      expect(requested, isEmpty);
    });
  });

  group('onFailed', () {
    // On the device, so no download outlives the test.
    const clip = '/clips/sushi.mp3';

    test('is called when a recording cannot be loaded', () async {
      player.error = Exception('cannot load');
      var failures = 0;

      await service.playAudio(clip, onFailed: () => failures++);

      expect(failures, 1);
      expect(service.isPlaying, isFalse);
    });

    test('is not called when it plays', () async {
      var failures = 0;

      await service.playAudio(clip, onFailed: () => failures++);

      expect(failures, 0);
    });

    test('is not called once stopped', () async {
      final gate = Completer<void>();
      player
        ..error = Exception('cannot load')
        ..gate = gate.future;
      var failures = 0;

      final playing = service.playAudio(clip, onFailed: () => failures++);
      await pumpEventQueue();
      expect(player.played, hasLength(1));
      await service.stop();
      gate.complete();
      await playing;

      expect(failures, 0);
    });
  });
}

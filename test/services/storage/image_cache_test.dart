import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingua_srs/services/http/lesson_media_url.dart';
import 'package:lingua_srs/services/storage/image_cache_service.dart';
import 'package:lingua_srs/widgets/markdown/cached_markdown_image.dart';
import 'package:lingua_srs/widgets/markdown/markdown_content.dart';

/// A 1x1 PNG.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

class _Server {
  int requests = 0;
  final urls = <String>[];
  int status = 200;
  String? contentType = 'image/png';
  List<int> body = _png;
  Duration delay = Duration.zero;

  MockClient get client => MockClient((request) async {
    requests++;
    urls.add('${request.url}');
    await Future<void>.delayed(delay);
    return http.Response.bytes(
      body,
      status,
      headers: {'content-type': ?contentType},
    );
  });
}

void main() {
  late Directory directory;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('lingua_srs_image_cache_');
  });
  tearDown(() => directory.deleteSync(recursive: true));

  ImageCacheService cacheFor(_Server server) => ImageCacheService(
    client: server.client,
    directory: () async => Directory('${directory.path}/images'),
  );

  group('ImageCacheService', () {
    const url = 'https://example.com/a.png';

    test('downloads once and then serves the saved copy', () async {
      final server = _Server();
      final cache = cacheFor(server);

      final first = await cache.fetch(url);
      final second = await cache.fetch(url);

      expect(first, isNotNull);
      expect(await first!.readAsBytes(), _png);
      expect(second!.path, first.path);
      expect(server.requests, 1);
    });

    test('keeps images across restarts', () async {
      await cacheFor(_Server()).fetch(url);

      final later = _Server();
      final file = await cacheFor(later).fetch(url);

      expect(file, isNotNull);
      expect(later.requests, 0);
    });

    test('images asked for at once are downloaded once', () async {
      final server = _Server()..delay = const Duration(milliseconds: 30);
      final cache = cacheFor(server);

      final files = await Future.wait([
        cache.fetch(url),
        cache.fetch(url),
        cache.fetch(url),
      ]);

      expect(server.requests, 1);
      expect(files.every((file) => file != null), isTrue);
    });

    test('a failed download is not remembered', () async {
      final server = _Server()..status = 404;
      final cache = cacheFor(server);

      expect(await cache.fetch(url), isNull);
      server.status = 200;
      expect(await cache.fetch(url), isNotNull);
      expect(server.requests, 2);
    });

    test('pages, JSON, SVG and empty bodies are not kept', () async {
      for (final type in ['text/html; charset=utf-8', 'application/json']) {
        final server = _Server()..contentType = type;
        expect(
          await cacheFor(server).fetch('https://example.com/$type'),
          isNull,
        );
      }
      final svg = _Server()..contentType = 'image/svg+xml';
      expect(await cacheFor(svg).fetch('https://example.com/a.svg'), isNull);
      final empty = _Server()..body = [];
      expect(await cacheFor(empty).fetch('https://example.com/empty'), isNull);
    });

    test('a missing or generic content type is trusted', () async {
      for (final type in [null, 'application/octet-stream', 'image/jpeg']) {
        final server = _Server()..contentType = type;
        expect(
          await cacheFor(server).fetch('https://example.com/$type'),
          isNotNull,
          reason: '$type',
        );
      }
    });

    test('only http and https images are cached', () async {
      final server = _Server();
      final cache = cacheFor(server);

      expect(
        ImageCacheService.isCacheable('https://example.com/a.png'),
        isTrue,
      );
      expect(ImageCacheService.isCacheable('http://example.com/a.png'), isTrue);
      for (final other in [
        'data:image/png;base64,AAAA',
        'a.png',
        'file:///a',
      ]) {
        expect(ImageCacheService.isCacheable(other), isFalse, reason: other);
        expect(await cache.fetch(other), isNull);
      }
      expect(server.requests, 0);
    });

    test('an http:// image is downloaded over HTTPS (#643)', () async {
      final server = _Server();

      expect(
        await cacheFor(server).fetch('http://example.com/a.png'),
        isNotNull,
      );
      expect(server.urls, ['https://example.com/a.png']);
    });

    test('the address to show an image from is never http://', () async {
      final requested = <String>[];
      var online = true;
      final cache = ImageCacheService(
        client: MockClient((request) async {
          if (!online) throw http.ClientException('offline');
          requested.add('${request.url}');
          return request.url.host == 'example.com'
              ? http.Response(
                  '',
                  302,
                  headers: {'location': 'http://cdn.example.org/a.svg'},
                )
              : http.Response('<svg/>', 200);
        }),
        directory: () async => directory,
      );

      const link = 'http://example.com/a.svg';
      const end = 'https://cdn.example.org/a.svg';
      expect(await cache.networkAddress(link), end);
      expect(requested, ['https://example.com/a.svg', end]);

      online = false;
      expect(await cache.networkAddress(link), isNull);
    });

    test('a copy saved from an http:// link is still found', () async {
      const link = 'http://example.com/a.png';
      // Saved under the hash of the link as written, as before #643.
      final name = sha1.convert(utf8.encode(link));
      final saved =
          File('${directory.path}/images${Platform.pathSeparator}$name')
            ..createSync(recursive: true)
            ..writeAsBytesSync(_png);
      final server = _Server();

      expect((await cacheFor(server).fetch(link))?.path, saved.path);
      expect(server.requests, 0);
    });

    test('evict and clear make the next fetch download again', () async {
      final server = _Server();
      final cache = cacheFor(server);

      await cache.fetch(url);
      await cache.evict(url);
      await cache.fetch(url);
      expect(server.requests, 2);

      await cache.clear();
      await cache.fetch(url);
      expect(server.requests, 3);
    });
  });

  group('Markdown images', () {
    late ImageCacheService original;
    setUp(() => original = ImageCacheService.instance);
    tearDown(() => ImageCacheService.instance = original);

    Future<void> pumpImage(WidgetTester tester, String url) =>
        tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: CachedMarkdownImage(url: url)),
          ),
        );

    testWidgets('shows the saved copy from disk', (tester) async {
      final file = File('${directory.path}/saved.png')..writeAsBytesSync(_png);
      ImageCacheService.instance = _FixedCache(file);

      await pumpImage(tester, 'https://example.com/a.png');
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.pump();

      final image = tester.widget<Image>(find.byType(Image));
      expect(image.image, isA<FileImage>());
      expect((image.image as FileImage).file.path, file.path);
    });

    testWidgets('falls back to the network when it cannot be saved', (
      tester,
    ) async {
      ImageCacheService.instance = _FixedCache(null);

      await pumpImage(tester, 'https://example.com/a.png');
      await tester.pump();

      expect(
        tester.widget<Image>(find.byType(Image)).image,
        isA<NetworkImage>(),
      );
    });

    testWidgets('an http:// image falls back to HTTPS (#643)', (tester) async {
      final cache = _FixedCache(null);
      ImageCacheService.instance = cache;

      await pumpImage(tester, 'http://example.com/a.png');
      await tester.pump();

      expect(cache.asked, ['http://example.com/a.png']);
      final image = tester.widget<Image>(find.byType(Image)).image;
      expect((image as NetworkImage).url, 'https://example.com/a.png');
    });

    testWidgets('an image that cannot be reached shows as broken', (
      tester,
    ) async {
      ImageCacheService.instance = _FixedCache(null, reachable: false);

      await pumpImage(tester, 'https://example.com/a.png');
      await tester.pump();

      expect(find.byType(Image), findsNothing);
      expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);
    });

    testWidgets('on the web, an image without CORS falls back to <img>', (
      tester,
    ) async {
      ImageCacheService.instance = _FixedCache(null);

      await pumpImage(tester, 'https://example.com/a.png');
      await tester.pump();

      // Most image hosts send no CORS headers, so the renderer cannot read
      // their images; the browser can still show them in an <img> (#277).
      final image = tester.widget<Image>(find.byType(Image)).image;
      expect(
        (image as NetworkImage).webHtmlElementStrategy,
        WebHtmlElementStrategy.fallback,
      );
    });

    testWidgets('a URL the cache does not handle is not looked up', (
      tester,
    ) async {
      final cache = _FixedCache(null);
      ImageCacheService.instance = cache;

      await pumpImage(tester, 'assets/a.png');

      expect(cache.asked, isEmpty);
    });

    testWidgets('Markdown images go through the cache', (tester) async {
      final cache = _FixedCache(null);
      ImageCacheService.instance = cache;

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MarkdownContent(
              content: '![pear](https://example.com/p.png)',
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(CachedMarkdownImage), findsOneWidget);
      expect(cache.asked, ['https://example.com/p.png']);
    });
  });
}

class _FixedCache extends ImageCacheService {
  _FixedCache(this.file, {this.reachable = true});

  final bool reachable;

  final File? file;
  final List<String> asked = [];

  @override
  Future<File?> fetch(String url) async {
    asked.add(url);
    return file;
  }

  @override
  Future<String?> networkAddress(String url) async =>
      reachable ? lessonMediaUrl(url) : null;
}

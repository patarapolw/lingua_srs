/// Fetches a lesson's audio and images, never without encryption: over HTTPS
/// when the link says `http://`, and when a server redirects to one (#643).
library;

import 'dart:async';

import 'package:http/http.dart' as http;

import 'lesson_media_url.dart';

/// How many redirects are followed, as many as `package:http` does. A server
/// that sends HTTPS back to `http://` ends here: asked over HTTPS again, it
/// redirects forever.
const _maxRedirects = 5;

const _redirects = {301, 302, 303, 307, 308};

/// Asks for [url] and follows its redirects one by one, each over HTTPS
/// ([lessonMediaUrl]). Returns the answer and the address it came from.
/// The body arrives after this completes, and must be read or dropped.
Future<(http.StreamedResponse, Uri)> openLessonMedia(
  http.Client client,
  String url,
) async {
  var uri = Uri.parse(lessonMediaUrl(url));
  for (var i = 0; i <= _maxRedirects; i++) {
    final request = http.Request('GET', uri)
      ..followRedirects = false
      ..headers['User-Agent'] =
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36';
    final response = await client.send(request);
    final location = response.headers['location'];
    if (!_redirects.contains(response.statusCode) || location == null) {
      return (response, uri);
    }
    _discard(response);
    uri = Uri.parse(lessonMediaUrl('${uri.resolve(location)}'));
  }
  throw http.ClientException('Too many redirects', uri);
}

/// Drops a body that isn't read, so its connection is freed.
void _discard(http.StreamedResponse response) =>
    unawaited(response.stream.listen(null).cancel());

/// Downloads a lesson's audio or image at [url].
Future<http.Response> getLessonMedia(http.Client client, String url) async {
  final (response, _) = await openLessonMedia(client, url);
  return http.Response.fromStream(response);
}

/// The address a lesson's audio or image [url] ends up at, for a player or a
/// widget that fetches it itself and would follow a redirect to `http://`.
/// Not for the web, where the browser refuses those itself, and doesn't let
/// the app follow redirects one by one.
Future<String> resolveLessonMedia(http.Client client, String url) async {
  final (response, uri) = await openLessonMedia(client, url);
  _discard(response);
  return '$uri';
}

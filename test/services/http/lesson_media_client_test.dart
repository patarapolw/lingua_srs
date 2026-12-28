import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingua_srs/services/http/lesson_media_client.dart';

void main() {
  late List<String> requested;

  /// A server that redirects as [redirects] says, and answers the rest.
  http.Client server(Map<String, String> redirects, {int status = 302}) =>
      MockClient((request) async {
        // A redirect the client followed itself could go to http://.
        expect(request.followRedirects, isFalse);
        requested.add('${request.url}');
        final location = redirects['${request.url}'];
        return location == null
            ? http.Response('media', 200)
            : http.Response('', status, headers: {'location': location});
      });

  setUp(() => requested = []);

  for (final status in [301, 302, 303, 307, 308]) {
    test('a $status to http:// is followed over HTTPS', () async {
      final client = server({
        'https://a.com/sushi.mp3': 'http://b.com/sushi.mp3',
      }, status: status);

      final response = await getLessonMedia(client, 'http://a.com/sushi.mp3');

      expect(response.body, 'media');
      expect(requested, ['https://a.com/sushi.mp3', 'https://b.com/sushi.mp3']);
    });
  }

  test('resolves to where the redirects end, relative ones included', () async {
    final client = server({
      'https://a.com/x/1': '../y/2',
      'https://a.com/y/2': '//b.com/3',
      'https://b.com/3': 'http://c.com:80/4?u=1',
    });

    expect(
      await resolveLessonMedia(client, 'https://a.com/x/1'),
      'https://c.com/4?u=1',
    );
    expect(requested.every((url) => url.startsWith('https://')), isTrue);
  });

  test('a server that sends HTTPS back to http:// fails', () async {
    final client = server({'https://a.com/1': 'http://a.com/1'});

    await expectLater(
      getLessonMedia(client, 'http://a.com/1'),
      throwsA(isA<http.ClientException>()),
    );
    expect(requested.toSet(), {'https://a.com/1'});
    expect(requested, hasLength(6));
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/http/lesson_media_url.dart';

void main() {
  test('http:// addresses are fetched over https://', () {
    const expected = {
      'http://example.com/a.mp3': 'https://example.com/a.mp3',
      'HTTP://example.com/a.mp3': 'https://example.com/a.mp3',
      ' http://example.com/a.mp3 ': 'https://example.com/a.mp3',
      'http://example.com': 'https://example.com',
      // Encoded and plain characters stay as they are written.
      'http://example.com/すし%20a.mp3?u=http://b.com:80/#t':
          'https://example.com/すし%20a.mp3?u=http://b.com:80/#t',
      // Port 80 speaks http only; another port is kept.
      'http://example.com:80/a.mp3': 'https://example.com/a.mp3',
      'http://example.com:8080/a.mp3': 'https://example.com:8080/a.mp3',
      'http://example.com:8000': 'https://example.com:8000',
      // Local servers get no exception.
      'http://192.168.1.5/a.mp3': 'https://192.168.1.5/a.mp3',
      'http://localhost:8080/a.mp3': 'https://localhost:8080/a.mp3',
      'http://[::1]:80/a.mp3': 'https://[::1]/a.mp3',
    };
    for (final MapEntry(key: url, value: secure) in expected.entries) {
      expect(lessonMediaUrl(url), secure, reason: url);
    }
  });

  test('anything else is left as it is', () {
    for (final url in [
      'https://example.com:80/a.mp3',
      'assets/a.png',
      '/clips/a.mp3',
      'data:image/png;base64,AAAA',
      'httpx://example.com',
      '',
    ]) {
      expect(lessonMediaUrl(url), url);
    }
  });
}

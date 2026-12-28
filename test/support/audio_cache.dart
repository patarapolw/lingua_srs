import 'dart:io';

/// Waits until an `AudioService` that keeps its files in [storage] has made
/// its cache folder there. It makes it in the background as it starts, and
/// deleting [storage] at that moment fails with "Directory not empty".
/// Gives up after half a second, for a service that never gets to it, as in
/// a widget test's fake time.
Future<void> audioCacheMade(Directory storage) async {
  final cache = Directory('${storage.path}/audio_cache');
  for (var i = 0; i < 50 && !cache.existsSync(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

/// Loads, on the web, the font that code is written in.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:http/http.dart' as http;

/// Code names the font family `monospace`, which Android has. On the web
/// Flutter knows only the fonts it was given, not the browser's, so it draws
/// an unknown family with Roboto, whose letters differ in width. [load]
/// gives it Android's own monospace font, Droid Sans Mono, under that name,
/// so code looks the same in both.
abstract final class MonospaceFont {
  /// The family code asks for, and the font is registered as.
  static const family = 'monospace';

  /// The whole font on Google Fonts, about 75 kB to download. Characters it
  /// lacks, such as Hangul, come from the fallback fonts, as on Android.
  static final url = Uri.https(
    'fonts.gstatic.com',
    '/s/droidsansmono/v21/6NUO8FuJNQ2MbkrZ5-J8lKFrp7phfg.ttf',
  );

  /// Downloads and registers the font; does nothing off the web. Text
  /// already shown is drawn again once it arrives. If it can't be
  /// downloaded, code stays in Roboto until the page is loaded again.
  static Future<void> load({
    bool enabled = kIsWeb,
    Future<Uint8List> Function(Uri url) fetch = _fetch,
    Future<void> Function(String family, Uint8List bytes) register = _register,
  }) async {
    if (!enabled) return;
    try {
      await register(family, await fetch(url));
    } catch (error) {
      debugPrint('Could not load the monospace font: $error');
    }
  }

  static Future<Uint8List> _fetch(Uri url) async {
    final response = await http.get(url);
    if (response.statusCode != 200) {
      throw http.ClientException('HTTP ${response.statusCode}', url);
    }
    return response.bodyBytes;
  }

  static Future<void> _register(String family, Uint8List bytes) => (FontLoader(
    family,
  )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
}

/// Loads, on the web, each Han language's own Noto font for the library's
/// text, so Japanese, Chinese and Korean are drawn with their own shapes
/// (#474).
library;

import 'dart:async';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:http/http.dart' as http;

import '../languages/han_locale.dart';

/// Off the web, the system draws a Han character with the shapes of the
/// text's locale ([HanLocale]). On the web Flutter picks one Noto CJK font
/// for the whole page, by the browser's language, whatever a text's locale.
/// So for each Han language in the library, [load] downloads its Noto font
/// from Google Fonts: only the slices of it that have the library's
/// characters, as Flutter's own fallback does. Each slice is a font family
/// of its own, and [fallbackFor] lists a language's, for the
/// `fontFamilyFallback` of its text: they come before Flutter's own
/// fallback fonts, so they draw the characters they have.
abstract final class HanFonts {
  /// The longest [load] is waited for as the app opens. Past it the app
  /// opens anyway, with the browser language's shapes until the fonts
  /// arrive.
  static const timeout = Duration(seconds: 3);

  /// Google Fonts' stylesheet of [font], which lists its slices: their
  /// files and the characters in each.
  static Uri stylesheetOf(String font) => Uri.https(
    'fonts.googleapis.com',
    '/css2',
    {'family': font, 'display': 'swap'},
  );

  /// The family of [font]'s slice [index] once loaded: a name of the app's
  /// own, so it is never mistaken for the fonts Flutter loads.
  static String familyOf(String font, int index) => 'Lingua $font $index';

  static bool? _enabledOverride;

  /// Whether [load] does anything: on the web only.
  static bool get enabled => _enabledOverride ?? kIsWeb;

  /// The loaded slices' families of each font ([HanLocale.notoFontOf]), in
  /// the order of the font's stylesheet. Changes as slices arrive, so that
  /// text names them.
  static final ValueNotifier<Map<String, List<String>>> families =
      ValueNotifier(const {});

  /// The [families] of [locale]'s font: none until [load] has loaded some.
  static List<String> fallbackFor(Locale? locale) =>
      families.value[HanLocale.notoFontOf(locale)] ?? const [];

  /// Each font's slices, read from its stylesheet once.
  static final Map<String, Future<FontSlices>> _slices = {};

  /// The slices loaded or being loaded, by font, each with its download, so
  /// that a [load] waits for the slices an earlier one is still loading.
  static final Map<String, Map<int, Future<void>>> _requested = {};

  /// The slices loaded, by font, in order.
  static final Map<String, List<int>> _loadedSlices = {};

  /// The characters covered by a loaded slice, of any font.
  static final Set<int> _covered = {};

  /// Whether a slice already loaded has [codePoint]. [FallbackFonts]
  /// leaves such characters to these fonts.
  static bool covers(int codePoint) => _covered.contains(codePoint);

  static Future<String> Function(Uri url) _fetchText = _get;
  static Future<Uint8List> Function(Uri url) _fetchBytes = _getBytes;
  static Future<void> Function(String family, Uint8List bytes) _register =
      _loadFont;

  @visibleForTesting
  static void debugOverride({
    bool? enabled,
    Future<String> Function(Uri url)? fetchText,
    Future<Uint8List> Function(Uri url)? fetchBytes,
    Future<void> Function(String family, Uint8List bytes)? register,
  }) {
    _enabledOverride = enabled;
    _fetchText = fetchText ?? _get;
    _fetchBytes = fetchBytes ?? _getBytes;
    _register = register ?? _loadFont;
  }

  @visibleForTesting
  static void debugReset() {
    debugOverride();
    _slices.clear();
    _requested.clear();
    _loadedSlices.clear();
    _covered.clear();
    families.value = const {};
  }

  /// Loads the slices of each language's font that have the characters of
  /// its texts ([textsByLanguage], by language tag or language switch key),
  /// and that weren't loaded before. Languages not written with Han
  /// characters are passed over. Completes once they are loaded, or failed
  /// to, those an earlier call is still loading too: a failure leaves those
  /// characters to Flutter's own fallback.
  static Future<void> load(
    Map<String, Iterable<String>> textsByLanguage,
  ) async {
    if (!enabled) return;
    final wanted = <String, Set<int>>{};
    for (final MapEntry(key: language, value: texts)
        in textsByLanguage.entries) {
      final font = HanLocale.notoFontOf(HanLocale.of(language));
      if (font == null) continue;
      final characters = wanted.putIfAbsent(font, () => {});
      for (final text in texts) {
        for (final rune in text.runes) {
          if (HanLocale.isLanguageSpecific(rune)) characters.add(rune);
        }
      }
    }
    await Future.wait([
      for (final MapEntry(key: font, value: characters) in wanted.entries)
        if (characters.isNotEmpty) _loadSlicesOf(font, characters),
    ]);
  }

  static Future<void> _loadSlicesOf(String font, Set<int> characters) async {
    final FontSlices slices;
    try {
      slices = await (_slices[font] ??= _fetchText(stylesheetOf(font))
          .then(FontSlices.parse));
    } catch (error) {
      _slices.remove(font);
      debugPrint('Could not read the slices of $font: $error');
      return;
    }
    final requested = _requested.putIfAbsent(font, () => {});
    await Future.wait([
      for (final slice in slices.covering(characters))
        requested[slice.index] ??= _loadSlice(font, slice).then((loaded) {
          if (!loaded) requested.remove(slice.index);
        }),
    ]);
  }

  static Future<bool> _loadSlice(String font, FontSlice slice) async {
    try {
      final bytes = await _fetchBytes(slice.url);
      await _register(familyOf(font, slice.index), bytes);
    } catch (error) {
      debugPrint('Could not load $font slice ${slice.index}: $error');
      return false;
    }
    _covered.addAll(slice.codePoints);
    final loaded = {...?_loadedSlices[font], slice.index}.toList()..sort();
    _loadedSlices[font] = loaded;
    families.value = {
      ...families.value,
      font: [for (final index in loaded) familyOf(font, index)],
    };
    return true;
  }

  static Future<String> _get(Uri url) async {
    final response = await http.get(url);
    if (response.statusCode != 200) {
      throw http.ClientException('HTTP ${response.statusCode}', url);
    }
    return response.body;
  }

  static Future<Uint8List> _getBytes(Uri url) async {
    final response = await http.get(url);
    if (response.statusCode != 200) {
      throw http.ClientException('HTTP ${response.statusCode}', url);
    }
    return response.bodyBytes;
  }

  static Future<void> _loadFont(String family, Uint8List bytes) => (FontLoader(
    family,
  )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
}

/// One slice of a font in a Google Fonts stylesheet: the file with some of
/// its characters.
@immutable
class FontSlice {
  /// Its place in the stylesheet.
  final int index;
  final Uri url;

  /// The characters in it, as ranges of code points, both ends included.
  final List<(int, int)> ranges;

  const FontSlice(this.index, this.url, this.ranges);

  /// Its characters, but for a range wider than a plane: a slice for all
  /// of Unicode has no unicode-range and is matched by nothing.
  Iterable<int> get codePoints sync* {
    for (final (first, last) in ranges) {
      if (last - first > 0xFFFF) continue;
      for (var codePoint = first; codePoint <= last; codePoint++) {
        yield codePoint;
      }
    }
  }
}

/// The slices of a font in a Google Fonts stylesheet
/// ([HanFonts.stylesheetOf]), and which has each character.
class FontSlices {
  final List<FontSlice> slices;
  final Map<int, FontSlice> _sliceOf;

  FontSlices(this.slices)
    : _sliceOf = {
        for (final slice in slices.reversed)
          for (final codePoint in slice.codePoints) codePoint: slice,
      };

  /// The slices that have any of [characters], in their order. A character
  /// in more than one is looked for in the first.
  List<FontSlice> covering(Iterable<int> characters) {
    final found = {for (final codePoint in characters) ?_sliceOf[codePoint]};
    return found.toList()..sort((a, b) => a.index.compareTo(b.index));
  }

  static final _fontFace = RegExp(r'@font-face\s*\{([^}]*)\}');
  static final _source = RegExp(r'src:\s*url\(([^)]+)\)');
  static final _unicodeRange = RegExp(r'unicode-range:\s*([^;}]+)');

  static FontSlices parse(String css) {
    final slices = <FontSlice>[];
    for (final face in _fontFace.allMatches(css)) {
      final block = face.group(1)!;
      final source = _source.firstMatch(block)?.group(1)?.trim();
      final url = source == null
          ? null
          : Uri.tryParse(source.replaceAll(RegExp('^[\'"]|[\'"]\$'), ''));
      if (url == null) continue;
      final ranges = _unicodeRange.firstMatch(block)?.group(1);
      slices.add(
        FontSlice(
          slices.length,
          url,
          ranges == null ? const [(0, 0x10FFFF)] : _parseRanges(ranges),
        ),
      );
    }
    return FontSlices(slices);
  }

  /// `U+4e00, U+4e03-4e04, U+30??` as ranges.
  static List<(int, int)> _parseRanges(String text) => [
    for (final part in text.split(',')) ?_parseRange(part.trim()),
  ];

  static (int, int)? _parseRange(String part) {
    if (!part.toUpperCase().startsWith('U+')) return null;
    final value = part.substring(2);
    if (value.contains('?')) {
      final first = int.tryParse(value.replaceAll('?', '0'), radix: 16);
      final last = int.tryParse(value.replaceAll('?', 'f'), radix: 16);
      return first == null || last == null ? null : (first, last);
    }
    final [start, ...end] = value.split('-');
    final first = int.tryParse(start, radix: 16);
    final last = end.isEmpty ? first : int.tryParse(end.first, radix: 16);
    return first == null || last == null ? null : (first, last);
  }
}

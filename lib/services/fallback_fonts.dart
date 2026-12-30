/// Loads the fonts for the library's Korean, Chinese and other non-Latin text
/// before the web demo first shows it, so it never flashes as tofu.
library;

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'han_fonts.dart';

/// On the web, Flutter draws text with Roboto only, until it finds
/// characters Roboto lacks: then it downloads the Noto fonts for them from
/// Google Fonts and draws again. Until they arrive, those characters show as
/// boxes ("tofu"), on every screen that first shows them, after every page
/// load, even when the browser has the font files cached. [preload] lays the
/// characters out off screen while the app is still loading, and waits until
/// their fonts have arrived.
abstract final class FallbackFonts {
  /// The longest [preload] waits for fonts: past it the app opens anyway,
  /// and late fonts replace the tofu when they arrive.
  static const timeout = Duration(seconds: 3);

  /// How long after a font arrives [preload] waits for more, before it
  /// takes them all to be there: Flutter tells of fonts as each batch
  /// arrives, not when the last one has.
  static const settle = Duration(milliseconds: 200);

  /// Symbols the app's own screens show that Roboto lacks, such as the
  /// study card's KO → EN chip and its ✓/✗ counts: [preload] loads them
  /// whatever the library holds. Add a symbol here when a screen starts
  /// showing one outside Latin, Greek and Cyrillic.
  static const appSymbols = '←→↔↵⇒⌘⌫✓✗➔';

  /// The characters already laid out by [preload]: their fonts are loaded,
  /// or failed to, so a later call (after a restore, say) doesn't wait again.
  static final Set<int> _requested = {};

  static bool? _enabledOverride;

  /// Whether [preload] does anything: on the web only. Elsewhere the
  /// system's own fonts draw every script.
  static bool get enabled => _enabledOverride ?? kIsWeb;

  @visibleForTesting
  static set debugEnabled(bool? value) => _enabledOverride = value;

  /// What tells of new fonts; Flutter's `fontsChange` message in the app.
  static Listenable? _fontsChangedOverride;

  @visibleForTesting
  static set debugFontsChanged(Listenable? value) =>
      _fontsChangedOverride = value;

  /// Lays out a text with the characters; replaced in tests, which have no
  /// web engine to download fonts.
  static void Function(String text) _layout = _layoutParagraph;

  @visibleForTesting
  static set debugLayout(void Function(String text)? value) =>
      _layout = value ?? _layoutParagraph;

  @visibleForTesting
  static void debugReset() {
    _requested.clear();
    _enabledOverride = null;
    _fontsChangedOverride = null;
    _layout = _layoutParagraph;
  }

  /// What the web's Roboto has of the letters and marks of IPA and the
  /// accents after them (U+0250 to U+036F).
  static final _robotoHas = 'əʼˆˇˉ˘˙˚˛˜˝˳\u0300\u0301\u0303\u0309\u030f\u0323'
      .runes
      .toSet();

  /// Whether Roboto, the web's only font until fallbacks load, lacks
  /// [codePoint]: everything but Latin, Greek, Cyrillic, punctuation and
  /// common symbols. Over-reaching only makes [preload] wait for nothing,
  /// up to [timeout]; under-reaching lets a rare symbol flash, so the
  /// ranges left out are only ones Roboto is known to cover.
  static bool needsFallback(int codePoint) {
    // How a word sounds, in IPA: Roboto has only its ə, and the marks and
    // accents that other text has too.
    if (codePoint >= 0x0250 && codePoint < 0x0370) {
      return !_robotoHas.contains(codePoint);
    }
    if (codePoint < 0x0530) return false; // Latin, Greek, Cyrillic
    if (codePoint >= 0x1E00 && codePoint < 0x2C00) {
      return false; // Latin and Greek extended, punctuation, symbols
    }
    if (codePoint >= 0xFE00 && codePoint < 0xFE10) {
      return false; // variation selectors
    }
    if (codePoint >= 0xFFF0 && codePoint <= 0xFFFF) {
      return false; // specials
    }
    return true;
  }

  /// The characters of [texts] that need a fallback font, with
  /// [appSymbols], that no earlier [preload] asked for, each once. Those a
  /// language's own font has ([HanFonts.covers]) are left to it.
  static String charactersToLoad(Iterable<String> texts) {
    final found = <int>{
      for (final rune in appSymbols.runes)
        if (!_requested.contains(rune)) rune,
    };
    for (final text in texts) {
      for (final rune in text.runes) {
        if (needsFallback(rune) &&
            !_requested.contains(rune) &&
            !HanFonts.covers(rune)) {
          found.add(rune);
        }
      }
    }
    return String.fromCharCodes(found);
  }

  /// Loads the fonts for the characters of [texts] that Roboto lacks, and
  /// for [appSymbols], and completes once they have arrived (or after [timeout]). Does nothing
  /// off the web, or when every such character was asked for before.
  static Future<void> preload(Iterable<String> texts) async {
    if (!enabled) return;
    final characters = charactersToLoad(texts);
    if (characters.isEmpty) return;
    _requested.addAll(characters.runes);

    final fontsChanged =
        _fontsChangedOverride ?? PaintingBinding.instance.systemFonts;
    final done = Completer<void>();
    Timer? settled;
    void finish() {
      if (!done.isCompleted) done.complete();
    }

    void onFontsChanged() {
      settled?.cancel();
      settled = Timer(settle, finish);
    }

    fontsChanged.addListener(onFontsChanged);
    final timedOut = Timer(timeout, finish);
    try {
      _layout(characters);
      await done.future;
    } finally {
      fontsChanged.removeListener(onFontsChanged);
      timedOut.cancel();
      settled?.cancel();
    }
  }

  /// Lays [text] out as a paragraph, which makes the web engine find the
  /// characters its fonts lack and download fonts for them.
  static void _layoutParagraph(String text) {
    final builder = ui.ParagraphBuilder(ui.ParagraphStyle())..addText(text);
    builder.build()
      ..layout(const ui.ParagraphConstraints(width: 1000))
      ..dispose();
  }
}

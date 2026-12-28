import 'dart:ui' show Color;

import '../reading_style.dart';

/// The colours of Chinese tones, in the order Pleco gives Mandarin's: red,
/// green, blue and purple for tones 1 to 4. The shades are ones that read
/// well as text on the app's light and dark cards.
abstract final class ToneColors {
  static const _red = (light: Color(0xFFB92323), dark: Color(0xFFFF8A80));
  static const _green = (light: Color(0xFF256B29), dark: Color(0xFF81C995));
  static const _blue = (light: Color(0xFF1565C0), dark: Color(0xFF8AB4F8));
  static const _purple = (light: Color(0xFF7B1FA2), dark: Color(0xFFD7A1F9));
  static const _grey = (light: Color(0xFF616161), dark: Color(0xFFB0B0B0));
  static const _gold = (light: Color(0xFF835C00), dark: Color(0xFFF5C451));
  static const _teal = (light: Color(0xFF006B75), dark: Color(0xFF5DD5DC));

  /// Mandarin's four tones, then the neutral tone (5).
  static const mandarin = <ToneColor>[_red, _green, _blue, _purple, _grey];

  /// Cantonese's six tones.
  static const cantonese = <ToneColor>[
    _red,
    _green,
    _blue,
    _purple,
    _gold,
    _teal,
  ];
}

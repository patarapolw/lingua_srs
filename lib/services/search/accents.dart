/// Search that finds a word typed without its accents.
library;

import 'package:unorm_dart/unorm_dart.dart' as unorm;

/// Compares text with what was typed in a search box: `ecole` finds
/// `école`, since many keyboards make accents slow to type. A typed accent
/// still counts: `pêche` doesn't find `péché`.
///
/// Only Latin letters lose their accents. In other scripts such marks make
/// another letter, as for Japanese が.
abstract final class Accents {
  static final _accented = RegExp(
    '[\u00c0-\u00d6\u00d8-\u00f6\u00f8-\u024f\u1e00-\u1eff]|[\u0300-\u036f]',
  );
  static final _marks = RegExp('[\u0300-\u036f]');
  static final _latinWithMarks = RegExp('([A-Za-z])[\u0300-\u036f]+');

  /// Letters that Unicode doesn't write as a letter and a mark.
  static const _letters = {
    'œ': 'oe',
    'Œ': 'OE',
    'æ': 'ae',
    'Æ': 'AE',
    'ß': 'ss',
    'ø': 'o',
    'Ø': 'O',
    'ł': 'l',
    'Ł': 'L',
    'đ': 'd',
    'Đ': 'D',
  };

  /// [text] with its Latin letters unaccented: `cœur brisé` as
  /// `coeur brise`.
  static String fold(String text) {
    if (!_accented.hasMatch(text)) return text;
    return text
        .replaceAllMapped(_accented, (match) {
          final letter = match[0]!;
          if (_marks.hasMatch(letter)) return letter;
          return _letters[letter] ?? unorm.nfd(letter).replaceAll(_marks, '');
        })
        .replaceAllMapped(_latinWithMarks, (match) => match[1]!);
  }

  /// Whether [query] is somewhere in [text], ignoring case, and the accents
  /// [query] leaves out.
  static bool contains(String text, String query) {
    final lower = text.toLowerCase();
    final wanted = query.toLowerCase();
    return lower.contains(wanted) || fold(lower).contains(wanted);
  }
}

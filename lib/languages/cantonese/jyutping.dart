import '../reading_style.dart';

/// Jyutping (`hok6 saang1`), split into its syllables to be shown.
abstract final class Jyutping {
  /// [text] in pieces, each syllable with its tone. With [raised], tone
  /// numbers are written raised (`hok⁶ saang¹`). A tone that changes
  /// (`joeng4-2`) counts as the one it is said in. Everything that is no
  /// syllable with a tone number is left as it is.
  static List<ReadingPart> parts(String text, {bool raised = false}) {
    final parts = <ReadingPart>[];
    var last = 0;
    for (final match in _syllable.allMatches(text)) {
      if (match.start > last) {
        parts.add((text: text.substring(last, match.start), tone: null));
      }
      final tones = match[2]!;
      parts.add((
        text: raised
            ? '${match[1]}${tones.split('').map((c) => _raised[c] ?? c).join()}'
            : match[0]!,
        tone: int.parse(tones[tones.length - 1]),
      ));
      last = match.end;
    }
    if (last < text.length) {
      parts.add((text: text.substring(last), tone: null));
    }
    return parts;
  }

  // An initial, a final (or m or ng alone) and a tone, which can change to
  // another. No letter before it and no digit after it, so MP3 is none.
  static final _syllable = RegExp(
    '(?<![a-z])((?:ng|gw|kw|[bpmfdtnlgkhwzcsj])?'
    '(?:[aeiouy]+(?:ng|[mnptk])?|m|ng))'
    '([1-6](?:[-*][1-6])?)(?![0-9])',
    caseSensitive: false,
  );

  static const _raised = {
    '1': '¹',
    '2': '²',
    '3': '³',
    '4': '⁴',
    '5': '⁵',
    '6': '⁶',
    '-': '⁻',
  };
}

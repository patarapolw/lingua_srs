import 'dart:math';

import 'package:unorm_dart/unorm_dart.dart' as unorm;

import '../reading_style.dart';

/// Pinyin written with tone numbers (`xue2sheng5`), as Pleco and CC-CEDICT
/// write it, turned into pinyin with tone marks (`xuésheng`).
abstract final class Pinyin {
  /// [text] with every syllable that ends in a tone number given its tone
  /// mark instead: `zhong1guo2` is `zhōngguó`, `nu:3` and `nv3` are `nǚ`, and
  /// tone 5 (or 0), the neutral tone, has no mark (`sheng5` is `sheng`). A
  /// syllable that starts with a, e or o after another one in the same word
  /// gets an apostrophe (`xi1an1` is `xī'ān`); erhua `r5` is `r`. Letters
  /// before a number that are no syllable, such as `MP3`, are left as they
  /// are, and so is everything else in [text].
  static String toToneMarks(String text) {
    final out = StringBuffer();
    var last = 0;
    for (final match in _numbered.allMatches(text)) {
      out.write(text.substring(last, match.start));
      final letters = match.group(1)!;
      final tone = int.parse(match.group(2)!);
      final syllable = _marked(letters, tone);
      if (syllable == null) {
        out.write(match.group(0));
      } else {
        final written = out.toString();
        final afterSyllable =
            written.isNotEmpty &&
            RegExp(r'\p{L}$', unicode: true).hasMatch(written);
        if (afterSyllable && _startsWithVowel.hasMatch(syllable)) {
          out.write("'");
        }
        out.write(syllable);
      }
      last = match.end;
    }
    out.write(text.substring(last));
    return out.toString();
  }

  /// [text], pinyin with tone marks or tone numbers, in pieces, each syllable
  /// with its tone (1 to 4, or 5 for the neutral tone). They read as
  /// [toToneMarks] writes [text], or with [numbers] in tone numbers, the
  /// neutral tone's 5 included and without apostrophes (`Xī'ān` is
  /// `Xi1an1`).
  ///
  /// What is no pinyin (`MP3`) is left as it is, and so are several
  /// syllables when none has a tone (`xuesheng`): their tones were left out,
  /// not neutral. One alone (`de`) is neutral.
  static List<ReadingPart> parts(String text, {bool numbers = false}) {
    text = unorm.nfc(text);
    // The pieces with tone marks; numbers are written once the tones are
    // known.
    final parts = <ReadingPart>[];
    void addLetters(String run) {
      var last = 0;
      for (final word in _letters.allMatches(run)) {
        if (word.start > last) {
          parts.add((text: run.substring(last, word.start), tone: null));
        }
        // A mark left on its own is no tone mark that can be read.
        final split = _combiningMark.hasMatch(word[0]!)
            ? null
            : syllables(word[0]!);
        if (split == null) {
          parts.add((text: word[0]!, tone: null));
        } else {
          parts.addAll([for (final s in split) (text: s, tone: toneOf(s))]);
        }
        last = word.end;
      }
      if (last < run.length) {
        parts.add((text: run.substring(last), tone: null));
      }
    }

    var last = 0;
    for (final match in _numbered.allMatches(text)) {
      final tone = int.parse(match[2]!);
      final marked = _marked(match[1]!, tone);
      if (marked == null) continue;
      if (match.start > last) addLetters(text.substring(last, match.start));
      if (_startsWithVowel.hasMatch(marked) &&
          parts.isNotEmpty &&
          _endsWithLetter.hasMatch(parts.last.text)) {
        parts.add((text: "'", tone: null));
      }
      parts.add((text: marked, tone: tone == 0 ? 5 : tone));
      last = match.end;
    }
    if (last < text.length) addLetters(text.substring(last));

    final syllableParts = parts.where((part) => part.tone != null);
    if (last == 0 &&
        syllableParts.length > 1 &&
        syllableParts.every((part) => part.tone == 5)) {
      return [(text: text, tone: null)];
    }
    if (!numbers) return parts;
    return [
      for (final (i, part) in parts.indexed)
        if (part.tone case final tone?)
          (text: '${_unmarked(part.text)}$tone', tone: tone)
        else if (!(_apostrophe.hasMatch(part.text) &&
            i > 0 &&
            i < parts.length - 1 &&
            parts[i - 1].tone != null &&
            parts[i + 1].tone != null))
          part,
    ];
  }

  /// [syllable] without its tone mark, its case kept (`Xī` is `Xi`).
  static String _unmarked(String syllable) => [
    for (final char in syllable.split(''))
      if (_base[char.toLowerCase()] case final base?)
        char == char.toLowerCase() ? base : base.toUpperCase()
      else
        char,
  ].join();

  static final _letters = RegExp(r'[\p{L}\p{M}]+', unicode: true);
  static final _endsWithLetter = RegExp(r'\p{L}$', unicode: true);
  static final _apostrophe = RegExp("^['’]\$");

  /// Whether [text] has a syllable with a tone number in it (`xue2`).
  static bool hasToneNumbers(String text) => _numbered
      .allMatches(text)
      .any(
        (match) => _marked(match.group(1)!, int.parse(match.group(2)!)) != null,
      );

  /// How many syllables [word], pinyin with or without tone marks, splits
  /// into (`Xiāofèizhě` is 3, `fānggér` is 2), or null when it does not
  /// split into syllables. Where it splits more than one way, the fewest.
  static int? syllableCount(String word) {
    final plain = _withoutMarks(word.toLowerCase());
    if (plain.isEmpty) return null;
    // fewest[i]: the fewest syllables plain[0, i) splits into.
    final fewest = List<int?>.filled(plain.length + 1, null)..[0] = 0;
    for (var end = 1; end <= plain.length; end++) {
      for (var start = max(0, end - 7); start < end; start++) {
        final before = fewest[start];
        if (before == null) continue;
        if (!_syllable.hasMatch(plain.substring(start, end))) continue;
        final count = before + 1;
        if (fewest[end] == null || count < fewest[end]!) fewest[end] = count;
      }
    }
    return fewest[plain.length];
  }

  /// [word], pinyin with or without tone marks and with no spaces, split
  /// into its syllables as written (`Xuésheng` is `Xué` and `sheng`), or
  /// null when it does not split into syllables. `v` and `u:` are read as
  /// `ü`. A syllable has at most one tone mark, so `xīān` is `xī` and `ān`;
  /// where it still splits more than one way, the fewest syllables.
  static List<String>? syllables(String word) {
    final chars = word
        .replaceAll('u:', 'ü')
        .replaceAll('U:', 'Ü')
        .replaceAll(_combiningMark, '')
        .split('');
    if (chars.isEmpty) return null;
    final plain = [
      for (final char in chars)
        _base[char.toLowerCase()] ??
            (char.toLowerCase() == 'v' ? 'ü' : char.toLowerCase()),
    ];
    final marked = [
      for (final char in chars) _base.containsKey(char.toLowerCase()),
    ];
    // fewest[i]: the fewest syllables chars[0, i) splits into, and where
    // the last of them starts.
    final fewest = List<(int, int)?>.filled(chars.length + 1, null)
      ..[0] = (0, 0);
    for (var end = 1; end <= chars.length; end++) {
      for (var start = max(0, end - 7); start < end; start++) {
        final before = fewest[start];
        if (before == null) continue;
        if (marked.sublist(start, end).where((m) => m).length > 1) continue;
        if (!_syllable.hasMatch(plain.sublist(start, end).join())) continue;
        final count = before.$1 + 1;
        if (fewest[end] == null || count < fewest[end]!.$1) {
          fewest[end] = (count, start);
        }
      }
    }
    if (fewest[chars.length] == null) return null;
    final out = <String>[];
    for (var end = chars.length; end > 0;) {
      final start = fewest[end]!.$2;
      out.insert(0, chars.sublist(start, end).join());
      end = start;
    }
    return out;
  }

  /// The tone of [syllable], pinyin with or without a tone mark: 1 to 4 by
  /// its mark, 5 (the neutral tone) when it has none.
  static int toneOf(String syllable) {
    for (final char in syllable.toLowerCase().split('')) {
      final base = _base[char];
      if (base == null) continue;
      final at = _marks[base]?.indexOf(char) ?? -1;
      if (at >= 0) return at + 1;
    }
    return 5;
  }

  /// [syllable] with tone [tone] marked on it (`xue`, 2 is `xué`); with
  /// tone 5, without a mark. [syllable] as it is when it is no syllable.
  static String withTone(String syllable, int tone) =>
      _marked(_withoutMarks(syllable), tone) ?? syllable;

  /// [text] lowercase, with no tone marks, and `v` and `u:` as `ü`.
  static String plain(String text) => _withoutMarks(text.toLowerCase());

  /// [text], pinyin with tone marks or tone numbers, without its tones:
  /// lowercase, with no marks, numbers, spaces or apostrophes (`Xī'ān` and
  /// `xi1 an1` are `xian`).
  static String toneless(String text) =>
      _withoutMarks(text.toLowerCase()).replaceAll(RegExp(r"[0-5\s'’]"), '');

  /// [text], lowercase, with tone marks taken off its vowels (and any
  /// combining mark), and `v` and `u:` as `ü`.
  static String _withoutMarks(String text) {
    final out = StringBuffer();
    for (final char in text.replaceAll('u:', 'ü').split('')) {
      if (_combiningMark.hasMatch(char)) continue;
      out.write(_base[char] ?? (char == 'v' ? 'ü' : char));
    }
    return out.toString();
  }

  static final _combiningMark = RegExp(r'[̀-ͯ]');

  static final Map<String, String> _base = {
    for (final MapEntry(key: base, value: marked) in _marks.entries)
      if (base == base.toLowerCase())
        for (final mark in marked.split('')) mark: base,
    // A dot below, as one dictionary's pinyin has it by mistake (zhạ̌o).
    'ạ': 'a',
  };

  // Letters, `ü`, `v` (for ü) and `u:` (CC-CEDICT's ü), then a tone number.
  static final _numbered = RegExp(r'([A-Za-zÜüVv:]+)([0-5])');
  static final _startsWithVowel = RegExp(r'^[aeoāáǎàēéěèōóǒòAEOĀÁǍÀĒÉĚÈŌÓǑÒ]');

  /// [letters] with tone [tone] marked, or null when they are no syllable.
  static String? _marked(String letters, int tone) {
    final plain = letters
        .replaceAll('u:', 'ü')
        .replaceAll('U:', 'Ü')
        .replaceAll('v', 'ü')
        .replaceAll('V', 'Ü');
    if (plain.contains(':')) return null;
    if (plain.toLowerCase() == 'r' && (tone == 5 || tone == 0)) return plain;
    final lower = plain.toLowerCase();
    if (!_syllable.hasMatch(lower)) return null;
    if (tone == 5 || tone == 0) return plain;
    // a or e take the mark; in ou, the o; otherwise the last vowel.
    final int at;
    if (lower.contains('a')) {
      at = lower.indexOf('a');
    } else if (lower.contains('e')) {
      at = lower.indexOf('e');
    } else if (lower.contains('ou')) {
      at = lower.indexOf('o');
    } else {
      at = lower.lastIndexOf(RegExp('[iouü]'));
    }
    final vowel = plain[at];
    final marks = _marks[vowel];
    if (marks == null) return null;
    return plain.replaceRange(at, at + 1, marks[tone - 1]);
  }

  /// A Mandarin syllable without its tone: an optional initial, then a
  /// final.
  static final _syllable = RegExp(
    '^(zh|ch|sh|[bpmfdtnlgkhjqxrzcsyw])?'
    '(a|ai|ao|an|ang|o|ou|ong|e|ei|en|eng|er|ê|'
    'i|ia|iao|ian|iang|ie|iu|in|ing|io|iong|'
    'u|ua|uai|uan|uang|uo|ui|un|ueng|'
    'ü|üan|üe|ün|ue|uan)r?\$',
  );

  static const _marks = {
    'a': 'āáǎà',
    'e': 'ēéěè',
    'i': 'īíǐì',
    'o': 'ōóǒò',
    'u': 'ūúǔù',
    'ü': 'ǖǘǚǜ',
    'A': 'ĀÁǍÀ',
    'E': 'ĒÉĚÈ',
    'I': 'ĪÍǏÌ',
    'O': 'ŌÓǑÒ',
    'U': 'ŪÚǓÙ',
    'Ü': 'ǕǗǙǛ',
  };
}

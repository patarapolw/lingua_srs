import 'package:flutter/services.dart';
import 'package:kana_kit/kana_kit.dart';

import '../reading_input.dart';

/// Romaji typed in a Japanese reading card's answer, turned into kana as it
/// is typed, as an input method does: `taberu` is `たべる`, `ra-men` is
/// `らーめん`, and a run in capitals, or anything on an on'yomi card,
/// katakana (`SHOKU` is `ショク`). The letters are turned by kana_kit, the Dart port of WanaKana;
/// this decides when:
///
/// - Only runs of Latin letters, `'` and `-` are turned. Punctuation and
///   spaces stay as typed, so `/` still splits answers and a kun'yomi keeps
///   its dot (`ta.beru` is `た.べる`).
/// - A letter that starts a kana but doesn't finish it (`k`, `ky`, `tt`)
///   waits for the next one, as kana_kit leaves it.
/// - `nn` is `ん` at once, as an input method's romaji is: `honn` is `ほん`,
///   and `konnnichiha` `こんにちは` (`konnichiha` is `こんいちは`). So is
///   `n'` (`kan'i` is `かんい`), and an `n` before a consonant (`kanji`).
/// - So does one capital just before the caret, as a keyboard may
///   capitalize the first letter after a space: the next letter says
///   whether it starts a run in capitals (`AI` is `アイ`) or not (`Ai` is
///   `あい`). One capital alone is not katakana.
/// - One `n` just before the caret waits: the next letter decides between
///   `na` and `ん` (`kani` is `かに`). A final `n` is `ん` when the answer
///   is finished.
class RomajiInput extends ReadingInput {
  const RomajiInput();

  static const _kit = KanaKit();

  @override
  String label({bool katakana = false}) => katakana ? 'ア' : 'あ';

  @override
  String get name => 'Romaji to kana';

  @override
  TextEditingValue convert(TextEditingValue value, {bool katakana = false}) {
    // An input method's own text, such as kana it is still turning into
    // kanji, is its business.
    if (value.composing.isValid && !value.composing.isCollapsed) return value;
    final text = value.text;
    final selection = value.selection;
    final caret = selection.isValid && selection.isCollapsed
        ? selection.baseOffset.clamp(0, text.length)
        : text.length;
    final before = _convert(
      text.substring(0, caret),
      katakana: katakana,
      wait: true,
    );
    final after = _convert(
      text.substring(caret),
      katakana: katakana,
      wait: true,
    );
    if (before.length + after.length == text.length &&
        '$before$after' == text) {
      return value;
    }
    return TextEditingValue(
      text: '$before$after',
      selection: TextSelection.collapsed(offset: before.length),
    );
  }

  @override
  String finish(String text, {bool katakana = false}) =>
      _convert(text, katakana: katakana, wait: false);

  static final _latin = RegExp(r"[A-Za-z'\-]+");
  static final _letter = RegExp('[A-Za-z]');
  static final _trailingN = RegExp(r'[nN]$');
  static final _loneCapital = RegExp(r'(?<![A-Z])[A-Z]$');
  // Each `nn`, from the left, is `ん`: `nnn` is `ん` and an `n` that waits.
  static final _doubleN = RegExp('([nN])[nN]');

  /// [text] with each run of Latin letters turned into kana. With [wait],
  /// a single `n` ending [text] is left as typed.
  static String _convert(
    String text, {
    required bool katakana,
    required bool wait,
  }) => text.replaceAllMapped(_latin, (match) {
    var run = match[0]!.replaceAllMapped(_doubleN, (m) => "${m[1]}'");
    var waiting = '';
    if (wait &&
        match.end == text.length &&
        (_trailingN.hasMatch(run) || _loneCapital.hasMatch(run))) {
      waiting = run.substring(run.length - 1);
      run = run.substring(0, run.length - 1);
    }
    if (run.isEmpty) return waiting;
    // A run in capitals is katakana, as in WanaKana. One capital is not,
    // whether it starts a word (`Taberu`) or stands alone (`A`): a keyboard
    // may have capitalized it.
    // Letters as typed: `NN`, already `N'`, is two.
    final typed = _letter.allMatches(match[0]!).length - waiting.length;
    final capitals = run.toUpperCase() == run && typed > 1;
    final lower = run.toLowerCase();
    var kana = katakana || capitals
        ? _kit.toKatakana(lower)
        : _kit.toHiragana(lower);
    // Letters left waiting keep their capitals, so the next one still
    // makes katakana.
    if (capitals) kana = kana.toUpperCase();
    return '$kana$waiting';
  });
}

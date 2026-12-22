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
/// - An `n` or `nn` just before the caret waits too: the next letter
///   decides between `na` and `ん` (`kani` is `かに`, `konnichiha`
///   `こんにちは`). Elsewhere `nn` not before a vowel or `y`, `n'` and a
///   final `n` are `ん`, as in Hepburn input.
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
  static final _trailingN = RegExp(r'[nN]+$');
  // `nn` that is `ん`: not before a vowel or `y`, where it is `ん` and the
  // `n` of the next kana (`onna`, `konnichiha`).
  static final _doubleN = RegExp(r'([nN])[nN](?![aiueoyAIUEOY])');

  /// [text] with each run of Latin letters turned into kana. With [wait],
  /// the `n` or `nn` ending [text] is left as typed.
  static String _convert(
    String text, {
    required bool katakana,
    required bool wait,
  }) => text.replaceAllMapped(_latin, (match) {
    var run = match[0]!;
    var waiting = '';
    if (wait && match.end == text.length) {
      if (_trailingN.firstMatch(run)?[0] case final ns?) {
        // `nnn`: the first two are `ん`, the last waits.
        final keep = ns.length <= 2 ? ns.length : 1;
        waiting = run.substring(run.length - keep);
        run = run.substring(0, run.length - keep);
      }
    }
    if (run.isEmpty) return waiting;
    run = run.replaceAllMapped(_doubleN, (m) => "${m[1]}'");
    // A run in capitals is katakana, as a capital is in WanaKana; one
    // capital (`Taberu`) is not.
    final capitals = run.toUpperCase() == run && run.contains(_letter);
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

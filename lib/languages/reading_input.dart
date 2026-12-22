/// How a language turns Latin letters typed in a reading card's answer into
/// its own script as they are typed: romaji into kana for Japanese
/// (`RomajiInput`). A language without one is typed as it is.
library;

import 'package:flutter/services.dart';

abstract class ReadingInput {
  const ReadingInput();

  /// The text of the answer box's button that turns it on and off: `あ`,
  /// or `ア` where it turns letters into [katakana].
  String label({bool katakana = false});

  /// What it does, as the button's tooltip names it (`Romaji to kana`).
  String get name;

  /// [value], the answer box after an edit, with the letters typed turned
  /// into the language's script. Letters that are not decided yet, such as
  /// a Japanese `n` before the caret that may start `na` or be `ん`, are
  /// left as typed; so is text an input method is still composing. In
  /// [katakana] rather than hiragana, for an answer written in katakana.
  TextEditingValue convert(TextEditingValue value, {bool katakana = false});

  /// [text] with every letter turned, those not decided yet included: once
  /// the answer is given (`hon` is `ほん`).
  String finish(String text, {bool katakana = false});
}

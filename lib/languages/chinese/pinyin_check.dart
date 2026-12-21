/// Checking pinyin typed with tone numbers against a reading card's answer.
library;

import '../../models/vocab_item.dart';
import '../reading_check.dart';
import 'pinyin.dart';

/// One syllable: its letters without tone ([plain], lowercase, `ü` for `v`
/// and `u:`), its tone (1 to 4, or 5 for the neutral tone), and whether a
/// space came before it as it was typed.
typedef _Syllable = ({String plain, int tone, bool spaced});

/// Checks pinyin typed with tone numbers (`xue2sheng5`) against a reading
/// (`xuésheng`).
abstract final class PinyinCheck {
  /// [typed] checked against [answer], a reading card's pinyin, with tone
  /// marks or tone numbers. [word] is the word in characters, for the tone
  /// changes of 一 and 不. Null when nothing was typed, or [answer] is not
  /// pinyin that can be checked.
  ///
  /// - **Tones:** a tone number after each syllable (`xue2`). Tone marks
  ///   (`xué`) are read too. The neutral tone is 5, 0 or no number; a tone
  ///   1 to 4 on a neutral syllable is wrong, and so is a missing number on
  ///   a syllable with a tone.
  /// - **一 and 不:** said with another tone before some syllables, they
  ///   take that tone too, whichever [answer] has: 一 is right as yi1, yi2
  ///   or yi4, 不 as bu4 or bu2.
  /// - **Spelling:** case, spaces and apostrophes don't count; `v` and `u:`
  ///   are `ü`.
  /// - **Several answers:** [answer] can list alternatives (誰 `shéi / shuí`,
  ///   split as [VocabItem.variantsOf] splits them), and any one of them is
  ///   right. Several typed, split by `/`, `;`, `,` or `、`, are right when
  ///   each of them is.
  static ReadingCheck? check(String typed, String answer, {String word = ''}) {
    if (typed.trim().isEmpty) return null;
    final expected = [
      for (final reading in VocabItem.variantsOf(answer))
        ?_parse(Pinyin.toToneMarks(reading)),
    ];
    if (expected.isEmpty) return null;
    final characters = [
      for (final match in _han.allMatches(word)) match.group(0)!,
    ];

    final pieces = <CheckedPiece>[];
    var allRight = true;
    final answers = [
      for (final part in typed.split(_typedSeparator))
        if (part.trim().isNotEmpty) part.trim(),
    ];
    for (final (index, text) in answers.indexed) {
      if (index > 0) {
        pieces.add(const CheckedPiece(ReadingCheck.separator, right: true));
      }
      final syllables = _parse(text);
      if (syllables == null) {
        pieces.add(CheckedPiece(text, right: false));
        allRight = false;
        continue;
      }
      // The answer it is closest to: the one it matches, or else the one
      // with the most syllables right where they stand.
      List<bool>? best;
      for (final reading in expected) {
        final marks = _marks(syllables, reading, characters);
        if (best == null || _count(marks) > _count(best)) best = marks;
      }
      final right = best!.length == syllables.length && !best.contains(false);
      if (!right) allRight = false;
      for (final (at, syllable) in syllables.indexed) {
        var shown = Pinyin.withTone(syllable.plain, syllable.tone);
        if (at > 0 && syllable.spaced) {
          shown = ' $shown';
        } else if (at > 0 && _startsWithVowel.hasMatch(syllable.plain)) {
          shown = "'$shown";
        }
        pieces.add(CheckedPiece(shown, right: at < best.length && best[at]));
      }
    }
    return ReadingCheck(isRight: allRight, pieces: pieces);
  }

  /// Pinyin typed with tone numbers, as it reads with tone marks
  /// (`xue2sheng` is `xuésheng`), for showing under the answer box while
  /// it is typed; null when it has no tone number yet.
  static String? preview(String typed) =>
      Pinyin.hasToneNumbers(typed) ? Pinyin.toToneMarks(typed) : null;

  /// Which of [typed]'s syllables are right where they stand against
  /// [reading]: all wrong when they have a different number of syllables.
  static List<bool> _marks(
    List<_Syllable> typed,
    List<_Syllable> reading,
    List<String> characters,
  ) {
    if (typed.length != reading.length) {
      return List.filled(typed.length, false);
    }
    return [
      for (var at = 0; at < typed.length; at++)
        typed[at].plain == reading[at].plain &&
            _toneRight(
              typed[at].tone,
              reading[at].tone,
              characters.length == reading.length ? characters[at] : null,
            ),
    ];
  }

  static int _count(List<bool> marks) => marks.where((right) => right).length;

  /// Whether tone [typed] is right for a syllable read with tone [reading],
  /// written with [character] when known.
  static bool _toneRight(int typed, int reading, String? character) {
    if (typed == reading) return true;
    return switch (character) {
      '一' =>
        const {1, 2, 4}.contains(typed) && const {1, 2, 4, 5}.contains(reading),
      '不' => const {2, 4}.contains(typed) && const {2, 4, 5}.contains(reading),
      _ => false,
    };
  }

  /// [text], one answer, as its syllables, or null when it is not pinyin.
  /// A tone number ends a syllable; a syllable without one is neutral,
  /// unless it has a tone mark. An erhua `r` on its own (`na3r`) joins the
  /// syllable before it.
  static List<_Syllable>? _parse(String text) {
    final normalized = text
        .replaceAll('u:', 'ü')
        .replaceAll('U:', 'Ü')
        .replaceAll('v', 'ü')
        .replaceAll('V', 'Ü');
    final out = <_Syllable>[];
    var spaced = false;
    for (final match in _token.allMatches(normalized)) {
      if (match.group(0)!.isEmpty) continue;
      if (match.group(1) != null) {
        // A space between syllables; an apostrophe or hyphen is no space.
        if (match.group(1)!.trim().isEmpty) spaced = true;
        continue;
      }
      final letters = match.group(2);
      final number = match.group(3);
      if (letters == null) return null; // a number on its own, or 6 to 9
      final tone = number == null
          ? null
          : (int.parse(number) == 0 ? 5 : int.parse(number));
      if (tone != null && tone > 5) return null;
      if (Pinyin.plain(letters) == 'r' && out.isNotEmpty) {
        final last = out.removeLast();
        out.add((
          plain: '${last.plain}r',
          tone: tone ?? last.tone,
          spaced: last.spaced,
        ));
        spaced = false;
        continue;
      }
      final syllables = Pinyin.syllables(letters);
      if (syllables == null) return null;
      for (final (at, syllable) in syllables.indexed) {
        final last = at == syllables.length - 1;
        out.add((
          plain: Pinyin.plain(syllable),
          tone: last && tone != null ? tone : Pinyin.toneOf(syllable),
          spaced: at == 0 && spaced,
        ));
      }
      spaced = false;
    }
    return out.isEmpty ? null : out;
  }

  // Separators between syllables, or letters with an optional number after
  // them, or a number on its own.
  static final _token = RegExp(
    r"([\s'’\-·]+)|([^\s'’\-·\d]+)?(\d)?",
    unicode: true,
  );
  static final _typedSeparator = RegExp(r'[/;,、，；]');
  static final _han = RegExp(r'\p{Script=Han}', unicode: true);
  static final _startsWithVowel = RegExp('^[aeo]');
}

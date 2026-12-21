/// The result of checking a typed reading against a reading card's answer.
library;

import '../models/vocab_item.dart';

/// One syllable (or other piece) of a typed reading, as it is shown on the
/// back of the card: [text] as it reads (`xué`, with its tone mark), and
/// whether it is [right] where it stands. A [hint] was not typed: the rest
/// of a reading typed in part and right (the む of の.む typed as の).
class CheckedPiece {
  final String text;
  final bool right;
  final bool hint;

  const CheckedPiece(this.text, {required this.right, this.hint = false});

  @override
  String toString() => hint
      ? '($text)'
      : right
      ? text
      : '[$text]';
}

/// What checking a typed reading found: whether it is [isRight], and what
/// was typed, piece by piece, for the back of the card to show which parts
/// are wrong. Several answers typed (`shei2 / shui2`) are separated by
/// [separator] pieces, which are always right.
class ReadingCheck {
  final bool isRight;
  final List<CheckedPiece> pieces;

  const ReadingCheck({required this.isRight, required this.pieces});

  /// The text between two answers typed, shown as it is.
  static const separator = ' / ';

  /// What was typed, as it reads (`xuésheng`).
  String get text => pieces.map((piece) => piece.text).join();

  /// The text between answers typed: `/`, `;`, `,` or `、`.
  static final typedSeparators = RegExp(r'[/;,、，；]');

  /// [typed] checked against [answer] as whole answers, for a language with
  /// no rules of its own: each answer typed is right when it is the same as
  /// one of [answer]'s alternatives ([VocabItem.variantsOf]) once both are
  /// put through [normalize]; an alternative can be typed in any of the
  /// [forms] it has (a kun'yomi `た.べる` as `たべる` or `た`). One
  /// alternative is enough (one of a kanji's on'yomi); several typed, split
  /// by [typedSeparators], are right when each is. Null when nothing was
  /// typed or [answer] has nothing to check against.
  static ReadingCheck? compare(
    String typed,
    String answer, {
    required String Function(String text) normalize,
    Iterable<String> Function(String reading)? forms,
  }) {
    // Each alternative, whole, and as the forms it can be typed in.
    final expected = [
      for (final reading in VocabItem.variantsOf(answer))
        if ({
              for (final form in forms?.call(reading) ?? [reading])
                if (normalize(form).isNotEmpty) normalize(form),
            }
            case final accepted when accepted.isNotEmpty)
          (whole: normalize(reading), accepted: accepted),
    ];
    final answers = [
      for (final part in typed.split(typedSeparators))
        if (part.trim().isNotEmpty) part.trim(),
    ];
    if (expected.isEmpty || answers.isEmpty) return null;
    final pieces = <CheckedPiece>[];
    var allRight = true;
    for (final (index, text) in answers.indexed) {
      if (index > 0) pieces.add(const CheckedPiece(separator, right: true));
      final typedForm = normalize(text);
      final matched = expected
          .where((reading) => reading.accepted.contains(typedForm))
          .firstOrNull;
      allRight &= matched != null;
      pieces.add(CheckedPiece(text, right: matched != null));
      // Typed in part (の for の.む): the rest of it after, as a hint.
      if (matched case (:final whole, accepted: _)
          when whole.length > typedForm.length && whole.startsWith(typedForm)) {
        pieces.add(
          CheckedPiece(
            whole.substring(typedForm.length),
            right: true,
            hint: true,
          ),
        );
      }
    }
    return ReadingCheck(isRight: allRight, pieces: pieces);
  }

  /// [text] as most languages' readings are compared: lowercase, without
  /// spaces or punctuation (`Hok6 saang1` and `hok6saang1` are the same).
  static String plain(String text) =>
      text.toLowerCase().replaceAll(RegExp(r'[\s\p{P}]', unicode: true), '');

  @override
  String toString() => '${isRight ? '✓' : '✗'} ${pieces.join()}';
}

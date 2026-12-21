/// The result of checking a typed reading against a reading card's answer.
library;

import '../models/vocab_item.dart';

/// One syllable (or other piece) of a typed reading, as it is shown on the
/// back of the card: [text] as it reads (`xué`, with its tone mark), and
/// whether it is [right] where it stands.
class CheckedPiece {
  final String text;
  final bool right;

  const CheckedPiece(this.text, {required this.right});

  @override
  String toString() => right ? text : '[$text]';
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
  /// [forms] it has (a kun'yomi `た.べる` as `たべる` or `た`). Several typed, split by [typedSeparators],
  /// are right when each is; with [all], every alternative must be typed
  /// too, in any order (a kanji's on'yomi card asks for all of them), and
  /// the ones left out are counted at the end. Null when nothing was typed
  /// or [answer] has nothing to check against.
  static ReadingCheck? compare(
    String typed,
    String answer, {
    required String Function(String text) normalize,
    Iterable<String> Function(String reading)? forms,
    bool all = false,
  }) {
    // Each alternative, as the forms it can be typed in.
    final expected = [
      for (final reading in VocabItem.variantsOf(answer))
        if ({
              for (final form in forms?.call(reading) ?? [reading])
                if (normalize(form).isNotEmpty) normalize(form),
            }
            case final accepted when accepted.isNotEmpty)
          accepted,
    ];
    final answers = [
      for (final part in typed.split(typedSeparators))
        if (part.trim().isNotEmpty) part.trim(),
    ];
    if (expected.isEmpty || answers.isEmpty) return null;
    final pieces = <CheckedPiece>[];
    final found = <int>{};
    var allRight = true;
    for (final (index, text) in answers.indexed) {
      if (index > 0) pieces.add(const CheckedPiece(separator, right: true));
      final at = expected.indexWhere(
        (accepted) => accepted.contains(normalize(text)),
      );
      final right = at >= 0;
      if (right) found.add(at);
      allRight &= right;
      pieces.add(CheckedPiece(text, right: right));
    }
    if (all && found.length < expected.length) {
      final missing = expected.length - found.length;
      pieces.add(CheckedPiece(' (+$missing more)', right: false));
      allRight = false;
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

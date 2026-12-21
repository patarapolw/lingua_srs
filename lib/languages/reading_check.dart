/// The result of checking a typed reading against a reading card's answer.
library;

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

  @override
  String toString() => '${isRight ? '✓' : '✗'} ${pieces.join()}';
}

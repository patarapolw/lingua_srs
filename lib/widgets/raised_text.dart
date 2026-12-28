import 'package:material_ui/material_ui.dart';

/// Text whose raised digits (`hok⁶`) are drawn as small ordinary digits, all
/// at one height. A font can have some raised digits and not others, and the
/// ones it lacks come from another font, higher or larger: Roboto on the web
/// has `¹` to `⁴` but not `⁵` and `⁶`.
class RaisedText extends StatelessWidget {
  const RaisedText(this.text, {super.key, this.style, this.textScaler});

  final String text;

  /// Merged into the default text style, as [Text] does.
  final TextStyle? style;

  /// As [Text.textScaler].
  final TextScaler? textScaler;

  static const _digits = {
    '¹': '1',
    '²': '2',
    '³': '3',
    '⁴': '4',
    '⁵': '5',
    '⁶': '6',
    '⁻': '-',
  };

  static final _raised = RegExp('[${_digits.keys.join()}]+');

  /// Whether [text] has raised digits to draw.
  static bool isRaised(String text) => _raised.hasMatch(text);

  /// [text] as a span: a [RaisedText] on the line's baseline when it has
  /// raised digits, which keeps them on the same line as their syllable.
  static InlineSpan span(String text, TextStyle? style) => isRaised(text)
      ? WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          // The text around it scales it.
          child: RaisedText(
            text,
            style: style,
            textScaler: TextScaler.noScaling,
          ),
        )
      : TextSpan(text: text, style: style);

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(style);
    final size = base.fontSize ?? 14;
    final spans = <InlineSpan>[];
    var last = 0;
    for (final match in _raised.allMatches(text)) {
      spans
        ..add(TextSpan(text: text.substring(last, match.start)))
        ..add(
          WidgetSpan(
            alignment: PlaceholderAlignment.aboveBaseline,
            baseline: TextBaseline.alphabetic,
            child: Padding(
              padding: EdgeInsets.only(bottom: size * 0.3),
              child: Text(
                match[0]!.split('').map((c) => _digits[c]).join(),
                style: base.copyWith(fontSize: size * 0.65, height: 1),
                textScaler: TextScaler.noScaling,
              ),
            ),
          ),
        );
      last = match.end;
    }
    spans.add(TextSpan(text: text.substring(last)));
    return Text.rich(
      TextSpan(style: base, children: spans),
      textScaler: textScaler,
      semanticsLabel: text,
    );
  }
}

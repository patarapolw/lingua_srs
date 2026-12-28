import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/widgets/raised_text.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  /// Shows [text] as a span of a line, and returns its size.
  Future<Size> pump(WidgetTester tester, String text, double scale) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Material(
            child: Center(
              child: Text.rich(
                RaisedText.span(text, const TextStyle(fontSize: 20)),
                key: const ValueKey('line'),
              ),
            ),
          ),
        ),
      ),
    );
    return tester.getSize(find.byKey(const ValueKey('line')));
  }

  testWidgets('every raised digit is drawn alike, small and raised', (
    tester,
  ) async {
    final tops = <double>{};
    for (final (raised, digit) in [
      ('hok¹', '1'),
      ('hok⁵', '5'),
      ('hok⁶', '6'),
    ]) {
      await pump(tester, raised, 1);
      final rect = tester.getRect(find.text(digit));
      expect(rect.height, 13);
      tops.add(rect.top);
    }
    expect(tops, hasLength(1));
  });

  testWidgets('grows with the text size once, and no taller than the line', (
    tester,
  ) async {
    final plain = await pump(tester, 'hok', 1);
    final small = await pump(tester, 'hok⁶', 1);
    expect(small.height, moreOrLessEquals(plain.height, epsilon: 4));
    final large = await pump(tester, 'hok⁶', 2);
    expect(large.width, moreOrLessEquals(small.width * 2, epsilon: 2));
  });
}

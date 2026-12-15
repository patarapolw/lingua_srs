import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/widgets/one_line_chips.dart';
import 'package:material_ui/material_ui.dart';

/// A chip of [width], labelled [label], which shrinks when it must.
Widget _chip(String label, double width) => ConstrainedBox(
  key: ValueKey(label),
  constraints: BoxConstraints(maxWidth: width),
  child: SizedBox(width: width, height: 32, child: Text(label)),
);

Future<void> _pump(WidgetTester tester, double width, List<double> chips) =>
    tester.pumpWidget(
      MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: OneLineChips(
              chips: [
                for (var i = 0; i < chips.length; i++)
                  _chip('chip $i', chips[i]),
              ],
              overflow: (hidden) => _chip('+$hidden', 30),
            ),
          ),
        ),
      ),
    );

/// The labels on screen, left to right.
List<String> _shown(WidgetTester tester) {
  final texts = find.byType(Text).hitTestable().evaluate().toList()
    ..sort(
      (a, b) => tester
          .getTopLeft(find.byWidget(a.widget))
          .dx
          .compareTo(tester.getTopLeft(find.byWidget(b.widget)).dx),
    );
  return [for (final e in texts) (e.widget as Text).data!];
}

void main() {
  testWidgets('shows every chip when they fit', (tester) async {
    await _pump(tester, 400, [100, 100, 100]);
    expect(_shown(tester), ['chip 0', 'chip 1', 'chip 2']);
    expect(tester.getTopLeft(find.byKey(const ValueKey('chip 1'))).dx, 108);
  });

  testWidgets('ends with how many are hidden when they don\'t', (tester) async {
    // 100 + 8 + 100 + 8 + 30 fits 250; a third chip would not.
    await _pump(tester, 250, [100, 100, 100]);
    expect(_shown(tester), ['chip 0', 'chip 1', '+1']);
    // All on one line.
    for (final label in ['chip 0', 'chip 1', '+1']) {
      expect(tester.getTopLeft(find.byKey(ValueKey(label))).dy, 0);
    }

    await _pump(tester, 200, [100, 100, 100]);
    expect(_shown(tester), ['chip 0', '+2']);
  });

  testWidgets('narrows the first chip when even it doesn\'t fit', (
    tester,
  ) async {
    await _pump(tester, 120, [200, 100]);
    expect(_shown(tester), ['chip 0', '+1']);
    expect(tester.getSize(find.byKey(const ValueKey('chip 0'))).width, 82);
    expect(tester.takeException(), isNull);

    await _pump(tester, 120, [200]);
    expect(_shown(tester), ['chip 0']);
    expect(tester.getSize(find.byKey(const ValueKey('chip 0'))).width, 120);
  });

  testWidgets('hidden chips can\'t be tapped', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 150,
            child: OneLineChips(
              chips: [
                _chip('chip 0', 100),
                GestureDetector(
                  onTap: () => tapped = true,
                  child: _chip('chip 1', 100),
                ),
              ],
              overflow: (hidden) => _chip('+$hidden', 30),
            ),
          ),
        ),
      ),
    );
    expect(_shown(tester), ['chip 0', '+1']);
    await tester.tap(find.text('chip 1'), warnIfMissed: false);
    expect(tapped, isFalse);
  });
}

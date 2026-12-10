import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lingua_srs/services/study/study_stats.dart';
import 'package:lingua_srs/views/accuracy_trend_chart.dart';

void main() {
  group('accuracyScale', () {
    test('rounds out to tens with room around the line', () {
      expect(accuracyScale([58, 81]), (50, 90));
      expect(accuracyScale([66, 74]), (60, 80));
    });

    test('is at least 20 points tall', () {
      expect(accuracyScale([72, 74]), (60, 80));
      expect(accuracyScale([70]), (60, 80));
    });

    test('stays between 0 and 100%', () {
      expect(accuracyScale([97, 100]), (80, 100));
      expect(accuracyScale([0, 3]), (0, 20));
      expect(accuracyScale([0, 100]), (0, 100));
    });
  });

  group('weekAccuracyLabel', () {
    final today = DateTime(2026, 12, 10); // a Thursday

    test('names a past week by its Monday', () {
      expect(
        weekAccuracyLabel((
          week: DateTime(2026, 12, 1),
          right: 324,
          rated: 450,
        ), today),
        'Week of 1 Dec: 72% right, of 450 answers',
      );
    });

    test('calls the current week this week so far', () {
      expect(
        weekAccuracyLabel((
          week: DateTime(2026, 12, 8),
          right: 1,
          rated: 1,
        ), today),
        'This week so far: 100% right, of 1 answer',
      );
    });

    test('says when a week has no rated answers', () {
      expect(
        weekAccuracyLabel((
          week: DateTime(2026, 11, 24),
          right: 0,
          rated: 0,
        ), today),
        'Week of 24 Nov: no rated answers',
      );
    });
  });

  group('weekLabelLayout', () {
    test('across when the labels fit with room', () {
      expect(weekLabelLayout(gap: 60, labelWidth: 40, labelHeight: 14), (
        vertical: false,
        every: 1,
      ));
    });

    test('on their side when too narrow to go across', () {
      expect(weekLabelLayout(gap: 30, labelWidth: 40, labelHeight: 14), (
        vertical: true,
        every: 1,
      ));
    });

    test('every few weeks when even on their side they would overlap', () {
      expect(weekLabelLayout(gap: 8, labelWidth: 40, labelHeight: 14), (
        vertical: true,
        every: 2,
      ));
      expect(weekLabelLayout(gap: 5, labelWidth: 40, labelHeight: 14), (
        vertical: true,
        every: 4,
      ));
    });
  });

  group('week labels', () {
    final today = DateTime(2026, 12, 10);
    // [count] weeks up to this one, at 70% to 79% right.
    List<WeekAccuracy> weeksUpToNow(int count) => [
      for (var index = 0; index < count; index++)
        (
          week: DateTime(2026, 12, 7 - 7 * (count - 1 - index)),
          right: 70 + index % 10,
          rated: 100,
        ),
    ];

    Future<void> pumpChart(WidgetTester tester, int count, double width) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: AccuracyTrendChart(
                  weeks: weeksUpToNow(count),
                  today: today,
                  color: Colors.green,
                ),
              ),
            ),
          ),
        ),
      );
    }

    Finder weekLabels() => find.byWidgetPredicate(
      (widget) =>
          widget is Text &&
          RegExp(r'^\d{1,2} [A-Z][a-z]{2}$').hasMatch(widget.data ?? ''),
    );

    testWidgets('every week, across, when there is room', (tester) async {
      await pumpChart(tester, 4, 600);
      expect(weekLabels(), findsNWidgets(4));
      expect(find.byType(RotatedBox), findsNothing);
      expect(find.text('7 Dec'), findsOneWidget);
      expect(find.text('16 Nov'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('every week, on their side, when cramped', (tester) async {
      await pumpChart(tester, 16, 360);
      expect(weekLabels(), findsNWidgets(16));
      expect(find.byType(RotatedBox), findsNWidgets(16));
      expect(tester.takeException(), isNull);
    });

    testWidgets('every few weeks, ending this week, when too cramped', (
      tester,
    ) async {
      await pumpChart(tester, 52, 360);
      final shown = weekLabels().evaluate().length;
      expect(shown, lessThan(52));
      expect(shown, greaterThan(52 ~/ 5));
      // The newest week is always labelled.
      expect(find.text('7 Dec'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

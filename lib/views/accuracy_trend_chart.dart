/// The accuracy line under Study activity's heatmap (#508): the share of
/// right answers each week, which shows a trend better than shaded squares
/// can.
library;

import 'package:material_ui/material_ui.dart';

import '../services/study/study_stats.dart';

/// The plot's height, between the top and bottom grid lines.
const _plotHeight = 120.0;

/// Room left of the plot for the percentage labels.
const _axisWidth = 40.0;

/// Under this many rated answers, a week's point is drawn smaller, as a day
/// of few answers is a smaller square on the heatmap.
const _fewAnswers = 10;

/// From this gap between weeks, each week gets a point on the line; closer
/// than that, points would overlap, and the line alone shows the trend.
const _minPointGap = 12.0;

/// The bottom and top of the scale for [percents] (each 0 to 100), as
/// multiples of 10 with at least 5 points of room around the lowest and
/// highest, and at least 20 apart, so a week of 72% and one of 74% don't
/// fill the whole height.
@visibleForTesting
(int, int) accuracyScale(Iterable<int> percents) {
  final lowest = percents.reduce((a, b) => a < b ? a : b);
  final highest = percents.reduce((a, b) => a > b ? a : b);
  var bottom = ((lowest - 5) / 10).floor() * 10;
  var top = ((highest + 5) / 10).ceil() * 10;
  if (top - bottom < 20) {
    bottom -= 10;
    top += 10;
  }
  if (bottom < 0) {
    top = (top - bottom).clamp(20, 100);
    bottom = 0;
  }
  if (top > 100) {
    bottom = (bottom - (top - 100)).clamp(0, 80);
    top = 100;
  }
  return (bottom, top);
}

/// A week's tooltip, e.g. "Week of 1 Dec: 72% right, of 450 answers". The
/// week of [today] says "This week so far".
@visibleForTesting
String weekAccuracyLabel(WeekAccuracy week, DateTime today) {
  final thisWeek =
      !week.week.isAfter(today) &&
      today.isBefore(
        DateTime(week.week.year, week.week.month, week.week.day + 7),
      );
  final name = thisWeek
      ? 'This week so far'
      : 'Week of ${week.week.day} ${_month(week.week.month)}';
  if (week.rated == 0) return '$name: no rated answers';
  return '$name: ${percentRight(week.right, week.rated)}% right, of '
      '${formatCount(week.rated)} ${week.rated == 1 ? 'answer' : 'answers'}';
}

String _month(int month) => const [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
][month - 1];

/// The share right of each of [weeks] as a line, breaking at weeks without
/// ratings, with the percentages at the left and the first and last weeks
/// under it. Each week has a tooltip; there is one series, so no legend.
class AccuracyTrendChart extends StatelessWidget {
  const AccuracyTrendChart({
    super.key,
    required this.weeks,
    required this.today,
    required this.color,
  });

  /// From [weeklyAccuracy]: at least two of them with ratings.
  final List<WeekAccuracy> weeks;
  final DateTime today;

  /// The line's colour.
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percents = [
      for (final week in weeks)
        if (week.rated > 0) percentRight(week.right, week.rated),
    ];
    final (bottom, top) = accuracyScale(percents);
    final step = top - bottom > 50 ? 20 : 10;
    final labelStyle = theme.textTheme.labelSmall;
    return LayoutBuilder(
      builder: (context, constraints) {
        final plotWidth = constraints.maxWidth - _axisWidth;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: _plotHeight + 8,
              child: Stack(
                children: [
                  // The percentages, each centred on its grid line.
                  for (var value = bottom; value <= top; value += step)
                    Positioned(
                      left: 0,
                      width: _axisWidth - 6,
                      top: 4 + _plotHeight * (top - value) / (top - bottom) - 8,
                      height: 16,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Text('$value%', style: labelStyle),
                      ),
                    ),
                  Positioned(
                    left: _axisWidth,
                    top: 4,
                    width: plotWidth,
                    height: _plotHeight,
                    child: CustomPaint(
                      painter: _AccuracyLinePainter(
                        weeks: weeks,
                        bottom: bottom,
                        top: top,
                        step: step,
                        color: color,
                        gridColor: theme.colorScheme.outlineVariant,
                        surface: theme.colorScheme.surface,
                      ),
                    ),
                  ),
                  // A tooltip for each week, the full height of the plot, so
                  // it is easy to hover or long-press.
                  Positioned(
                    left: _axisWidth,
                    top: 0,
                    width: plotWidth,
                    height: _plotHeight + 8,
                    child: Row(
                      children: [
                        for (final week in weeks)
                          Expanded(
                            child: Tooltip(
                              message: weekAccuracyLabel(week, today),
                              child: const SizedBox.expand(),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: _axisWidth, top: 4),
              child: _weekLabels(context, labelStyle, plotWidth),
            ),
          ],
        );
      },
    );
  }

  /// A label under each week's point, such as "1 Dec", laid out by
  /// [weekLabelLayout]. Counted back from this week, so the newest is
  /// always labelled.
  Widget _weekLabels(BuildContext context, TextStyle? style, double width) {
    final labels = [
      for (final week in weeks) '${week.week.day} ${_month(week.week.month)}',
    ];
    final scaler = MediaQuery.textScalerOf(context);
    var labelWidth = 0.0;
    var labelHeight = 0.0;
    for (final label in labels) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      if (painter.width > labelWidth) labelWidth = painter.width;
      if (painter.height > labelHeight) labelHeight = painter.height;
      painter.dispose();
    }
    final (:vertical, :every) = weekLabelLayout(
      gap: width / weeks.length,
      labelWidth: labelWidth,
      labelHeight: labelHeight,
    );
    return SizedBox(
      height: vertical ? labelWidth : labelHeight,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var index = 0; index < weeks.length; index++)
            Expanded(
              child: (weeks.length - 1 - index) % every != 0
                  ? const SizedBox.shrink()
                  // Unclipped, so a label a little wider than its week
                  // can share the room of its unlabelled neighbours.
                  : OverflowBox(
                      maxWidth: double.infinity,
                      alignment: Alignment.topCenter,
                      child: vertical
                          ? RotatedBox(
                              quarterTurns: 3,
                              child: Text(
                                labels[index],
                                maxLines: 1,
                                softWrap: false,
                                style: style,
                              ),
                            )
                          : Text(
                              labels[index],
                              maxLines: 1,
                              softWrap: false,
                              style: style,
                            ),
                    ),
            ),
        ],
      ),
    );
  }
}

/// How [count] week labels, each up to [labelWidth] wide and [labelHeight]
/// tall, sit under weeks [gap] apart: across when they fit with room
/// between them, otherwise turned on their side, and when even that would
/// overlap, only every [WeekLabelLayout.every]th week is labelled.
@visibleForTesting
WeekLabelLayout weekLabelLayout({
  required double gap,
  required double labelWidth,
  required double labelHeight,
}) {
  if (labelWidth + 8 <= gap) return (vertical: false, every: 1);
  final every = gap >= labelHeight + 2 ? 1 : ((labelHeight + 2) / gap).ceil();
  return (vertical: true, every: every);
}

/// Whether week labels are turned on their side, and which are shown: every
/// one, or every second, third…
typedef WeekLabelLayout = ({bool vertical, int every});

class _AccuracyLinePainter extends CustomPainter {
  _AccuracyLinePainter({
    required this.weeks,
    required this.bottom,
    required this.top,
    required this.step,
    required this.color,
    required this.gridColor,
    required this.surface,
  });

  final List<WeekAccuracy> weeks;
  final int bottom;
  final int top;
  final int step;
  final Color color;
  final Color gridColor;
  final Color surface;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var value = bottom; value <= top; value += step) {
      final y = size.height * (top - value) / (top - bottom);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final gap = size.width / weeks.length;
    Offset? pointOf(int index) {
      final week = weeks[index];
      if (week.rated == 0) return null;
      final percent = percentRight(week.right, week.rated);
      return Offset(
        gap * (index + 0.5),
        size.height * (top - percent) / (top - bottom),
      );
    }

    final line = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // Joined only between weeks next to each other: a week without ratings
    // breaks the line rather than being bridged.
    final path = Path();
    Offset? previous;
    for (var index = 0; index < weeks.length; index++) {
      final point = pointOf(index);
      if (point != null) {
        if (previous == null) {
          path.moveTo(point.dx, point.dy);
        } else {
          path.lineTo(point.dx, point.dy);
        }
      }
      previous = point;
    }
    canvas.drawPath(path, line);

    final fill = Paint()..color = color;
    final ring = Paint()..color = surface;
    for (var index = 0; index < weeks.length; index++) {
      final point = pointOf(index);
      if (point == null) continue;
      final few = weeks[index].rated < _fewAnswers;
      // A lone week between gaps has no line, so it always gets its point.
      final alone =
          (index == 0 || pointOf(index - 1) == null) &&
          (index == weeks.length - 1 || pointOf(index + 1) == null);
      if (gap < _minPointGap && !alone) continue;
      final radius = few ? 2.5 : 4.0;
      canvas.drawCircle(point, radius + 2, ring);
      canvas.drawCircle(point, radius, fill);
    }
  }

  @override
  bool shouldRepaint(_AccuracyLinePainter old) =>
      old.weeks != weeks ||
      old.bottom != bottom ||
      old.top != top ||
      old.color != color ||
      old.gridColor != gridColor ||
      old.surface != surface;
}

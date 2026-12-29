/// Study activity: heatmap, cards by stage, leeches.
library;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../widgets/language_selector.dart';
import '../models/lesson.dart';
import '../models/srs_card.dart';
import '../models/vocab_item.dart';
import '../providers/app_provider.dart';
import '../services/study/study_stats.dart';
import '../widgets/card_direction_chip.dart';
import 'accuracy_trend_chart.dart';
import 'vocab/vocab_edit_dialog.dart';

/// The widest the content gets: room for a year of the calendar (53 weeks of
/// 16 pixels after 32 of weekday labels), so on a desktop window it doesn't
/// scroll and the charts below don't stretch across the whole screen.
const _maxContentWidth = 880.0;

/// From this content width, the three summary tiles share one row. Less than
/// [_twoColumnWidth], so a tablet in portrait gets the row too, instead of
/// tiles stretched wide around a few words.
const _summaryRowWidth = 600.0;

/// Under this content width (a 320-pixel phone, the narrowest in use, or a
/// desktop window dragged that small) the Last 30 days tile puts each count's
/// ratings under it: beside it they have room for a word or two a line.
const _narrowWidth = 320.0;

/// From this content width, Next 7 days and New cards sit side by side.
const _twoColumnWidth = 720.0;

/// The gap between the two columns of that row.
const _columnGap = 40.0;

/// Under this content width, a bar of the Next 48 hours chart is two hours,
/// so the 24 bars stay wide enough to see and tap.
const _hourlyNarrowWidth = 480.0;

const _pagePadding = 20.0;

/// Colours shared with other screens: right and wrong as in the study
/// session's progress bar, and due as in the lesson list's Due badge.
final _rightColor = Colors.green.shade600;
final _wrongColor = Colors.red.shade600;
final _dueColor = Colors.amber.shade800;

/// The shade, 0 to 4, of a day with [count] reviews, on a scale whose top is
/// [busiest]: the review limit, or the busiest day shown when there is no
/// limit (see [activityScaleTop]). A day over the top gets the darkest shade.
/// Shades are quarters of the top, so a calendar
/// of 100-review days still shows which days were heavier. 0 is no reviews.
@visibleForTesting
int activityLevel(int count, int busiest) {
  if (count <= 0 || busiest <= 0) return 0;
  return (count * 4 / busiest).ceil().clamp(1, 4);
}

/// The review counts that get shade [level] (1 to 4), as `(lowest, highest)`,
/// or null when no count does (with a quiet busiest day, some shades are
/// skipped).
@visibleForTesting
(int, int)? activityLevelRange(int level, int busiest) {
  final lowest = (level - 1) * busiest ~/ 4 + 1;
  final highest = level * busiest ~/ 4;
  return lowest > highest ? null : (lowest, highest);
}

/// The number of reviews that the calendar's darkest shade ends at: the
/// 24-hour review [limit], so a shade means the same share of a full day from
/// one month to the next, or the [busiest] day shown when there is no limit,
/// or a limit of 0 (pass 0 for either).
@visibleForTesting
int activityScaleTop({required int limit, required int busiest}) =>
    limit > 0 ? limit : busiest;

/// What the calendar's squares are shaded by.
enum HeatmapMode {
  /// How many reviews a day had.
  reviews,

  /// The share of a day's answers that were right (#508).
  accuracy,
}

/// Under this many rated answers, a day's square is drawn smaller in
/// [HeatmapMode.accuracy], so a day of 2 answers at 100% doesn't look as
/// sure as one of 130 at 76%. Smaller rather than fainter, since a fainter
/// square would read as a lower share.
const fewAnswers = 10;

/// The shade, 0 to 5, of a day with [right] of [answered] answers right in
/// [HeatmapMode.accuracy]: 0 when nothing was rated, then under 60%, the
/// 60s, the 70s, the 80s, and 90% or more. Fixed steps rather than the
/// person's own range, so a shade means the same from one month to the next.
@visibleForTesting
int accuracyLevel(int right, int answered) {
  if (answered <= 0) return 0;
  final percent = percentRight(right, answered);
  if (percent < 60) return 1;
  if (percent >= 90) return 5;
  return percent ~/ 10 - 4;
}

/// What accuracy shade [level] (1 to 5) stands for, e.g. "70–79% right".
@visibleForTesting
String accuracyLevelLabel(int level) => switch (level) {
  1 => 'Under 60% right',
  5 => '90% or more right',
  _ => '${(level + 4) * 10}–${(level + 4) * 10 + 9}% right',
};

/// A day's tooltip: its date, reviews, right answers with their share, and
/// new cards, e.g. "2026-12-09: 77 reviews, 60 right (78%), 3 new". When
/// only some reviews have ratings (counted before ratings were, or on a
/// device with an older app), the share is of those: "54 right of 69 rated
/// (78%)". A day without ratings gives only its total.
@visibleForTesting
String dayCellLabel(
  DateTime date,
  int count,
  Map<SrsRating, int>? ratings,
  int newCards,
) {
  final (:right, :wrong) = rightWrongOf(ratings ?? const {});
  final rated = right + wrong;
  return [
    '${date.year}-${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}: '
        '${formatCount(count)} ${count == 1 ? 'review' : 'reviews'}',
    if (rated > 0)
      '${formatCount(right)} right'
          '${rated < count ? ' of ${formatCount(rated)} rated' : ''}'
          ' (${percentRight(right, rated)}%)',
    if (newCards > 0) '${formatCount(newCards)} new',
  ].join(', ');
}

/// The Monday of [day]'s week, at midnight. Built from the day number rather
/// than by subtracting days, so a clock change in between can't land it on
/// the Sunday before.
@visibleForTesting
DateTime calendarWeekStart(DateTime day) =>
    DateTime(day.year, day.month, day.day - (day.weekday - DateTime.monday));

/// New cards started in the last 24 hours against the daily limit (null is
/// no limit), e.g. "4 of 10 started in the last 24 hours". Learn New Words
/// can go past the limit.
@visibleForTesting
String newCardsLimitText(int started, int? limit) => limit != null
    ? '${formatCount(started)} of ${formatCount(limit)} started in the last '
          '24 hours'
    : '${formatCount(started)} started in the last 24 hours (no limit)';

/// Under the new-cards chart: its bars are calendar days, while the limit
/// refills 16 hours after a batch (see `NewCardQuota`), so a bar and the
/// "started in the last 24 hours" line can differ from the limit line.
@visibleForTesting
String newCardsChartCaption(int? limit) => limit != null && limit > 0
    ? '*per calendar day. The limit refills 16 hours after a batch, '
          'and averages out to the limit per day.'
    : '*per calendar day.';

/// The new cards not started yet, and how long they take at [limit] a day,
/// e.g. "312 new left, about 32 days at 10 a day".
@visibleForTesting
String newCardsLeftText(int left, int? limit) {
  if (left <= 0) return 'Every card has been started';
  final cards = '${formatCount(left)} new ${left == 1 ? 'card' : 'cards'} left';
  final days = daysToFinishNewCards(left, limit);
  if (days == null) return cards;
  return '$cards, about ${formatCount(days)} '
      '${days == 1 ? 'day' : 'days'} at ${formatCount(limit!)} a day';
}

/// The line over the Next 48 hours chart, e.g. "12 due now · 30 more in the
/// next 6 hours · 65 more by this time tomorrow". [within6h] are the cards
/// coming due over the next 6 hours, [later24h] those after that until the
/// same time tomorrow. While nothing is due, [nextDue] says when the first
/// card is, e.g. "at 6:20 PM".
@visibleForTesting
String hourlyForecastSummary({
  required int dueNow,
  required int within6h,
  required int later24h,
  String? nextDue,
}) {
  final parts = <String>[
    if (dueNow > 0)
      '${formatCount(dueNow)} due now'
    else if (nextDue != null)
      'Next card due $nextDue'
    else
      'Nothing due',
  ];
  var counted = dueNow > 0;
  if (within6h > 0) {
    parts.add(
      '${formatCount(within6h)}${counted ? ' more' : ''} in the next 6 hours',
    );
    counted = true;
  }
  if (later24h > 0) {
    parts.add(
      '${formatCount(later24h)}${counted ? ' more' : ''} '
      'by this time tomorrow',
    );
  }
  return parts.join(' · ');
}

class ActivityHeatmapView extends StatefulWidget {
  const ActivityHeatmapView({super.key, this.onBack});

  /// Shows a back arrow that calls this, for when the screen is shown in
  /// place of the tabs rather than pushed over them (a pushed screen gets
  /// its back arrow by itself).
  final VoidCallback? onBack;

  @override
  State<ActivityHeatmapView> createState() => _ActivityHeatmapViewState();
}

class _ActivityHeatmapViewState extends State<ActivityHeatmapView> {
  final _scrollController = ScrollController();
  bool _scrolledToEnd = false;

  /// What the calendar is shaded by. Kept while the screen is open; it
  /// opens on reviews.
  HeatmapMode _mode = HeatmapMode.reviews;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    if (_scrolledToEnd) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _scrolledToEnd) return;
      if (!_scrollController.hasClients) {
        // Not laid out yet: try again after the next frame.
        _scrollToEnd();
        return;
      }
      _scrolledToEnd = true;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = DateTime.now();
    return Scaffold(
      appBar: AppBar(
        leading: widget.onBack == null
            ? null
            : BackButton(onPressed: widget.onBack),
        title: const Text('Study activity'),
        actions: const [LanguageSelector()],
      ),
      body: Consumer<AppProvider>(
        builder: (context, provider, _) {
          // Everything here is of the language shown: what is counted from
          // the cards, and the review counts, which the provider keeps by
          // language.
          final lessons = provider.activeLessons;
          final counts = provider.dailyReviewCounts;
          final yearStart = DateTime(today.year, today.month, today.day - 364);
          final earliest = counts.entries
              .where(
                (entry) => entry.value > 0 && !entry.key.isBefore(yearStart),
              )
              .map((entry) => entry.key)
              .fold<DateTime?>(
                null,
                (min, date) => min == null || date.isBefore(min) ? date : min,
              );
          final firstDay = earliest ?? yearStart;
          final calendarStart = calendarWeekStart(firstDay);
          final calendarDays = DateTime.utc(today.year, today.month, today.day)
              .difference(
                DateTime.utc(
                  calendarStart.year,
                  calendarStart.month,
                  calendarStart.day,
                ),
              )
              .inDays;
          final weekCount = (calendarDays ~/ 7) + 1;
          final weeks = [
            for (var week = 0; week < weekCount; week++)
              DateTime(
                calendarStart.year,
                calendarStart.month,
                calendarStart.day + week * 7,
              ),
          ];

          final leeches = _findLeeches(lessons);
          final stageCounts = _studyStageCounts(lessons);
          final maxStageCount = stageCounts.values.fold(
            0,
            (maximum, count) => count > maximum ? count : maximum,
          );
          final todayDate = DateTime(today.year, today.month, today.day);
          final shownCounts = [
            for (final entry in counts.entries)
              if (!entry.key.isBefore(firstDay) &&
                  !entry.key.isAfter(todayDate))
                entry.value,
          ];
          final total = shownCounts.fold(0, (sum, count) => sum + count);
          final busiest = shownCounts.fold(
            0,
            (maximum, count) => count > maximum ? count : maximum,
          );
          // A limit of 0 has no quarters, so it is scaled as no limit is.
          final reviewLimit = provider.maxReviews24h ?? 0;
          final hasReviewLimit = reviewLimit > 0;
          final scaleTop = activityScaleTop(
            limit: reviewLimit,
            busiest: busiest,
          );
          final ratingCounts = provider.dailyRatingCounts;
          // Right and wrong over the days shown, for the title in accuracy.
          var shownRight = 0;
          var shownRated = 0;
          for (final MapEntry(key: day, value: ratings)
              in ratingCounts.entries) {
            if (day.isBefore(firstDay) || day.isAfter(todayDate)) continue;
            final (:right, :wrong) = rightWrongOf(ratings);
            shownRight += right;
            shownRated += right + wrong;
          }
          // Accuracy is offered once a day shown has ratings.
          final mode = shownRated > 0 ? _mode : HeatmapMode.reviews;
          final accuracyWeeks = weeklyAccuracy(ratingCounts, firstDay, today);
          // The share right over the days shown, for the title.
          final average = shownRated > 0
              ? percentRight(shownRight, shownRated)
              : 0;
          final newCardCounts = provider.dailyNewCardCounts;
          final forecast = dueForecast(lessons, today);
          final times = dueTimes(lessons);
          final hourly = dueForecastHourly(times, today);
          final newPerDay = newCardsPerDay(newCardCounts, lessons, today);
          final newLeft = newCardsLeft(lessons);
          final maxDue = forecast.fold(
            0,
            (maximum, count) => count > maximum ? count : maximum,
          );
          final hasActivity = total > 0 || leeches.isNotEmpty;
          final hasCards = maxStageCount > 0;

          if (!hasActivity && !hasCards) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.calendar_month_outlined, size: 40),
                    SizedBox(height: 12),
                    Text('No study activity yet'),
                    SizedBox(height: 4),
                    Text('Review vocabulary to see your activity here.'),
                  ],
                ),
              ),
            );
          }

          if (hasActivity) _scrollToEnd();
          return LayoutBuilder(
            builder: (context, constraints) {
              final available = constraints.maxWidth - 2 * _pagePadding;
              final contentWidth = available < _maxContentWidth
                  ? available
                  : _maxContentWidth;
              // Centred by padding rather than a narrower list, so the whole
              // window still scrolls and the scrollbar stays at its edge.
              final sidePadding = (constraints.maxWidth - contentWidth) / 2;
              final isWide = contentWidth >= _twoColumnWidth;
              // On a wide window, a column of the row Next 7 days shares
              // with New cards.
              final columnWidth = (contentWidth - _columnGap) / 2;
              // Never wider than Next 7 days, so the daily chart stays the
              // focus on a large screen.
              final hourlySection = hourly.any((count) => count > 0)
                  ? _hourlySection(
                      context,
                      hourly: hourly,
                      times: times,
                      now: today,
                      width: isWide ? columnWidth : contentWidth,
                    )
                  : null;
              final forecastSection = maxDue > 0
                  ? _forecastSection(
                      context,
                      forecast: forecast,
                      today: today,
                      maxDue: maxDue,
                      maxReviews24h: reviewLimit,
                    )
                  : null;
              final newCardsSection =
                  newPerDay.any((count) => count > 0) || newLeft > 0
                  ? _newCardsSection(
                      context,
                      perDay: newPerDay,
                      today: today,
                      startedLast24h: provider.newCardsIntroducedLast24h,
                      limit: provider.maxNewCards24h,
                      left: newLeft,
                    )
                  : null;
              return ListView(
                padding: EdgeInsets.symmetric(
                  horizontal: sidePadding,
                  vertical: _pagePadding,
                ),
                children: [
                  // Before the first review, the cards waiting are still worth
                  // showing, under a note in place of the calendar.
                  if (!hasActivity) ...[
                    Row(
                      children: [
                        const Icon(Icons.calendar_month_outlined),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'No study activity yet',
                                style: theme.textTheme.titleMedium,
                              ),
                              const Text(
                                'Review vocabulary to see your activity here.',
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                  ] else ...[
                    _summary(
                      context,
                      wide: contentWidth >= _summaryRowWidth,
                      narrow: contentWidth < _narrowWidth,
                      streak: studyStreak(counts, today),
                      todayReviews: counts[todayDate] ?? 0,
                      todayNew: newCardCounts[todayDate] ?? 0,
                      recent: recentRatings(ratingCounts, today),
                    ),
                    const SizedBox(height: 20),
                    _titleAndSwitch(
                      wide: contentWidth >= _summaryRowWidth,
                      title: Text(
                        mode == HeatmapMode.accuracy
                            ? '$average% '
                                  'right in the past year, of '
                                  '${formatCount(shownRated)} rated '
                                  '${shownRated == 1 ? 'answer' : 'answers'}'
                            : '${formatCount(total)} '
                                  '${total == 1 ? 'review' : 'reviews'} '
                                  'in the past year',
                        key: const ValueKey('heatmap-title'),
                        style: theme.textTheme.titleSmall,
                      ),
                      modeSwitch: shownRated > 0
                          ? FittedBox(
                              key: const ValueKey('heatmap-mode'),
                              fit: BoxFit.scaleDown,
                              child: SegmentedButton<HeatmapMode>(
                                showSelectedIcon: false,
                                style: const ButtonStyle(
                                  visualDensity: VisualDensity.compact,
                                ),
                                segments: const [
                                  ButtonSegment(
                                    value: HeatmapMode.reviews,
                                    label: Text('Reviews'),
                                    tooltip: 'Shade days by how many reviews',
                                  ),
                                  ButtonSegment(
                                    value: HeatmapMode.accuracy,
                                    label: Text('Accuracy'),
                                    tooltip: 'Shade days by the share right',
                                  ),
                                ],
                                selected: {mode},
                                onSelectionChanged: (selected) =>
                                    setState(() => _mode = selected.first),
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(height: 16),
                    // As wide as the calendar, up to the screen, so the legend
                    // ends under the newest week instead of at the far edge of
                    // a wide window.
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IntrinsicWidth(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SingleChildScrollView(
                              controller: _scrollController,
                              scrollDirection: Axis.horizontal,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const SizedBox(width: 32),
                                      for (
                                        var index = 0;
                                        index < weeks.length;
                                        index++
                                      )
                                        SizedBox(
                                          width: 16,
                                          height: 56,
                                          child: Center(
                                            child: RotatedBox(
                                              quarterTurns: 3,
                                              child: Text(
                                                _monthLabel(weeks, index),
                                                maxLines: 1,
                                                style:
                                                    theme.textTheme.labelSmall,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      SizedBox(
                                        width: 28,
                                        child: Column(
                                          children: [
                                            // One row per day, Monday first, as in
                                            // calendarWeekStart.
                                            for (final label in const [
                                              'Mon',
                                              '',
                                              'Wed',
                                              '',
                                              'Fri',
                                              '',
                                              '',
                                            ])
                                              SizedBox(
                                                height: 16,
                                                child: Text(
                                                  label,
                                                  style: theme
                                                      .textTheme
                                                      .labelSmall,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      for (final week in weeks)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            right: 4,
                                          ),
                                          child: Column(
                                            children: [
                                              for (
                                                var dayIndex = 0;
                                                dayIndex < 7;
                                                dayIndex++
                                              )
                                                _dayCell(
                                                  context,
                                                  DateTime(
                                                    week.year,
                                                    week.month,
                                                    week.day + dayIndex,
                                                  ),
                                                  firstDay,
                                                  today,
                                                  counts,
                                                  ratingCounts,
                                                  newCardCounts,
                                                  scaleTop,
                                                  mode,
                                                ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            if (mode == HeatmapMode.accuracy)
                              _accuracyLegend(theme)
                            else
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  // The scale's two ends in numbers, since the
                                  // squares' tooltips need a hover or a long
                                  // press to find. A day can go over the limit
                                  // (first reviews and same-day repeats don't
                                  // count towards it), hence the plus.
                                  Text(
                                    scaleTop > 0 ? '0' : 'Less',
                                    key: const ValueKey('legend-low'),
                                    style: theme.textTheme.labelSmall,
                                  ),
                                  const SizedBox(width: 6),
                                  for (var level = 0; level <= 4; level++)
                                    Tooltip(
                                      message: _legendLabel(
                                        level,
                                        scaleTop,
                                        isLimit: hasReviewLimit,
                                      ),
                                      child: Container(
                                        width: 12,
                                        height: 12,
                                        margin: const EdgeInsets.only(right: 4),
                                        decoration: BoxDecoration(
                                          color: _activityColor(
                                            theme.colorScheme,
                                            level,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            2,
                                          ),
                                        ),
                                      ),
                                    ),
                                  // Flexible, so the label wraps under a large
                                  // text size instead of overflowing a phone.
                                  Flexible(
                                    child: Text(
                                      scaleTop > 0
                                          ? '${formatCount(scaleTop)}'
                                                '${hasReviewLimit ? '+' : ''} '
                                                '${scaleTop == 1 ? 'review' : 'reviews'} '
                                                // Says where the number comes
                                                // from, so 100 isn't taken for
                                                // a day's count.
                                                '${hasReviewLimit ? '(daily limit)' : '(busiest day)'}'
                                          : 'More',
                                      key: const ValueKey('legend-high'),
                                      style: theme.textTheme.labelSmall,
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    // Its own section rather than part of the heatmap's
                    // Accuracy view: the trend is worth seeing whichever
                    // way the days are shaded.
                    if (accuracyWeeks.where((week) => week.rated > 0).length >=
                        2) ...[
                      Text(
                        'Accuracy by week',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      AccuracyTrendChart(
                        key: const ValueKey('accuracy-trend'),
                        weeks: accuracyWeeks,
                        today: today,
                        color: _rightColor,
                      ),
                      const SizedBox(height: 24),
                    ],
                  ],
                  Text('Cards by stage', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Wrap(
                    children: [
                      for (final (index, entry)
                          in stageCounts.entries.indexed) ...[
                        if (index > 0) const Text(' · '),
                        _stageCount(entry.key, entry.value),
                      ],
                    ],
                  ),
                  const SizedBox(height: 24),
                  if (forecastSection != null &&
                      newCardsSection != null &&
                      isWide) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Next 48 hours under the days, in their column.
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              forecastSection,
                              if (hourlySection != null) ...[
                                const SizedBox(height: 24),
                                hourlySection,
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: _columnGap),
                        Expanded(child: newCardsSection),
                      ],
                    ),
                    const SizedBox(height: 24),
                  ] else ...[
                    if (forecastSection != null) ...[
                      forecastSection,
                      const SizedBox(height: 24),
                    ],
                    // Right under the days it gives a finer look at; on a
                    // wide window no wider than a column of the row above.
                    if (hourlySection != null) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: SizedBox(
                          width: isWide ? columnWidth : contentWidth,
                          child: hourlySection,
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                    if (newCardsSection != null) ...[
                      newCardsSection,
                      const SizedBox(height: 24),
                    ],
                  ],
                  // Each section above ends with its own gap.
                  if (leeches.isNotEmpty) ...[
                    Text(
                      'Leeches (${leeches.length})',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Cards answered Again in at least '
                      '${SrsCard.leechAgains} of their last '
                      '${SrsCard.recentWindow} reviews, and not right '
                      '${SrsCard.leechRecovery} times in a row since, may '
                      'need a new approach.',
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 8),
                    for (final leech in leeches)
                      ListTile(
                        key: ValueKey('leech-${leech.card.id}'),
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.warning_amber_rounded),
                        // Opens the word to rework it: hints, notes,
                        // examples, Reset SRS.
                        onTap: () => VocabEditDialog.show(
                          context,
                          leech.vocab,
                          lessonId: leech.lesson.id,
                        ),
                        // Its front, then the rest of the word.
                        title: Text(
                          leech.card.direction.front == CardFront.word
                              ? leech.vocab.targetWord
                              : leech.vocab.translation,
                        ),
                        subtitle: Text(
                          leech.card.direction.front == CardFront.word
                              ? leech.vocab.translation
                              : leech.vocab.targetWord,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(recentAgainsLabel(leech.card)),
                            IconButton(
                              tooltip: 'Suspend',
                              icon: const Icon(Icons.pause_circle_outline),
                              onPressed: () => _suspendLeech(provider, leech),
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              );
            },
          );
        },
      ),
    );
  }

  /// A bar per day for the cards coming due over the next week.
  Widget _forecastSection(
    BuildContext context, {
    required List<int> forecast,
    required DateTime today,
    required int maxDue,
    required int maxReviews24h,
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Next 7 days', style: theme.textTheme.titleMedium),
        // The Study button counts fewer when the 24-hour limit holds some
        // back, so say these are all the cards due.
        if (maxReviews24h > 0)
          Text(
            'All cards coming due, before your limit of '
            '${formatCount(maxReviews24h)} reviews '
            'per 24 hours',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        const SizedBox(height: 12),
        SizedBox(
          height: 110,
          child: Row(
            children: [
              for (var index = 0; index < forecast.length; index++)
                Expanded(
                  child: _bar(
                    context,
                    label: _forecastLabel(today, index),
                    count: forecast[index],
                    maximum: maxDue,
                    // Today's bar is the lesson list's Due count.
                    color: index == 0 ? _dueColor : null,
                    tooltip:
                        '${_forecastLabel(today, index)}: '
                        '${formatCount(forecast[index])} due',
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// A bar per clock hour for the cards coming due over the next two days,
  /// under a line that sums them up. The review limit works over a rolling
  /// 24 hours, so this shows when cards come due within it better than the
  /// days of Next 7 days do. It sits below the daily charts, smaller and in
  /// a quiet grey, so they stay the focus. On a narrow screen a bar is two
  /// hours.
  Widget _hourlySection(
    BuildContext context, {
    required List<int> hourly,
    required List<DateTime> times,
    required DateTime now,
    required double width,
  }) {
    final theme = Theme.of(context);
    final start = forecastHourStart(now);
    final dueNow = times.where((time) => !time.isAfter(now)).length;
    final summary = hourlyForecastSummary(
      dueNow: dueNow,
      within6h: countDueBetween(times, now, now.add(const Duration(hours: 6))),
      later24h: countDueBetween(
        times,
        now.add(const Duration(hours: 6)),
        now.add(const Duration(hours: 24)),
      ),
      // [times] are earliest first, so with none due the first is next.
      nextDue: dueNow == 0 && times.isNotEmpty
          ? _nextDueLabel(context, times.first, now)
          : null,
    );

    final hoursPerBar = width < _hourlyNarrowWidth ? 2 : 1;
    final bars = <({DateTime from, DateTime to, int count})>[];
    for (var first = 0; first < hourly.length; first += hoursPerBar) {
      final last = first + hoursPerBar < hourly.length
          ? first + hoursPerBar
          : hourly.length;
      bars.add((
        from: start.add(Duration(hours: first)),
        to: start.add(Duration(hours: last)),
        count: hourly.sublist(first, last).fold(0, (sum, n) => sum + n),
      ));
    }
    final maximum = bars.fold(
      0,
      (maximum, bar) => bar.count > maximum ? bar.count : maximum,
    );

    // "Now" under the first bar, then a label every 6 clock hours: the
    // weekday at midnight, the time otherwise.
    final labels = <(int, String)>[(0, 'Now')];
    for (var index = 1; index < bars.length; index++) {
      for (
        var hour = bars[index].from;
        hour.isBefore(bars[index].to);
        hour = hour.add(const Duration(hours: 1))
      ) {
        if (hour.hour % 6 != 0) continue;
        labels.add((
          index,
          hour.hour == 0 ? _weekdayName(hour) : _hourLabel(context, hour),
        ));
        break;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Next 48 hours',
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          summary,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 32,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, bar) in bars.indexed)
                Expanded(
                  child: _hourBar(
                    context,
                    count: bar.count,
                    maximum: maximum,
                    tooltip:
                        '${_hourRangeLabel(context, bar.from, bar.to, now, first: index == 0)}: '
                        '${formatCount(bar.count)} due',
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 16,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final barWidth = constraints.maxWidth / bars.length;
              return Stack(
                children: [
                  for (final (index, label) in labels)
                    // Leave room for "Now", and for the last label to fit.
                    if (index == 0 ||
                        (index * barWidth >= 40 &&
                            index * barWidth <= constraints.maxWidth - 40))
                      Positioned(
                        left: index * barWidth,
                        child: Text(label, style: theme.textTheme.labelSmall),
                      ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  /// A bar of the Next 48 hours chart, in grey: too many to print their
  /// counts, so the count is in the tooltip.
  Widget _hourBar(
    BuildContext context, {
    required int count,
    required int maximum,
    required String tooltip,
  }) {
    final height = count == 0 || maximum == 0 ? 0.0 : 30.0 * count / maximum;
    return Semantics(
      label: tooltip,
      excludeSemantics: true,
      child: Tooltip(
        message: tooltip,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            width: double.infinity,
            // A card or two still shows against a busy hour.
            height: count > 0 && height < 2 ? 2 : height,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.outline,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(2),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The time of [time] as the device shows times, e.g. "6:20 PM" or
  /// "18:20".
  String _timeLabel(BuildContext context, DateTime time) =>
      MaterialLocalizations.of(context).formatTimeOfDay(
        TimeOfDay.fromDateTime(time),
        alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
      );

  /// A whole hour for the chart's axis, short: "6 PM", or "18:00" on a
  /// 24-hour clock.
  String _hourLabel(BuildContext context, DateTime hour) {
    if (MediaQuery.alwaysUse24HourFormatOf(context)) {
      return '${hour.hour.toString().padLeft(2, '0')}:00';
    }
    final twelve = hour.hour % 12 == 0 ? 12 : hour.hour % 12;
    return '$twelve ${hour.hour < 12 ? 'AM' : 'PM'}';
  }

  /// "Today", "Tomorrow" or the weekday of [day], as seen from [now].
  String _relativeDay(DateTime day, DateTime now) {
    final days = DateTime.utc(
      day.year,
      day.month,
      day.day,
    ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
    return switch (days) {
      0 => 'Today',
      1 => 'Tomorrow',
      _ => _weekdayName(day),
    };
  }

  /// A bar's tooltip time: "Today 6:00 PM–7:00 PM", or "Now to 4:00 PM" for
  /// the first bar, which also holds the cards already overdue.
  String _hourRangeLabel(
    BuildContext context,
    DateTime from,
    DateTime to,
    DateTime now, {
    required bool first,
  }) {
    final end = _timeLabel(context, to);
    if (first) return 'Now to $end';
    return '${_relativeDay(from, now)} ${_timeLabel(context, from)}–$end';
  }

  /// When the next card is due: "at 6:20 PM", "tomorrow at 8:00 AM", or a
  /// date further off ("on Nov 20").
  String _nextDueLabel(BuildContext context, DateTime due, DateTime now) {
    final days = DateTime.utc(
      due.year,
      due.month,
      due.day,
    ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
    return switch (days) {
      0 => 'at ${_timeLabel(context, due)}',
      1 => 'tomorrow at ${_timeLabel(context, due)}',
      _ => 'on ${_shortDate(due)}',
    };
  }

  String _monthLabel(List<DateTime> weeks, int index) {
    final month = weeks[index].month;
    if (index > 0 && weeks[index - 1].month == month) return '';
    return switch (month) {
      1 => 'Jan',
      2 => 'Feb',
      3 => 'Mar',
      4 => 'Apr',
      5 => 'May',
      6 => 'Jun',
      7 => 'Jul',
      8 => 'Aug',
      9 => 'Sep',
      10 => 'Oct',
      11 => 'Nov',
      _ => 'Dec',
    };
  }

  Widget _dayCell(
    BuildContext context,
    DateTime date,
    DateTime firstDay,
    DateTime today,
    Map<DateTime, int> counts,
    Map<DateTime, Map<SrsRating, int>> ratingCounts,
    Map<DateTime, int> newCardCounts,
    int busiest,
    HeatmapMode mode,
  ) {
    final isInRange =
        !date.isBefore(firstDay) &&
        !date.isAfter(DateTime(today.year, today.month, today.day));
    // Days before the first one shown, or after today, are blank space: no
    // tooltip, and nothing for a screen reader to read out.
    if (!isInRange) return const SizedBox(width: 12, height: 16);
    final count = counts[date] ?? 0;
    final ratings = ratingCounts[date];
    final label = dayCellLabel(date, count, ratings, newCardCounts[date] ?? 0);
    final colors = Theme.of(context).colorScheme;
    final Widget square;
    if (mode == HeatmapMode.reviews) {
      square = _square(_activityColor(colors, activityLevel(count, busiest)));
    } else {
      final (:right, :wrong) = rightWrongOf(ratings ?? const {});
      final rated = right + wrong;
      square = count > 0 && rated == 0
          ? _square(null, outline: colors.outline)
          : _square(
              _accuracyColor(colors, accuracyLevel(right, rated)),
              small: rated > 0 && rated < fewAnswers,
            );
    }
    return SizedBox(
      width: 12,
      height: 16,
      child: Semantics(
        label: label,
        child: Tooltip(message: label, child: square),
      ),
    );
  }

  /// The heatmap's title with the Reviews / Accuracy switch, when there is
  /// one ([modeSwitch]). On a [wide] window the switch sits beside the title,
  /// at the right, and a long title wraps in the room left. Narrower, as on a
  /// phone, it has its own line under the title, at the right: there it
  /// stays put when the switch changes the title, rather than moving to the
  /// next line from under a finger when the longer Accuracy title no longer
  /// leaves it room (#510).
  Widget _titleAndSwitch({
    required bool wide,
    required Widget title,
    required Widget? modeSwitch,
  }) {
    if (modeSwitch == null) return title;
    if (wide) {
      return Row(
        children: [
          Expanded(child: title),
          const SizedBox(width: 16),
          modeSwitch,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        title,
        const SizedBox(height: 8),
        Align(alignment: Alignment.centerRight, child: modeSwitch),
      ],
    );
  }

  /// A 12-pixel square of the calendar or its legend, 4 pixels above the
  /// next. [small] draws it 8 pixels wide, for a day of few answers, and
  /// [outline] hollow, for a day with reviews but no ratings.
  Widget _square(Color? color, {bool small = false, Color? outline}) =>
      Container(
        width: 12,
        height: 12,
        margin: const EdgeInsets.only(bottom: 4),
        alignment: Alignment.center,
        child: Container(
          width: small ? 8 : 12,
          height: small ? 8 : 12,
          decoration: BoxDecoration(
            color: color,
            border: outline == null ? null : Border.all(color: outline),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      );

  /// Under the calendar in accuracy: the five shades from "Under 60%" to
  /// "90%+", then what a small and a hollow square mean, on one line when
  /// there is room and wrapping onto more on a phone.
  Widget _accuracyLegend(ThemeData theme) {
    final colors = theme.colorScheme;
    final style = theme.textTheme.labelSmall;
    // The gap before each key is its own padding, not the Wrap's spacing:
    // a Wrap leaves its spacing out of its intrinsic width, so in the
    // IntrinsicWidth around the calendar it would wrap even with room.
    Widget key(Widget square, String text) => Padding(
      padding: const EdgeInsets.only(left: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(width: 16, height: 12, child: square),
          Text(text, style: style),
        ],
      ),
    );
    return Wrap(
      key: const ValueKey('accuracy-legend'),
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      runSpacing: 4,
      children: [
        // The scale stays in one piece.
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Under 60%', key: const ValueKey('legend-low'), style: style),
            const SizedBox(width: 6),
            for (var level = 1; level <= 5; level++)
              Tooltip(
                message: accuracyLevelLabel(level),
                child: Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: _square(_accuracyColor(colors, level)),
                ),
              ),
            Text('90%+', key: const ValueKey('legend-high'), style: style),
          ],
        ),
        key(
          _square(_accuracyColor(colors, 3), small: true),
          'Under $fewAnswers answers',
        ),
        key(_square(null, outline: colors.outline), 'No ratings'),
      ],
    );
  }

  /// What a legend square's shade stands for, on a scale that ends at [top]:
  /// the review limit when [isLimit], otherwise the busiest day shown.
  String _legendLabel(int level, int top, {required bool isLimit}) {
    if (level == 0) return 'No reviews';
    final range = activityLevelRange(level, top);
    if (range == null) {
      if (top <= 0) return 'Not used yet';
      final reviews = '${formatCount(top)} ${top == 1 ? 'review' : 'reviews'}';
      return isLimit
          ? 'Not used with a limit of $reviews'
          : 'Not used: the busiest day had $reviews';
    }
    final (lowest, highest) = range;
    // The darkest shade has no upper end: days over the limit get it too.
    if (isLimit && level == 4) {
      return '${formatCount(lowest)} ${lowest == 1 ? 'review' : 'reviews'} '
          'or more';
    }
    if (lowest == highest) {
      return '${formatCount(lowest)} ${lowest == 1 ? 'review' : 'reviews'}';
    }
    return '${formatCount(lowest)}–${formatCount(highest)} reviews';
  }

  Map<SrsStatus, int> _studyStageCounts(List<Lesson> lessons) {
    final counts = {for (final status in SrsStatus.values) status: 0};
    final seenCardIds = <String>{};
    for (final vocab in lessons.expand((lesson) => lesson.vocabularies)) {
      for (final card in vocab.cards) {
        if (!card.isActive || !seenCardIds.add(card.id)) continue;
        counts[card.status] = counts[card.status]! + 1;
      }
    }
    return counts;
  }

  String _stageLabel(SrsStatus status) => switch (status) {
    SrsStatus.isNew => 'New',
    SrsStatus.learning => 'Learning',
    SrsStatus.review => 'Review',
  };

  /// A tile each for the streak, today's reviews and the answers right over
  /// the last 30 days. On a [wide] screen they share a row; otherwise the two
  /// counts share one and the answers go underneath.
  Widget _summary(
    BuildContext context, {
    required bool wide,
    required bool narrow,
    required int streak,
    required int todayReviews,
    required int todayNew,
    required Map<SrsRating, int> recent,
  }) {
    final (:right, :wrong) = rightWrongOf(recent);
    final streakTile = _statTile(
      context,
      key: const ValueKey('summary-streak'),
      label: 'Streak',
      value: formatCount(streak),
      unit: streak == 1 ? 'day' : 'days',
    );
    final todayTile = _statTile(
      context,
      key: const ValueKey('summary-today'),
      label: 'Today',
      value: formatCount(todayReviews),
      unit: todayReviews == 1 ? 'review' : 'reviews',
      // "cards", to tell it from Cards by stage's "3 new".
      note: todayNew > 0
          ? '${formatCount(todayNew)} new ${todayNew == 1 ? 'card' : 'cards'}'
          : null,
    );
    final answersTile = right + wrong > 0
        ? _answersTile(context, recent, stacked: narrow)
        : null;
    const gap = SizedBox(width: 12);
    if (wide) {
      // IntrinsicHeight, so the three tiles are as tall as the tallest.
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: 2, child: streakTile),
            gap,
            Expanded(flex: 2, child: todayTile),
            gap,
            Expanded(flex: 5, child: answersTile ?? const SizedBox()),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: streakTile),
              gap,
              Expanded(child: todayTile),
            ],
          ),
        ),
        if (answersTile != null) ...[const SizedBox(height: 12), answersTile],
      ],
    );
  }

  /// The filled, rounded box of a summary tile, with its [label] on top.
  Widget _tile(
    BuildContext context, {
    Key? key,
    required String label,
    required Widget child,
  }) {
    final theme = Theme.of(context);
    return Container(
      key: key,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }

  /// A summary tile for one count: the [value] large with its [unit] after
  /// it, such as "9 days", and a [note] underneath.
  Widget _statTile(
    BuildContext context, {
    required Key key,
    required String label,
    required String value,
    required String unit,
    String? note,
  }) {
    final theme = Theme.of(context);
    final quiet = theme.colorScheme.onSurfaceVariant;
    return MergeSemantics(
      child: _tile(
        context,
        key: key,
        label: label,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                // Shrinks rather than overflows when a long count, such as
                // "1,234", meets a narrow tile or a large text size.
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.bottomLeft,
                    child: Text(
                      value,
                      maxLines: 1,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  unit,
                  style: theme.textTheme.bodyMedium?.copyWith(color: quiet),
                ),
              ],
            ),
            if (note != null)
              Text(
                note,
                style: theme.textTheme.bodySmall?.copyWith(color: quiet),
              ),
          ],
        ),
      ),
    );
  }

  /// A summary tile with a ring of right (green) and wrong (red) answers,
  /// the percentage right in the middle, then a line each for right and
  /// wrong, with the counts of its two ratings at the far end, so it shows
  /// whether Good or Easy, and Again or Hard, made up more.
  Widget _answersTile(
    BuildContext context,
    Map<SrsRating, int> recent, {
    required bool stacked,
  }) {
    final theme = Theme.of(context);
    final (:right, :wrong) = rightWrongOf(recent);
    final answered = right + wrong;
    final percent = percentRight(right, answered);
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    String ratings(
      SrsRating first,
      String firstName,
      SrsRating second,
      String secondName,
    ) =>
        '$firstName ${formatCount(recent[first] ?? 0)} · '
        '$secondName ${formatCount(recent[second] ?? 0)}';
    TableRow legend(Color color, String text, String ratings) => TableRow(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.circle, size: 10, color: color),
              const SizedBox(width: 6),
              Text(text),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 16),
          child: Text(ratings, style: quiet),
        ),
      ],
    );
    // For a narrow tile: the ratings under their count, not beside it.
    Widget stackedLegend(Color color, String text, String ratings) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.circle, size: 10, color: color),
              const SizedBox(width: 6),
              Flexible(child: Text(text)),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Text(ratings, style: quiet),
          ),
        ],
      ),
    );
    final rightRatings = ratings(
      SrsRating.good,
      'Good',
      SrsRating.easy,
      'Easy',
    );
    final wrongRatings = ratings(
      SrsRating.again,
      'Again',
      SrsRating.hard,
      'Hard',
    );
    return Semantics(
      label:
          '$percent% right in the last 30 days: ${formatCount(right)} right, '
          '${formatCount(wrong)} wrong',
      excludeSemantics: true,
      child: _tile(
        context,
        key: const ValueKey('summary-answers'),
        label: 'Last 30 days',
        child: Row(
          children: [
            SizedBox.square(
              dimension: 56,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // The same colours as the study session's progress bar.
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: right / answered,
                      strokeWidth: 6,
                      color: _rightColor,
                      backgroundColor: _wrongColor,
                    ),
                  ),
                  Text('$percent%', style: theme.textTheme.labelLarge),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: stacked
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        stackedLegend(
                          _rightColor,
                          '${formatCount(right)} right',
                          rightRatings,
                        ),
                        stackedLegend(
                          _wrongColor,
                          '${formatCount(wrong)} wrong',
                          wrongRatings,
                        ),
                      ],
                    )
                  // A table, so the ratings start in line after the longer
                  // count, close to both.
                  : Table(
                      columnWidths: const {
                        0: IntrinsicColumnWidth(),
                        1: FlexColumnWidth(),
                      },
                      defaultVerticalAlignment:
                          TableCellVerticalAlignment.middle,
                      children: [
                        legend(
                          _rightColor,
                          '${formatCount(right)} right',
                          rightRatings,
                        ),
                        legend(
                          _wrongColor,
                          '${formatCount(wrong)} wrong',
                          wrongRatings,
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// One stage in the Cards by stage line, such as "45 learning".
  Widget _stageCount(SrsStatus status, int count) {
    final label = _stageLabel(status);
    return Tooltip(
      message: '$label: ${formatCount(count)} ${count == 1 ? 'card' : 'cards'}',
      child: Text('${formatCount(count)} ${label.toLowerCase()}'),
    );
  }

  /// New cards against the daily limit, how long the cards left take at
  /// that limit, and a bar per day over the last 30 days with the limit as a
  /// line.
  Widget _newCardsSection(
    BuildContext context, {
    required List<int> perDay,
    required DateTime today,
    required int startedLast24h,
    required int? limit,
    required int left,
  }) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final busiest = perDay.fold(0, (maximum, n) => n > maximum ? n : maximum);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('New cards', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(newCardsLimitText(startedLast24h, limit)),
        Text(newCardsLeftText(left, limit), style: quiet),
        if (busiest > 0) ...[
          const SizedBox(height: 12),
          _newCardsChart(context, perDay, today, limit),
        ],
      ],
    );
  }

  Widget _newCardsChart(
    BuildContext context,
    List<int> perDay,
    DateTime today,
    int? limit,
  ) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    const plotHeight = 80.0;
    final busiest = perDay.fold(0, (maximum, n) => n > maximum ? n : maximum);
    final top = limit != null && limit > busiest ? limit : busiest;
    final days = perDay.length;
    final firstDay = DateTime(today.year, today.month, today.day - (days - 1));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: plotHeight + 16,
          child: Stack(
            children: [
              Positioned.fill(
                top: 16,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var index = 0; index < days; index++)
                      Expanded(
                        child: Builder(
                          builder: (context) {
                            final day = DateTime(
                              firstDay.year,
                              firstDay.month,
                              firstDay.day + index,
                            );
                            final count = perDay[index];
                            final label =
                                '${_shortDate(day)}: ${formatCount(count)} new';
                            return Semantics(
                              label: label,
                              excludeSemantics: true,
                              child: Tooltip(
                                message: label,
                                child: Container(
                                  // Taller than the bar, so short bars are
                                  // still easy to hover.
                                  height: plotHeight,
                                  alignment: Alignment.bottomCenter,
                                  color: Colors.transparent,
                                  child: count == 0
                                      ? null
                                      : Container(
                                          // A gap between thin bars, so 30
                                          // days don't merge into a block.
                                          margin: const EdgeInsets.symmetric(
                                            horizontal: 2,
                                          ),
                                          constraints: const BoxConstraints(
                                            maxWidth: 12,
                                          ),
                                          height: plotHeight * count / top,
                                          decoration: BoxDecoration(
                                            color: theme.colorScheme.primary,
                                            borderRadius:
                                                const BorderRadius.vertical(
                                                  top: Radius.circular(2),
                                                ),
                                          ),
                                        ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
              if (limit != null && limit > 0) ...[
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: plotHeight * limit / top,
                  child: IgnorePointer(
                    child: Container(
                      height: 1,
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.6,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: plotHeight * limit / top + 2,
                  child: IgnorePointer(
                    child: Text('Limit ${formatCount(limit)}', style: quiet),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Text(_shortDate(firstDay), style: quiet),
            const Spacer(),
            Text('Today', style: quiet),
          ],
        ),
        const SizedBox(height: 4),
        // Italic, so it doesn't read as one more axis label like the date
        // just above it.
        Text(
          newCardsChartCaption(limit),
          style: quiet?.copyWith(fontStyle: FontStyle.italic),
        ),
      ],
    );
  }

  /// "Nov 7".
  String _shortDate(DateTime day) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[day.month - 1]} ${day.day}';
  }

  /// "Today", then the weekday of each day after it.
  String _forecastLabel(DateTime today, int daysAhead) {
    if (daysAhead == 0) return 'Today';
    return _weekdayName(
      DateTime(today.year, today.month, today.day + daysAhead),
    );
  }

  /// "Mon" to "Sun".
  String _weekdayName(DateTime day) {
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return weekdays[day.weekday - 1];
  }

  /// Suspends a leech, with a snackbar to undo it.
  void _suspendLeech(AppProvider provider, _LeechCard leech) {
    provider.setCardSuspended(leech.card, true);
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text('Suspended "${leech.vocab.targetWord}"'),
        // With an action a snackbar persists by default; an old Undo would
        // stay for minutes, across screens.
        persist: false,
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => provider.setCardSuspended(leech.card, false),
        ),
      ),
    );
  }

  Widget _bar(
    BuildContext context, {
    required String label,
    required int count,
    required int maximum,
    required String tooltip,
    Color? color,
  }) {
    final barHeight = maximum == 0 ? 2.0 : 60.0 * count / maximum;
    final theme = Theme.of(context);
    return Semantics(
      label: tooltip,
      excludeSemantics: true,
      child: Tooltip(
        message: tooltip,
        child: Column(
          children: [
            // Seven bars leave room to print each count.
            if (count > 0)
              Text(
                formatCount(count),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            const SizedBox(height: 2),
            Expanded(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  // Wide enough that the week doesn't look empty.
                  width: 32,
                  height: barHeight,
                  decoration: BoxDecoration(
                    color: color ?? Theme.of(context).colorScheme.primary,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(3),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              height: 20,
              child: Text(label, style: Theme.of(context).textTheme.labelSmall),
            ),
          ],
        ),
      ),
    );
  }

  /// The shade of accuracy [level] (see [accuracyLevel]): one green, the
  /// study session's right, from pale to full, so the steps differ in
  /// lightness and stay apart for colour-blind eyes too. 0 is a day with no
  /// reviews, as in [_activityColor].
  Color _accuracyColor(ColorScheme colors, int level) {
    if (level == 0) return colors.surfaceContainerHighest;
    return Color.lerp(
      colors.surfaceContainerHighest,
      _rightColor,
      0.2 + level * 0.16,
    )!;
  }

  Color _activityColor(ColorScheme colors, int level) {
    if (level == 0) return colors.surfaceContainerHighest;
    return Color.lerp(
      colors.surfaceContainerHighest,
      colors.primary,
      level / 4,
    )!;
  }

  List<_LeechCard> _findLeeches(List<Lesson> lessons) {
    final cardsById = <String, _LeechCard>{};
    for (final lesson in lessons) {
      for (final vocab in lesson.vocabularies) {
        for (final card in vocab.cards) {
          if (card.isLeech) {
            cardsById.putIfAbsent(
              card.id,
              () => _LeechCard(lesson: lesson, vocab: vocab, card: card),
            );
          }
        }
      }
    }
    final leeches = cardsById.values.toList()
      ..sort(
        (first, second) =>
            second.card.recentAgains.compareTo(first.card.recentAgains),
      );
    return leeches;
  }
}

class _LeechCard {
  const _LeechCard({
    required this.lesson,
    required this.vocab,
    required this.card,
  });

  /// The first lesson with [vocab], whose editor the leech opens.
  final Lesson lesson;
  final VocabItem vocab;
  final SrsCard card;
}

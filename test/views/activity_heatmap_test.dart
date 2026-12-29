import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:lingua_srs/views/activity_heatmap_view.dart';
import 'package:lingua_srs/views/sentence_pool_view.dart';
import 'package:lingua_srs/views/vocab/vocab_edit_dialog.dart';
import 'package:lingua_srs/widgets/adaptive_scaffold.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/app_harness.dart' show FakeAudioService;
import '../support/library_files.dart';
import '../support/secret_storage_mock.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(setUpSecretStorage);
  keepLibraryInPreferences();

  late AppProvider provider;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'lingua_srs_windows_legacy_migration_complete': true,
    });
    provider = AppProvider();
    for (var attempt = 0; attempt < 100 && provider.isLoading; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(provider.isLoading, isFalse);
  });

  tearDown(() {
    provider.dispose();
  });

  // The ListView builds lazily, so a view tall enough for every section lets
  // the tests find the stage line and the leeches below the summary.
  void useTallView(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('shows a non-scrollable empty state when there are no reviews', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: ActivityHeatmapView()),
      ),
    );

    expect(find.text('No study activity yet'), findsOneWidget);
    expect(
      find.text('Review vocabulary to see your activity here.'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('legend-low')), findsNothing);
    expect(find.text('Jan'), findsNothing);
    expect(find.byType(Scrollable), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('records and persists daily reviews for the activity calendar', (
    tester,
  ) async {
    useTallView(tester);
    for (final rating in SrsRating.values) {
      await provider.recordCardReview(
        SrsCard(direction: CardDirection.targetToNative),
        rating,
      );
    }

    final today = DateTime.now();
    expect(
      provider.dailyReviewCounts[DateTime(today.year, today.month, today.day)],
      SrsRating.values.length,
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: ActivityHeatmapView()),
      ),
    );
    expect(find.text('Study activity'), findsOneWidget);
    expect(
      find.text('${SrsRating.values.length} reviews in the past year'),
      findsOneWidget,
    );
    // The legend's ends are the scale in numbers: none, and the review limit.
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('legend-low'))).data,
      '0',
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('legend-high'))).data,
      '100+ reviews (daily limit)',
    );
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
    // Only today has reviews, so the calendar is this week's column, which is
    // labelled with the month of its Monday: on Dec 1–6, 2026 that is Nov.
    final weekStart = DateTime(
      today.year,
      today.month,
      today.day - (today.weekday - DateTime.monday),
    );
    expect(find.text(months[weekStart.month - 1]), findsOneWidget);
    expect(find.byType(RotatedBox), findsWidgets);
    expect(find.text('Cards by stage'), findsOneWidget);
    expect(find.byTooltip('New: 0 cards'), findsOneWidget);

    final restoredCounts = await StorageService.loadDailyReviewCounts();
    expect(
      restoredCounts[DateTime(today.year, today.month, today.day)],
      SrsRating.values.length,
    );
  });

  String dayLabel(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  Finder dayCells() => find.byWidgetPredicate(
    (widget) =>
        widget is Tooltip &&
        RegExp(r'^\d{4}-\d{2}-\d{2}: ').hasMatch(widget.message ?? ''),
  );

  testWidgets('a day with one review says "1 review"', (tester) async {
    await provider.recordCardReview(
      SrsCard(direction: CardDirection.targetToNative),
      SrsRating.good,
    );
    final today = DateTime.now();

    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: ActivityHeatmapView()),
      ),
    );

    // A new card answered Good: right, and a new card started.
    expect(
      find.byTooltip('${dayLabel(today)}: 1 review, 1 right (100%), 1 new'),
      findsOneWidget,
    );
    expect(find.text('1 review in the past year'), findsOneWidget);
  });

  testWidgets('the weekday labels are on their own rows', (tester) async {
    useTallView(tester);
    await provider.recordCardReview(
      SrsCard(direction: CardDirection.targetToNative),
      SrsRating.good,
    );
    final today = DateTime.now();

    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: ActivityHeatmapView()),
      ),
    );

    // Weeks start on Monday, one 16-pixel row per day, so the Monday row is
    // (weekday - 1) rows above today's cell. The labels sat one row too low,
    // which put Saturday on the "Fri" row.
    final cell = tester.getTopLeft(
      find.byTooltip('${dayLabel(today)}: 1 review, 1 right (100%), 1 new'),
    );
    final mondayTop = cell.dy - (today.weekday - DateTime.monday) * 16;
    Offset labelTopLeft(String label) {
      final labels = find.text(label);
      for (var i = 0; i < labels.evaluate().length; i++) {
        final topLeft = tester.getTopLeft(labels.at(i));
        // The calendar's labels are left of its cells; the 7-day forecast
        // has weekday names too.
        if (topLeft.dx < cell.dx) return topLeft;
      }
      fail('No "$label" label next to the calendar');
    }

    expect(labelTopLeft('Mon').dy, mondayTop);
    expect(labelTopLeft('Wed').dy, mondayTop + 2 * 16);
    expect(labelTopLeft('Fri').dy, mondayTop + 4 * 16);
  });

  testWidgets('days outside the calendar range have no tooltip', (
    tester,
  ) async {
    await provider.recordCardReview(
      SrsCard(direction: CardDirection.targetToNative),
      SrsRating.good,
    );
    final today = DateTime.now();
    final tomorrow = DateTime(today.year, today.month, today.day + 1);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: ActivityHeatmapView()),
      ),
    );

    // The only reviews are today's, so today is the only day in range, even
    // though the week's other days take up space in its column.
    expect(dayCells(), findsOneWidget);
    expect(find.byTooltip('${dayLabel(tomorrow)}: 0 reviews'), findsNothing);
  });

  testWidgets('opens scrolled to the newest week', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime.now();
    await provider.recordCardReview(
      SrsCard(direction: CardDirection.targetToNative),
      SrsRating.good,
      at: now.subtract(const Duration(days: 200)),
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: ActivityHeatmapView()),
      ),
    );
    await tester.pumpAndSettle();

    final calendar = tester.state<ScrollableState>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.right,
      ),
    );
    expect(calendar.position.maxScrollExtent, greaterThan(0));
    expect(calendar.position.pixels, calendar.position.maxScrollExtent);
  });

  group('calendarWeekStart', () {
    test('is the Monday of the week, at midnight', () {
      expect(calendarWeekStart(DateTime(2026, 11, 2)), DateTime(2026, 11, 2));
      expect(
        calendarWeekStart(DateTime(2026, 11, 4, 15, 30)),
        DateTime(2026, 11, 2),
      );
      expect(calendarWeekStart(DateTime(2026, 11, 8)), DateTime(2026, 11, 2));
    });

    test('crosses month and year boundaries', () {
      expect(calendarWeekStart(DateTime(2026, 12, 1)), DateTime(2026, 11, 30));
      expect(calendarWeekStart(DateTime(2027, 1, 3)), DateTime(2026, 12, 28));
    });

    test('is the Monday after a clock change mid-week', () {
      // Egypt moves its clocks forward on Friday 2026-04-24; the week still
      // starts on Monday the 20th wherever the test runs.
      final monday = calendarWeekStart(DateTime(2026, 4, 25));
      expect(monday, DateTime(2026, 4, 20));
      expect(monday.weekday, DateTime.monday);
    });
  });

  testWidgets('sums up the streak, today and right and wrong', (tester) async {
    for (final rating in [SrsRating.again, SrsRating.good, SrsRating.easy]) {
      await provider.recordCardReview(
        SrsCard(direction: CardDirection.targetToNative),
        rating,
      );
    }
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    await provider.recordCardReview(
      SrsCard(direction: CardDirection.targetToNative),
      SrsRating.hard,
      at: yesterday,
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: ActivityHeatmapView()),
      ),
    );

    Finder inTile(String key, String text) => find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.text(text),
    );
    expect(inTile('summary-streak', 'Streak'), findsOneWidget);
    expect(inTile('summary-streak', '2'), findsOneWidget);
    expect(inTile('summary-streak', 'days'), findsOneWidget);
    expect(inTile('summary-today', 'Today'), findsOneWidget);
    expect(inTile('summary-today', '3'), findsOneWidget);
    expect(inTile('summary-today', 'reviews'), findsOneWidget);
    expect(inTile('summary-today', '3 new cards'), findsOneWidget);
    expect(inTile('summary-answers', 'Last 30 days'), findsOneWidget);
    // Good and Easy are right; Again and Hard are wrong: 2 of 4.
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('2 right'), findsOneWidget);
    expect(find.text('2 wrong'), findsOneWidget);
    // Each rating's count, so it shows which of the two made up more.
    expect(find.text('Good 1 · Easy 1'), findsOneWidget);
    expect(find.text('Again 1 · Hard 1'), findsOneWidget);
    // A ring of right in green over wrong in red, as in the study session.
    final ring = tester.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    expect(ring.value, 0.5);
    expect(ring.color, Colors.green.shade600);
    expect(ring.backgroundColor, Colors.red.shade600);
  });

  testWidgets('shows the next 7 days and stages on one line', (tester) async {
    useTallView(tester);
    final now = DateTime.now();
    SrsCard due(DateTime date) => SrsCard(
      direction: CardDirection.targetToNative,
      status: SrsStatus.review,
      interval: 3,
      lastReviewed: date.subtract(const Duration(days: 3)),
      dueDate: date,
    );
    provider.lessons.add(
      Lesson(
        targetLanguage: 'ko',
        title: 'L',
        vocabularies: [
          VocabItem(
            targetWord: 'a',
            translation: 'a',
            pos: 'nouns',
            cardTargetToNative: due(now.subtract(const Duration(days: 2))),
          ),
          VocabItem(
            targetWord: 'b',
            translation: 'b',
            pos: 'nouns',
            cardTargetToNative: due(now.add(const Duration(days: 1))),
          ),
          VocabItem(targetWord: 'c', translation: 'c', pos: 'nouns'),
        ],
      ),
    );
    await provider.recordCardReview(
      SrsCard(direction: CardDirection.targetToNative),
      SrsRating.good,
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: ActivityHeatmapView()),
      ),
    );

    expect(find.text('Next 7 days'), findsOneWidget);
    expect(
      find.text(
        'All cards coming due, before your limit of 100 reviews '
        'per 24 hours',
      ),
      findsOneWidget,
    );
    expect(find.byTooltip('Today: 1 due'), findsOneWidget);
    // Each forecast bar prints its count.
    expect(
      find.descendant(
        of: find.byTooltip('Today: 1 due'),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
    // The deck by stage comes before the forecast.
    expect(
      tester.getTopLeft(find.text('Cards by stage')).dy,
      lessThan(tester.getTopLeft(find.text('Next 7 days')).dy),
    );
    expect(find.text('1 new'), findsOneWidget);
    expect(find.text('2 review'), findsOneWidget);
    expect(find.byTooltip('Review: 2 cards'), findsOneWidget);

    // Today's bar in the Due badge's amber.
    final todayBar = tester.widget<Container>(
      find
          .descendant(
            of: find.byTooltip('Today: 1 due'),
            matching: find.byType(Container),
          )
          .last,
    );
    expect(
      (todayBar.decoration as BoxDecoration?)?.color,
      Colors.amber.shade800,
    );
  });

  group('hourlyForecastSummary', () {
    test('counts cards due now, then more over the next hours', () {
      expect(
        hourlyForecastSummary(dueNow: 12, within6h: 30, later24h: 65),
        '12 due now · 30 more in the next 6 hours · '
        '65 more by this time tomorrow',
      );
    });

    test('leaves out empty spans', () {
      expect(
        hourlyForecastSummary(dueNow: 3, within6h: 0, later24h: 5),
        '3 due now · 5 more by this time tomorrow',
      );
      expect(
        hourlyForecastSummary(dueNow: 3, within6h: 0, later24h: 0),
        '3 due now',
      );
    });

    test('says when the next card is due while none is', () {
      expect(
        hourlyForecastSummary(
          dueNow: 0,
          within6h: 4,
          later24h: 2,
          nextDue: 'at 6:20 PM',
        ),
        'Next card due at 6:20 PM · 4 in the next 6 hours · '
        '2 more by this time tomorrow',
      );
      expect(
        hourlyForecastSummary(
          dueNow: 0,
          within6h: 0,
          later24h: 1,
          nextDue: 'tomorrow at 8:00 AM',
        ),
        'Next card due tomorrow at 8:00 AM · 1 by this time tomorrow',
      );
      expect(
        hourlyForecastSummary(dueNow: 0, within6h: 0, later24h: 0),
        'Nothing due',
      );
    });
  });

  testWidgets('shows the cards coming due over the next 48 hours', (
    tester,
  ) async {
    useTallView(tester);
    final now = DateTime.now();
    SrsCard due(DateTime date) => SrsCard(
      direction: CardDirection.targetToNative,
      status: SrsStatus.review,
      interval: 3,
      lastReviewed: date.subtract(const Duration(days: 3)),
      dueDate: date,
    );
    provider.lessons.add(
      Lesson(
        targetLanguage: 'ko',
        title: 'L',
        vocabularies: [
          VocabItem(
            targetWord: 'a',
            translation: 'a',
            pos: 'nouns',
            cardTargetToNative: due(now.subtract(const Duration(days: 2))),
          ),
          VocabItem(
            targetWord: 'b',
            translation: 'b',
            pos: 'nouns',
            cardTargetToNative: due(now.add(const Duration(hours: 3))),
          ),
          VocabItem(
            targetWord: 'c',
            translation: 'c',
            pos: 'nouns',
            cardTargetToNative: due(now.add(const Duration(hours: 10))),
          ),
        ],
      ),
    );
    await provider.recordCardReview(
      SrsCard(direction: CardDirection.targetToNative),
      SrsRating.good,
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: ActivityHeatmapView()),
      ),
    );

    expect(find.text('Next 48 hours'), findsOneWidget);
    expect(
      find.text(
        '1 due now · 1 more in the next 6 hours · '
        '1 more by this time tomorrow',
      ),
      findsOneWidget,
    );
    expect(find.text('Now'), findsOneWidget);
    // On an 800-wide view it keeps to the left column, under Next 7 days,
    // so two hours a bar; the overdue card is in the first.
    final tooltips = tester
        .widgetList<Tooltip>(
          find.descendant(
            of: find
                .ancestor(
                  of: find.text('Next 48 hours'),
                  matching: find.byType(Column),
                )
                .first,
            matching: find.byType(Tooltip),
          ),
        )
        .map((tooltip) => tooltip.message!)
        .toList();
    expect(tooltips, hasLength(24));
    // 20 of page padding and a 360-wide column: no wider than Next 7 days.
    expect(tester.getTopRight(find.byTooltip(tooltips.last)).dx, 380);
    expect(
      tester.getTopLeft(find.text('Next 48 hours')).dx,
      tester.getTopLeft(find.text('Next 7 days')).dx,
    );
    expect(tooltips.first, startsWith('Now to '));
    expect(tooltips.first, endsWith(': 1 due'));
    expect(
      tooltips.where((message) => message.endsWith(': 1 due')),
      hasLength(3),
    );
    // It comes after the 7-day forecast, which stays the focus.
    expect(
      tester.getTopLeft(find.text('Next 48 hours')).dy,
      greaterThan(tester.getTopLeft(find.text('Next 7 days')).dy),
    );
    // In grey, not the primary colour or the Due amber of Next 7 days.
    final firstBar = tester.widget<Container>(
      find
          .descendant(
            of: find.byTooltip(tooltips.first),
            matching: find.byType(Container),
          )
          .last,
    );
    final context = tester.element(find.text('Next 48 hours'));
    expect(
      (firstBar.decoration as BoxDecoration?)?.color,
      Theme.of(context).colorScheme.outline,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a bar of the next 48 hours is an hour on a mid-sized window, two on a '
    'phone',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      provider.lessons.add(
        Lesson(
          targetLanguage: 'ko',
          title: 'L',
          vocabularies: [
            VocabItem(
              targetWord: 'a',
              translation: 'a',
              pos: 'nouns',
              cardTargetToNative: SrsCard(
                direction: CardDirection.targetToNative,
                status: SrsStatus.review,
                interval: 3,
                lastReviewed: DateTime.now().subtract(const Duration(days: 3)),
                dueDate: DateTime.now().add(const Duration(hours: 5)),
              ),
            ),
            // A new card, so New cards shows too.
            VocabItem(targetWord: 'c', translation: 'c', pos: 'nouns'),
          ],
        ),
      );

      Future<int> barsAt(double width) async {
        tester.view.physicalSize = Size(width, 2000);
        await tester.pumpWidget(
          ChangeNotifierProvider<AppProvider>.value(
            value: provider,
            child: const MaterialApp(home: ActivityHeatmapView()),
          ),
        );
        await tester.pump();
        final section = find
            .ancestor(
              of: find.text('Next 48 hours'),
              matching: find.byType(Column),
            )
            .first;
        return find
            .descendant(of: section, matching: find.byType(Tooltip))
            .evaluate()
            .length;
      }

      expect(await barsAt(360), 24);
      // In one column it comes right under Next 7 days, before New cards.
      final daily = tester.getTopLeft(find.text('Next 7 days')).dy;
      final hourly = tester.getTopLeft(find.text('Next 48 hours')).dy;
      expect(hourly, greaterThan(daily));
      expect(hourly, lessThan(tester.getTopLeft(find.text('New cards')).dy));
      // One column, 560 wide: room for an hour a bar.
      expect(await barsAt(600), 48);
      expect(tester.takeException(), isNull);
    },
  );

  group('on a wide window', () {
    Future<void> pumpAt(WidgetTester tester, double width) async {
      tester.view.physicalSize = Size(width, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      provider.lessons.add(
        Lesson(
          targetLanguage: 'ko',
          title: 'L',
          vocabularies: [
            VocabItem(
              targetWord: 'a',
              translation: 'a',
              pos: 'nouns',
              cardTargetToNative: SrsCard(
                direction: CardDirection.targetToNative,
                status: SrsStatus.review,
                interval: 3,
                lastReviewed: DateTime.now().subtract(const Duration(days: 5)),
                dueDate: DateTime.now().subtract(const Duration(days: 2)),
              ),
            ),
            VocabItem(targetWord: 'c', translation: 'c', pos: 'nouns'),
          ],
        ),
      );
      await provider.recordCardReview(
        SrsCard(direction: CardDirection.targetToNative),
        SrsRating.good,
      );
      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: provider,
          child: const MaterialApp(home: ActivityHeatmapView()),
        ),
      );
    }

    testWidgets('the content is centred at a fixed width', (tester) async {
      await pumpAt(tester, 1600);

      // 880 wide, so 360 is left over on each side. The sections used to
      // stretch from one edge of the window to the other.
      expect(tester.getTopLeft(find.text('Cards by stage')).dx, 360);
      expect(
        tester.getTopRight(find.text('Today').last).dx,
        lessThanOrEqualTo(1600 - 360),
      );
      // Next 7 days and New cards share a row.
      final forecast = tester.getTopLeft(find.text('Next 7 days'));
      final newCards = tester.getTopLeft(find.text('New cards'));
      expect(newCards.dy, forecast.dy);
      expect(newCards.dx, greaterThan(forecast.dx));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the summary tiles share a row', (tester) async {
      await pumpAt(tester, 1600);

      final streak = tester.getRect(
        find.byKey(const ValueKey('summary-streak')),
      );
      final today = tester.getRect(find.byKey(const ValueKey('summary-today')));
      final answers = tester.getRect(
        find.byKey(const ValueKey('summary-answers')),
      );
      expect(streak.left, 360);
      expect(today.left, greaterThan(streak.right));
      expect(answers.left, greaterThan(today.right));
      expect(answers.right, closeTo(1600 - 360, 0.01));
      // One row, all as tall as the tallest.
      expect(today.top, streak.top);
      expect(answers.top, streak.top);
      expect(today.height, streak.height);
      expect(answers.height, streak.height);
    });

    testWidgets('a tablet in portrait gets the summary row, charts stacked', (
      tester,
    ) async {
      await pumpAt(tester, 690);

      final streak = tester.getRect(
        find.byKey(const ValueKey('summary-streak')),
      );
      final today = tester.getRect(find.byKey(const ValueKey('summary-today')));
      final answers = tester.getRect(
        find.byKey(const ValueKey('summary-answers')),
      );
      expect(streak.left, 20);
      expect(today.top, streak.top);
      expect(answers.top, streak.top);
      expect(answers.right, closeTo(670, 0.01));
      // Too narrow for the two charts side by side.
      final forecast = tester.getTopLeft(find.text('Next 7 days'));
      final newCards = tester.getTopLeft(find.text('New cards'));
      expect(newCards.dx, forecast.dx);
      expect(newCards.dy, greaterThan(forecast.dy));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the narrowest phone puts the ratings under their counts', (
      tester,
    ) async {
      await pumpAt(tester, 320);

      // One Good answer, from pumpAt.
      final count = tester.getRect(find.text('1 right'));
      final ratings = tester.getRect(find.text('Good 1 · Easy 0'));
      expect(ratings.top, greaterThanOrEqualTo(count.bottom));
      expect(ratings.right, lessThanOrEqualTo(300));
      expect(tester.takeException(), isNull);

      // At 360 they are beside the count, as on wider screens.
      tester.view.physicalSize = const Size(360, 2000);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.text('Good 1 · Easy 0')).left,
        greaterThan(tester.getRect(find.text('1 right')).right),
      );
    });

    testWidgets('the legend ends near a short calendar', (tester) async {
      await pumpAt(tester, 1600);

      // One week of calendar: the legend sat at the window's far edge.
      expect(
        tester.getTopRight(find.byKey(const ValueKey('legend-high'))).dx,
        lessThan(800),
      );
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('legend-low'))).dx,
        greaterThanOrEqualTo(360),
      );
    });

    testWidgets('a narrow window keeps one column, edge to edge', (
      tester,
    ) async {
      await pumpAt(tester, 400);

      expect(tester.getTopLeft(find.text('Cards by stage')).dx, 20);
      final forecast = tester.getTopLeft(find.text('Next 7 days'));
      final newCards = tester.getTopLeft(find.text('New cards'));
      expect(newCards.dx, forecast.dx);
      expect(newCards.dy, greaterThan(forecast.dy));
      // Streak and Today share a row, with the answers underneath.
      final streak = tester.getRect(
        find.byKey(const ValueKey('summary-streak')),
      );
      final today = tester.getRect(find.byKey(const ValueKey('summary-today')));
      final answers = tester.getRect(
        find.byKey(const ValueKey('summary-answers')),
      );
      expect(streak.left, 20);
      expect(today.top, streak.top);
      expect(today.right, closeTo(380, 0.01));
      expect(answers.top, greaterThan(streak.bottom));
      expect(answers.left, 20);
      expect(answers.right, 380);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('a leech can be suspended, and the suspension undone', (
    tester,
  ) async {
    useTallView(tester);
    final card = SrsCard(
      direction: CardDirection.targetToNative,
      lapses: 8,
      status: SrsStatus.review,
    );
    provider.lessons.add(
      Lesson(
        targetLanguage: 'ko',
        title: 'L',
        vocabularies: [
          VocabItem(
            targetWord: 'word',
            translation: 'meaning',
            pos: 'nouns',
            cardTargetToNative: card,
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: ActivityHeatmapView()),
      ),
    );
    expect(find.text('Leeches (1)'), findsOneWidget);

    await tester.tap(find.byTooltip('Suspend'));
    await tester.pumpAndSettle();
    expect(card.isSuspended, isTrue);
    expect(find.text('Leeches (1)'), findsNothing);
    expect(find.text('Suspended "word"'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(card.isSuspended, isFalse);
    expect(find.text('Leeches (1)'), findsOneWidget);
  });

  testWidgets('tapping a leech opens its word in the editor', (tester) async {
    useTallView(tester);
    final card = SrsCard(
      direction: CardDirection.targetToNative,
      lapses: 8,
      status: SrsStatus.review,
    );
    final vocab = VocabItem(
      targetWord: '寿司',
      reading: 'すし',
      translation: 'sushi',
      pos: 'nouns',
      cardTargetToNative: card,
    );
    final lesson = Lesson(
      targetLanguage: 'ja',
      title: 'Japanese',
      vocabularies: [vocab],
    );
    provider.lessons.add(lesson);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppProvider>.value(value: provider),
          ChangeNotifierProvider<AudioService>(
            create: (_) => FakeAudioService(),
          ),
        ],
        child: const MaterialApp(home: ActivityHeatmapView()),
      ),
    );
    await tester.tap(find.byKey(ValueKey('leech-${card.id}')));
    await tester.pumpAndSettle();

    final dialog = tester.widget<VocabEditDialog>(find.byType(VocabEditDialog));
    expect(dialog.vocab, same(vocab));
    expect(dialog.lessonId, lesson.id);
    // With what a lesson's word list offers.
    expect(find.byTooltip('More word actions'), findsOneWidget);
    expect(dialog.inStudySession, isFalse);
  });

  testWidgets('the suspension snackbar goes away on its own', (tester) async {
    useTallView(tester);
    provider.lessons.add(
      Lesson(
        targetLanguage: 'ko',
        title: 'L',
        vocabularies: [
          VocabItem(
            targetWord: 'word',
            translation: 'meaning',
            pos: 'nouns',
            cardTargetToNative: SrsCard(
              direction: CardDirection.targetToNative,
              lapses: 8,
              status: SrsStatus.review,
            ),
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: ActivityHeatmapView()),
      ),
    );

    await tester.tap(find.byTooltip('Suspend'));
    await tester.pumpAndSettle();
    expect(find.text('Suspended "word"'), findsOneWidget);

    // A snackbar with an action persists unless told otherwise; an old Undo
    // stayed on screen for minutes, across screens.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Suspended "word"'), findsNothing);
  });

  group('activityLevel', () {
    test('is 0 without reviews', () {
      expect(activityLevel(0, 100), 0);
      expect(activityLevel(0, 0), 0);
    });

    test('splits the busiest day into quarters', () {
      expect(activityLevel(1, 100), 1);
      expect(activityLevel(25, 100), 1);
      expect(activityLevel(26, 100), 2);
      expect(activityLevel(50, 100), 2);
      expect(activityLevel(75, 100), 3);
      expect(activityLevel(76, 100), 4);
      expect(activityLevel(100, 100), 4);
    });

    test('gives a quiet calendar the darkest shade on its busiest day', () {
      expect(activityLevel(1, 1), 4);
      expect(activityLevel(1, 2), 2);
      expect(activityLevel(2, 2), 4);
    });

    test('ranges match the levels, and skip levels no count gets', () {
      expect(activityLevelRange(1, 100), (1, 25));
      expect(activityLevelRange(4, 100), (76, 100));
      expect(activityLevelRange(1, 2), isNull);
      expect(activityLevelRange(2, 2), (1, 1));
      expect(activityLevelRange(4, 2), (2, 2));
      for (var busiest = 1; busiest <= 12; busiest++) {
        for (var count = 1; count <= busiest; count++) {
          final range = activityLevelRange(
            activityLevel(count, busiest),
            busiest,
          )!;
          expect(count, inInclusiveRange(range.$1, range.$2));
        }
      }
    });
  });

  test(
    'the scale ends at the review limit, or the busiest day without one',
    () {
      expect(activityScaleTop(limit: 100, busiest: 69), 100);
      expect(activityScaleTop(limit: 100, busiest: 150), 100);
      expect(activityScaleTop(limit: 0, busiest: 69), 69);
      // Over the top is still the darkest shade.
      expect(activityLevel(150, 100), 4);
    },
  );

  testWidgets('shades days by the review limit', (tester) async {
    final today = DateTime.now();
    DateTime daysAgo(int days) =>
        DateTime(today.year, today.month, today.day - days);
    late AppProvider fresh;
    await tester.runAsync(() async {
      await StorageService.saveDailyReviewCounts({
        daysAgo(0): 150,
        daysAgo(1): 100,
        daysAgo(2): 40,
      });
      fresh = AppProvider();
      for (var attempt = 0; attempt < 100 && fresh.isLoading; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    addTearDown(fresh.dispose);
    expect(fresh.maxReviews24h, 100);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: fresh,
        child: const MaterialApp(home: ActivityHeatmapView()),
      ),
    );

    Color? cellColor(String message) {
      final box = tester.widget<Container>(
        find
            .descendant(
              of: find.byTooltip(message),
              matching: find.byType(Container),
            )
            .last,
      );
      return (box.decoration as BoxDecoration?)?.color;
    }

    // A day at the limit and a day over it are both the darkest shade; by
    // the busiest day, 100 was a lighter shade than 150.
    final over = cellColor('${dayLabel(daysAgo(0))}: 150 reviews');
    expect(cellColor('${dayLabel(daysAgo(1))}: 100 reviews'), over);
    expect(cellColor('${dayLabel(daysAgo(2))}: 40 reviews'), isNot(over));
    expect(cellColor('76 reviews or more'), over);
    expect(find.byTooltip('1–25 reviews'), findsOneWidget);
    expect(find.byTooltip('76–100 reviews'), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('legend-high'))).data,
      '100+ reviews (daily limit)',
    );
  });

  testWidgets('shades days by the busiest day shown without a limit', (
    tester,
  ) async {
    final today = DateTime.now();
    final day = DateTime(today.year, today.month, today.day);
    final earlier = DateTime(today.year, today.month, today.day - 1);
    late AppProvider fresh;
    await tester.runAsync(() async {
      await StorageService.saveDailyReviewCounts({day: 100, earlier: 40});
      fresh = AppProvider();
      for (var attempt = 0; attempt < 100 && fresh.isLoading; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      // No review limit: the scale ends at the busiest day.
      await fresh.setMaxReviews24h(null);
    });
    addTearDown(fresh.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: fresh,
        child: const MaterialApp(home: ActivityHeatmapView()),
      ),
    );

    Color? cellColor(String message) {
      final box = tester.widget<Container>(
        find
            .descendant(
              of: find.byTooltip(message),
              matching: find.byType(Container),
            )
            .last,
      );
      return (box.decoration as BoxDecoration?)?.color;
    }

    // At fixed thresholds, both days were the darkest shade.
    expect(
      cellColor('${dayLabel(day)}: 100 reviews'),
      isNot(cellColor('${dayLabel(earlier)}: 40 reviews')),
    );
    expect(find.byTooltip('1–25 reviews'), findsOneWidget);
    expect(find.byTooltip('76–100 reviews'), findsOneWidget);
    expect(find.byTooltip('No reviews'), findsOneWidget);
  });

  testWidgets('puts commas in large counts', (tester) async {
    final today = DateTime.now();
    final day = DateTime(today.year, today.month, today.day);
    late AppProvider fresh;
    await tester.runAsync(() async {
      await StorageService.saveDailyReviewCounts({day: 1234});
      fresh = AppProvider();
      for (var attempt = 0; attempt < 100 && fresh.isLoading; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      // No review limit: the scale ends at the busiest day.
      await fresh.setMaxReviews24h(null);
    });
    addTearDown(fresh.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: fresh,
        child: const MaterialApp(home: ActivityHeatmapView()),
      ),
    );

    expect(find.text('1,234 reviews in the past year'), findsOneWidget);
    // Today's tile shrinks the count to fit rather than overflowing.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('summary-today')),
        matching: find.text('1,234'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('${dayLabel(day)}: 1,234 reviews'), findsOneWidget);
    expect(find.byTooltip('926–1,234 reviews'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('legend-high'))).data,
      '1,234 reviews (busiest day)',
    );
  });

  testWidgets('shows the cards waiting before the first review', (
    tester,
  ) async {
    provider.lessons.add(
      Lesson(
        targetLanguage: 'ko',
        title: 'New words',
        vocabularies: [
          VocabItem(targetWord: 'a', translation: 'b', pos: 'nouns'),
          VocabItem(targetWord: 'c', translation: 'd', pos: 'nouns'),
        ],
      ),
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: ActivityHeatmapView()),
      ),
    );

    expect(find.text('No study activity yet'), findsOneWidget);
    expect(find.text('Cards by stage'), findsOneWidget);
    // Nouns study KO ➔ EN only by default: one card each.
    expect(find.byTooltip('New: 2 cards'), findsOneWidget);
    expect(find.byKey(const ValueKey('legend-low')), findsNothing);
    expect(find.textContaining('in the past year'), findsNothing);
    expect(dayCells(), findsNothing);
  });

  testWidgets('backfills activity from last review dates on first load', (
    tester,
  ) async {
    final reviewed = DateTime.now().subtract(const Duration(days: 3));
    late AppProvider fresh;
    // Real timers and storage I/O don't progress inside testWidgets' fake zone.
    await tester.runAsync(() async {
      await StorageService.saveLessons([
        Lesson(
          targetLanguage: 'ko',
          title: 'Old',
          vocabularies: [
            VocabItem(
              targetWord: 'a',
              translation: 'b',
              pos: 'nouns',
              cardTargetToNative: SrsCard(
                direction: CardDirection.targetToNative,
                status: SrsStatus.review,
                lastReviewed: reviewed,
              ),
            ),
          ],
        ),
      ]);
      fresh = AppProvider();
      for (var attempt = 0; attempt < 100 && fresh.isLoading; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    addTearDown(fresh.dispose);
    expect(
      fresh.dailyReviewCounts[DateTime(
        reviewed.year,
        reviewed.month,
        reviewed.day,
      )],
      1,
    );
  });

  testWidgets('lists cards by recent Agains, not their total (#565)', (
    tester,
  ) async {
    useTallView(tester);
    SrsCard card(String id, int lapses, String history) => SrsCard(
      id: id,
      direction: CardDirection.targetToNative,
      status: SrsStatus.review,
      interval: 30,
      lapses: lapses,
      againHistory: history,
    );
    VocabItem word(String text, SrsCard card) => VocabItem(
      targetWord: text,
      reading: text,
      translation: '$text meaning',
      pos: 'nouns',
      cardTargetToNative: card,
    );
    provider.lessons.add(
      Lesson(
        targetLanguage: 'ja',
        title: 'Words',
        vocabularies: [
          // Lapsed often once, right in most of its latest reviews.
          word('learned', card('learned', 12, '10010000')),
          // Enough Agains, but right 4 times since (#651).
          word('recovered', card('recovered', 5, '01110000')),
          word('half', card('half', 4, '01011010')),
          // Four answers since, but one is Hard, which isn't right.
          word('hard', card('hard', 3, '01112333')),
          word('most', card('most', 6, '11101110')),
        ],
      ),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: ActivityHeatmapView()),
      ),
    );

    expect(find.text('Leeches (3)'), findsOneWidget);
    expect(
      find.text(
        'Cards answered Again in at least 3 of their last 8 reviews, and not '
        'right 4 times since, may need a new approach.',
      ),
      findsOneWidget,
    );
    expect(find.text('learned'), findsNothing);
    expect(find.text('recovered'), findsNothing);
    expect(find.text('hard'), findsOneWidget);
    expect(find.text('Again 4 of last 8'), findsOneWidget);
    expect(find.text('Again 6 of last 8'), findsOneWidget);
    // The most recent Agains first.
    expect(
      tester.getTopLeft(find.text('most')).dy,
      lessThan(tester.getTopLeft(find.text('half')).dy),
    );
  });

  for (final (name, size) in [
    ('a phone', const Size(360, 640)),
    ('the foldable unfolded', const Size(750, 832)),
    ('the foldable on its side', const Size(832, 750)),
    ('a desktop window', const Size(1440, 900)),
  ]) {
    testWidgets('a leech row with its recent Agains fits $name', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final card = SrsCard(
        id: 'leech-card',
        direction: CardDirection.targetToNative,
        status: SrsStatus.review,
        interval: 6,
        lapses: 12,
        againHistory: '11111110',
      );
      provider.lessons.add(
        Lesson(
          targetLanguage: 'ja',
          title: 'Words',
          vocabularies: [
            VocabItem(
              targetWord: '寿司',
              reading: 'すし',
              translation: 'sushi, a dish of vinegared rice with fish',
              pos: 'nouns',
              cardTargetToNative: card,
            ),
          ],
        ),
      );
      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: provider,
          child: const MaterialApp(home: ActivityHeatmapView()),
        ),
      );

      final count = find.text('Again 7 of last 8');
      // The screen's own list, not the calendar's sideways scroll.
      await tester.scrollUntilVisible(
        count,
        200,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final part in [count, find.byTooltip('Suspend'), find.text('寿司')]) {
        final rect = tester.getRect(part);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(size.width));
      }
      // The label stays on one line, left of the Suspend button.
      expect(
        tester.renderObject<RenderParagraph>(count).didExceedMaxLines,
        isFalse,
      );
      expect(
        tester.getRect(count).right,
        lessThanOrEqualTo(tester.getRect(find.byTooltip('Suspend')).left),
      );
    });
  }

  testWidgets('shows unique enabled leeches at the lapse threshold', (
    tester,
  ) async {
    useTallView(tester);
    final leech = SrsCard(
      id: 'leech-card',
      direction: CardDirection.targetToNative,
      lapses: 8,
      status: SrsStatus.review,
    );
    provider.lessons.addAll([
      Lesson(
        targetLanguage: 'ko',
        title: 'First',
        vocabularies: [
          VocabItem(
            targetWord: 'word',
            translation: 'meaning',
            pos: 'nouns',
            cardTargetToNative: leech,
          ),
        ],
      ),
      Lesson(
        targetLanguage: 'ko',
        title: 'Second',
        vocabularies: [
          VocabItem(
            targetWord: 'duplicate',
            translation: 'meaning',
            pos: 'nouns',
            cardTargetToNative: leech,
          ),
          VocabItem(
            targetWord: 'not-yet',
            translation: 'not-yet',
            pos: 'nouns',
            cardTargetToNative: SrsCard(
              direction: CardDirection.targetToNative,
              lapses: 7,
              status: SrsStatus.learning,
            ),
          ),
          VocabItem(
            targetWord: 'disabled',
            translation: 'disabled',
            pos: 'nouns',
            cardTargetToNative: SrsCard(
              direction: CardDirection.targetToNative,
              isEnabled: false,
              lapses: 9,
            ),
          ),
        ],
      ),
    ]);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: ActivityHeatmapView()),
      ),
    );

    expect(find.text('0 reviews in the past year'), findsOneWidget);
    // No reviews yet, but the limit gives the scale its end.
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('legend-low'))).data,
      '0',
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('legend-high'))).data,
      '100+ reviews (daily limit)',
    );
    expect(find.text('No study activity yet'), findsNothing);
    expect(find.text('Leeches (1)'), findsOneWidget);
    expect(find.text('Cards by stage'), findsOneWidget);
    expect(find.byTooltip('Review: 1 card'), findsOneWidget);
    expect(find.byTooltip('Learning: 1 card'), findsOneWidget);
    expect(find.text('word'), findsOneWidget);
    expect(find.text('meaning'), findsOneWidget);
    // A leech from before Agains were kept starts with 8.
    expect(find.text('Again 8 of last 8'), findsOneWidget);
    expect(find.text('duplicate'), findsNothing);
    expect(find.text('not-yet'), findsNothing);
    expect(find.text('disabled'), findsNothing);
  });

  group('New cards', () {
    test('the limit line', () {
      expect(newCardsLimitText(4, 10), '4 of 10 started in the last 24 hours');
      expect(
        newCardsLimitText(12, null),
        '12 started in the last 24 hours (no limit)',
      );
    });

    test('the chart caption', () {
      expect(
        newCardsChartCaption(10),
        '*per calendar day. The limit refills 16 hours after a batch, '
        'and averages out to the limit per day.',
      );
      expect(newCardsChartCaption(null), '*per calendar day.');
      expect(newCardsChartCaption(0), '*per calendar day.');
    });

    test('the cards left and the time to start them', () {
      expect(
        newCardsLeftText(312, 10),
        '312 new cards left, about 32 days at 10 a day',
      );
      expect(
        newCardsLeftText(1, 10),
        '1 new card left, about 1 day at 10 a day',
      );
      expect(newCardsLeftText(1500, null), '1,500 new cards left');
      expect(newCardsLeftText(1500, 0), '1,500 new cards left');
      expect(newCardsLeftText(0, 10), 'Every card has been started');
    });

    testWidgets('shows the limit, the cards left and a bar per day', (
      tester,
    ) async {
      useTallView(tester);
      final lesson = Lesson(targetLanguage: 'ko', title: 'New cards')
        ..vocabularies.addAll([
          for (var i = 0; i < 3; i++)
            VocabItem(targetWord: '새$i', translation: 'new $i', pos: 'nouns'),
        ]);
      provider.lessons.add(lesson);
      await provider.recordCardReview(
        lesson.vocabularies.first.cardTargetToNative,
        SrsRating.good,
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: provider,
          child: const MaterialApp(home: ActivityHeatmapView()),
        ),
      );

      expect(find.text('New cards'), findsOneWidget);
      expect(find.text('1 of 10 started in the last 24 hours'), findsOneWidget);
      expect(
        find.text('2 new cards left, about 1 day at 10 a day'),
        findsOneWidget,
      );
      expect(find.text('Limit 10'), findsOneWidget);
      expect(
        find.text(
          '*per calendar day. The limit refills 16 hours after a batch, '
          'and averages out to the limit per day.',
        ),
        findsOneWidget,
      );
      expect(find.text('Today'), findsWidgets);
      final today = DateTime.now();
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
      expect(
        find.byTooltip('${months[today.month - 1]} ${today.day}: 1 new'),
        findsOneWidget,
      );
    });
  });

  testWidgets('opens study activity from the Lessons options on mobile', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: AdaptiveScaffold()),
      ),
    );

    expect(find.byType(NavigationDestination), findsNWidgets(4));
    expect(find.text('Activity'), findsNothing);

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    expect(find.text('Study activity'), findsOneWidget);

    await tester.tap(find.text('Study activity'));
    await tester.pumpAndSettle();
    expect(find.text('Study activity'), findsOneWidget);
    expect(find.text('No study activity yet'), findsOneWidget);
    expect(find.byType(Scrollable), findsNothing);
  });

  group('on desktop', () {
    Future<void> pumpDesktop(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: provider,
          child: const MaterialApp(home: AdaptiveScaffold()),
        ),
      );
    }

    testWidgets('study activity is a tab in the navigation rail', (
      tester,
    ) async {
      await pumpDesktop(tester);
      expect(find.byType(ActivityHeatmapView), findsNothing);

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text('Study activity'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ActivityHeatmapView), findsOneWidget);
      expect(find.text('No study activity yet'), findsOneWidget);
      // A tab, not a pushed screen: the rail stays and there is no way back.
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
    });

    testWidgets('narrowing the window stays on study activity', (tester) async {
      await pumpDesktop(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text('Study activity'),
        ),
      );
      await tester.pumpAndSettle();

      // Narrowed to the mobile layout, which has no tab for it: it stays
      // open as a full screen. It used to drop back to Lessons.
      tester.view.physicalSize = const Size(420, 900);
      await tester.pumpAndSettle();
      expect(find.byType(ActivityHeatmapView), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(BackButton), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Widened again, it is the rail's tab once more.
      tester.view.physicalSize = const Size(1400, 900);
      await tester.pumpAndSettle();
      expect(find.byType(ActivityHeatmapView), findsOneWidget);
      expect(
        tester
            .widget<NavigationRail>(find.byType(NavigationRail))
            .selectedIndex,
        4,
      );

      // Narrow, the back arrow leads to Lessons and the bottom bar.
      tester.view.physicalSize = const Size(420, 900);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(ActivityHeatmapView), findsNothing);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
      expect(find.byTooltip('More options'), findsOneWidget);
    });

    testWidgets('opened from the menu, it is the tab after widening', (
      tester,
    ) async {
      // A foldable or tablet in portrait, then turned on its side.
      tester.view.physicalSize = const Size(700, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: provider,
          child: const MaterialApp(home: AdaptiveScaffold()),
        ),
      );
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Study activity'));
      await tester.pumpAndSettle();
      expect(find.byType(ActivityHeatmapView), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);

      tester.view.physicalSize = const Size(900, 700);
      await tester.pumpAndSettle();
      // The same as choosing the tab there: the rail with it selected, and
      // no back arrow. It used to stay a pushed screen covering the rail.
      expect(find.byType(ActivityHeatmapView), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
      expect(
        tester
            .widget<NavigationRail>(find.byType(NavigationRail))
            .selectedIndex,
        4,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('narrowing the window stays on the open tab', (tester) async {
      await pumpDesktop(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text('Sentence Pool'),
        ),
      );
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(420, 900);
      await tester.pumpAndSettle();
      // The pages used to open on the one they last showed.
      expect(find.byType(SentencePoolView), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('a short rail keeps its tabs and drops the logo and theme', (
      tester,
    ) async {
      // A phone on its side: wide enough for the rail, but not tall.
      tester.view.physicalSize = const Size(900, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: provider,
          child: const MaterialApp(home: AdaptiveScaffold()),
        ),
      );

      Finder inRail(Finder finder) =>
          find.descendant(of: find.byType(NavigationRail), matching: finder);
      expect(inRail(find.byIcon(Icons.auto_stories_rounded)), findsNothing);
      expect(find.byTooltip('Switch to Dark'), findsNothing);
      // All five tabs, on screen.
      for (final icon in [
        Icons.library_books,
        Icons.translate_outlined,
        Icons.format_quote_outlined,
        Icons.forum_outlined,
        Icons.calendar_month_outlined,
      ]) {
        expect(inRail(find.byIcon(icon)), findsOneWidget);
        expect(
          tester.getRect(inRail(find.byIcon(icon))).bottom,
          lessThanOrEqualTo(400),
        );
      }
      expect(tester.takeException(), isNull);

      await tester.tap(inRail(find.byIcon(Icons.calendar_month_outlined)));
      await tester.pumpAndSettle();
      expect(find.byType(ActivityHeatmapView), findsOneWidget);
    });

    testWidgets('a tall rail has the logo and the theme button', (
      tester,
    ) async {
      await pumpDesktop(tester);

      expect(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.byIcon(Icons.auto_stories_rounded),
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('Switch to Dark'), findsOneWidget);
    });

    testWidgets('the Lessons options leave study activity to the tab', (
      tester,
    ) async {
      await pumpDesktop(tester);

      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsOneWidget);
      // Only the rail's label.
      expect(find.text('Study activity'), findsOneWidget);
    });
  });

  group('accuracy (#508)', () {
    test('accuracyLevel steps by tens from 60% to 90%', () {
      expect(accuracyLevel(0, 0), 0);
      expect(accuracyLevel(0, 5), 1);
      expect(accuracyLevel(59, 100), 1);
      expect(accuracyLevel(60, 100), 2);
      expect(accuracyLevel(79, 100), 3);
      expect(accuracyLevel(80, 100), 4);
      // Rounded as the Last 30 days ring rounds: 89.6% is 90%.
      expect(accuracyLevel(896, 1000), 5);
      expect(accuracyLevel(10, 10), 5);
      expect(accuracyLevelLabel(1), 'Under 60% right');
      expect(accuracyLevelLabel(3), '70–79% right');
      expect(accuracyLevelLabel(5), '90% or more right');
    });

    test('a day says its share right, of the rated reviews only', () {
      final day = DateTime(2026, 12, 9);
      expect(
        dayCellLabel(day, 77, {
          SrsRating.good: 55,
          SrsRating.easy: 5,
          SrsRating.again: 12,
          SrsRating.hard: 5,
        }, 3),
        '2026-12-09: 77 reviews, 60 right (78%), 3 new',
      );
      // Some reviews counted by an older app, before ratings were.
      expect(
        dayCellLabel(day, 139, {SrsRating.good: 54, SrsRating.again: 15}, 0),
        '2026-12-09: 139 reviews, 54 right of 69 rated (78%)',
      );
      expect(dayCellLabel(day, 12, null, 0), '2026-12-09: 12 reviews');
    });

    final today = DateTime.now();
    DateTime daysAgo(int days) =>
        DateTime(today.year, today.month, today.day - days);

    // What this week's point says, from the days below in this week: which
    // they are depends on today's weekday.
    String thisWeekShare() {
      const rightAndRated = {0: (27, 30), 1: (10, 20), 2: (5, 5), 10: (7, 10)};
      final monday = DateTime(
        today.year,
        today.month,
        today.day - (today.weekday - DateTime.monday),
      );
      var right = 0;
      var rated = 0;
      for (final MapEntry(key: days, value: (r, n)) in rightAndRated.entries) {
        if (daysAgo(days).isBefore(monday)) continue;
        right += r;
        rated += n;
      }
      return '${(right * 100 / rated).round()}% right, of $rated answers';
    }

    // 90%, 50%, 5 of 5 (few answers) and a day without ratings, and 70% in
    // an earlier week, for the accuracy line.
    Future<AppProvider> loadDays(WidgetTester tester) async {
      late AppProvider fresh;
      await tester.runAsync(() async {
        await StorageService.saveDailyReviewCounts({
          daysAgo(0): 30,
          daysAgo(1): 20,
          daysAgo(2): 5,
          daysAgo(3): 12,
          daysAgo(10): 10,
        });
        await StorageService.saveDailyRatingCounts({
          daysAgo(0): {
            SrsRating.good: 25,
            SrsRating.easy: 2,
            SrsRating.again: 3,
          },
          daysAgo(1): {
            SrsRating.good: 10,
            SrsRating.hard: 4,
            SrsRating.again: 6,
          },
          daysAgo(2): {SrsRating.good: 5},
          daysAgo(10): {SrsRating.good: 7, SrsRating.again: 3},
        });
        fresh = AppProvider();
        for (var attempt = 0; attempt < 100 && fresh.isLoading; attempt++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      addTearDown(fresh.dispose);
      return fresh;
    }

    Future<void> pumpView(WidgetTester tester, AppProvider value) =>
        tester.pumpWidget(
          ChangeNotifierProvider<AppProvider>.value(
            value: value,
            child: const MaterialApp(home: ActivityHeatmapView()),
          ),
        );

    // The square a tooltip draws: the innermost Container.
    Container square(WidgetTester tester, String message) =>
        tester.widget<Container>(
          find
              .descendant(
                of: find.byTooltip(message),
                matching: find.byType(Container),
              )
              .last,
        );

    String title(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const ValueKey('heatmap-title'))).data!;

    testWidgets('the switch shades days by the share right', (tester) async {
      useTallView(tester);
      await pumpView(tester, await loadDays(tester));

      final high = '${dayLabel(daysAgo(0))}: 30 reviews, 27 right (90%)';
      final low = '${dayLabel(daysAgo(1))}: 20 reviews, 10 right (50%)';
      final few = '${dayLabel(daysAgo(2))}: 5 reviews, 5 right (100%)';
      final unrated = '${dayLabel(daysAgo(3))}: 12 reviews';
      Color? colorOf(String message) =>
          (square(tester, message).decoration as BoxDecoration).color;

      // Reviews first: the busier day is the darker one.
      expect(title(tester), '77 reviews in the past year');
      expect(find.text('Accuracy by week'), findsOneWidget);
      final busyInReviews = colorOf(high);
      expect(colorOf(low), isNot(busyInReviews));
      expect(colorOf(unrated), isNotNull);

      await tester.tap(find.text('Accuracy'));
      await tester.pump();

      // 49 of 65 rated answers right.
      expect(title(tester), '75% right in the past year, of 65 rated answers');
      expect(colorOf(high), isNot(colorOf(low)));
      expect(colorOf(high), isNot(busyInReviews));
      // The day of 5 answers at 100% has the 90% day's shade, drawn
      // smaller.
      expect(colorOf(few), colorOf(high));
      expect(square(tester, few).constraints?.maxWidth, 8);
      expect(square(tester, high).constraints?.maxWidth, 12);
      // A day without ratings is hollow, not a shade of 0%.
      final hollow = square(tester, unrated).decoration as BoxDecoration;
      expect(hollow.color, isNull);
      expect(hollow.border, isNotNull);
      // The legend's shades match the days'.
      expect(colorOf('90% or more right'), colorOf(high));
      expect(colorOf('Under 60% right'), colorOf(low));
      expect(find.text('Under 10 answers'), findsOneWidget);
      expect(find.text('No ratings'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // The accuracy line, a week each, with a tooltip each. It shows with
      // either shading.
      expect(find.text('Accuracy by week'), findsOneWidget);
      final weekTips = find.descendant(
        of: find.byKey(const ValueKey('accuracy-trend')),
        matching: find.byType(Tooltip),
      );
      expect(weekTips, findsAtLeastNWidgets(2));
      expect(
        find.byTooltip('This week so far: ${thisWeekShare()}'),
        findsOneWidget,
      );

      await tester.tap(find.text('Reviews'));
      await tester.pump();
      expect(colorOf(high), busyInReviews);
      expect(find.text('No ratings'), findsNothing);
      expect(find.text('Accuracy by week'), findsOneWidget);
    });

    testWidgets('no switch until a day has ratings', (tester) async {
      late AppProvider fresh;
      await tester.runAsync(() async {
        await StorageService.saveDailyReviewCounts({daysAgo(0): 8});
        fresh = AppProvider();
        for (var attempt = 0; attempt < 100 && fresh.isLoading; attempt++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      addTearDown(fresh.dispose);
      await pumpView(tester, fresh);

      expect(find.text('8 reviews in the past year'), findsOneWidget);
      expect(find.byKey(const ValueKey('heatmap-mode')), findsNothing);
      // Nor an accuracy line.
      expect(find.text('Accuracy by week'), findsNothing);
    });

    for (final (name, size, textScale) in [
      // Text scale 1.0: at 1.3 the test font, about 2.6 times as wide as a
      // phone's, overflows the Today tile's "reviews" beside it.
      ('a phone', const Size(360, 640), 1.0),
      ('the foldable unfolded', const Size(750, 832), 1.0),
      ('the foldable on its side', const Size(832, 750), 1.0),
      ('a desktop window', const Size(1440, 900), 1.0),
    ]) {
      testWidgets('the switch and legend fit $name', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpView(tester, await loadDays(tester));

        final toggle = find.byKey(const ValueKey('heatmap-mode'));
        // Inside the window, so it can be tapped without scrolling sideways.
        final rect = tester.getRect(toggle);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(size.width));
        expect(tester.takeException(), isNull);
        // The switch's place, read with the title's after scrolling to it:
        // beside the title on a wide window, under it on a phone, and at the
        // content's right edge either way (#510).
        final contentWidth = size.width - 40 < 880 ? size.width - 40 : 880;
        final contentRight = (size.width + contentWidth) / 2;
        Future<void> expectSwitchPlace() async {
          await tester.ensureVisible(toggle);
          final switchRect = tester.getRect(toggle);
          final titleRect = tester.getRect(
            find.byKey(const ValueKey('heatmap-title')),
          );
          expect(switchRect.right, closeTo(contentRight, 0.5));
          if (size.width >= 600) {
            expect(switchRect.center.dy, closeTo(titleRect.center.dy, 0.5));
            expect(switchRect.left, greaterThan(titleRect.right));
          } else {
            expect(switchRect.top, closeTo(titleRect.bottom + 8, 0.5));
          }
        }

        await expectSwitchPlace();
        await tester.tap(find.text('Accuracy'));
        await tester.pump();
        // The longer Accuracy title wraps beside the switch, or above it,
        // rather than pushing it onto another line.
        await expectSwitchPlace();
        expect(tester.takeException(), isNull);
        final legendHigh = find.byKey(const ValueKey('legend-high'));
        expect(tester.widget<Text>(legendHigh).data, '90%+');
        for (final legend in [
          find.text('No ratings'),
          find.text('Under 10 answers'),
          legendHigh,
        ]) {
          await tester.ensureVisible(legend);
          expect(tester.getRect(legend).right, lessThanOrEqualTo(size.width));
        }
        final chart = find.byKey(const ValueKey('accuracy-trend'));
        await tester.ensureVisible(chart);
        expect(tester.getRect(chart).left, greaterThanOrEqualTo(0));
        expect(tester.getRect(chart).right, lessThanOrEqualTo(size.width));
        expect(tester.takeException(), isNull);
        // The legend is one line where there is room, and wraps on a phone.
        final onOneLine =
            tester.getCenter(find.text('No ratings')).dy ==
            tester.getCenter(legendHigh).dy;
        expect(onOneLine, size.width >= 750);
        final heading = tester.renderObject<RenderParagraph>(
          find.byKey(const ValueKey('heatmap-title')),
        );
        expect(heading.didExceedMaxLines, isFalse);
      });
    }
  });
}

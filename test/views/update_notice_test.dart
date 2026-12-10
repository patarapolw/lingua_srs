import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingua_srs/services/update/update_check.dart';

import '../support/app_harness.dart';

/// The update notice (#355): a dot on the Settings gear of the lesson list
/// until Settings has shown the new version, a card at the top of Settings
/// until it is installed, and the switch in About that turns the check off.
void main() {
  setUpAppHarness();

  final now = DateTime.utc(2026, 12, 7, 10);
  const url = 'https://github.com/patarapolw/lingua_srs/releases/tag/v1.0.1';
  const newTooltip = 'Settings: a new version is available';

  /// The saved state of a check that found 1.0.1 an hour ago, so the app
  /// doesn't ask again while the test runs.
  Map<String, Object> checked({String? seen, bool on = true}) => {
    UpdateCheck.prefsKey: jsonEncode(
      UpdateCheckState(
        checkOn: on,
        lastCheckedAt: now.subtract(const Duration(hours: 1)),
        latestVersion: '1.0.1',
        latestUrl: url,
        seenVersion: seen,
      ).toJson(),
    ),
  };

  setUp(() {
    UpdateCheck.debugSupported = true;
    UpdateCheck.debugCurrentVersion = const AppVersion(1, 0, 0);
    UpdateCheck.clockForTesting = () => now;
    // A test that asks GitHub by mistake fails instead.
    UpdateCheck.clientFactoryForTesting = () =>
        MockClient((_) async => throw StateError('GitHub was asked'));
  });

  bool dotShown(WidgetTester tester) => tester
      .widgetList<Badge>(find.byType(Badge))
      .any((badge) => badge.isLabelVisible);

  Future<void> openSettings(WidgetTester tester, String tooltip) async {
    await tester.tap(find.byTooltip(tooltip));
    await tester.pumpAndSettle();
  }

  Future<void> leaveSettings(WidgetTester tester) async {
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
  }

  testWidgets('the gear has a dot until Settings shows the new version', (
    tester,
  ) async {
    final provider = await pumpApp(tester, checked());
    expect(provider.availableUpdate?.version, const AppVersion(1, 0, 1));
    expect(dotShown(tester), isTrue);

    await openSettings(tester, newTooltip);
    expect(find.text('Version 1.0.1 is available'), findsOneWidget);
    expect(find.textContaining('You have 1.0.0.'), findsOneWidget);

    await leaveSettings(tester);
    expect(dotShown(tester), isFalse);
    expect(find.byTooltip('Settings'), findsOneWidget);
    // Kept, so the next start has no dot either.
    expect(UpdateCheck.state.seenVersion, '1.0.1');

    // The card stays until the update is installed.
    await openSettings(tester, 'Settings');
    expect(find.text('Version 1.0.1 is available'), findsOneWidget);
  });

  testWidgets('a version already seen has no dot, but keeps the card', (
    tester,
  ) async {
    await pumpApp(tester, checked(seen: '1.0.1'));
    expect(dotShown(tester), isFalse);

    await openSettings(tester, 'Settings');
    expect(find.text('Version 1.0.1 is available'), findsOneWidget);
  });

  testWidgets('nothing shows once the new version is installed', (
    tester,
  ) async {
    UpdateCheck.debugCurrentVersion = const AppVersion(1, 0, 1);
    await pumpApp(tester, checked());
    expect(dotShown(tester), isFalse);

    await openSettings(tester, 'Settings');
    expect(find.byKey(const ValueKey('update-available')), findsNothing);
    expect(find.text('LinguaSRS 1.0.1'), findsOneWidget);
    // Selectable, to copy into a report.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('app-version')),
        matching: find.byType(EditableText),
      ),
      findsOneWidget,
    );
  });

  testWidgets('turning the check off in About hides the card and the dot', (
    tester,
  ) async {
    await pumpApp(tester, checked());
    await openSettings(tester, newTooltip);

    final toggle = find.byKey(const ValueKey('update-check-switch'));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(UpdateCheck.state.checkOn, isFalse);
    expect(find.byKey(const ValueKey('update-available')), findsNothing);

    await leaveSettings(tester);
    expect(dotShown(tester), isFalse);
  });

  testWidgets('turning it back on asks GitHub at once', (tester) async {
    final requests = <http.Request>[];
    UpdateCheck.clientFactoryForTesting = () => MockClient((request) async {
      requests.add(request);
      return http.Response(
        jsonEncode({'tag_name': 'v1.0.2', 'html_url': url}),
        200,
      );
    });
    final provider = await pumpApp(tester, checked(on: false));
    expect(requests, isEmpty);

    await tester.runAsync(() => provider.setUpdateCheckOn(true));
    await tester.pumpAndSettle();
    expect(requests, hasLength(1));
    expect(provider.availableUpdate?.version, const AppVersion(1, 0, 2));
    expect(dotShown(tester), isTrue);
  });

  testWidgets('a build without the check has no switch', (tester) async {
    UpdateCheck.debugSupported = false;
    await pumpApp(tester, checked());
    expect(dotShown(tester), isFalse);

    await openSettings(tester, 'Settings');
    expect(find.text('About'), findsOneWidget);
    expect(find.byKey(const ValueKey('update-check-switch')), findsNothing);
  });
}

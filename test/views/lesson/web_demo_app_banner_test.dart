import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/web_demo.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/app_harness.dart';

void main() {
  setUpAppHarness();
  tearDown(() => WebDemo.debugEnabled = null);

  final card = find.byKey(const ValueKey('web-demo-app-link'));

  /// Records what url_launcher is asked to open.
  List<MethodCall> recordLaunches() {
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    return calls;
  }

  testWidgets('the apps have no card about the app', (tester) async {
    await pumpApp(tester);
    expect(card, findsNothing);
  });

  testWidgets('the demo links to the app on GitHub Releases', (tester) async {
    WebDemo.debugEnabled = true;
    final launches = recordLaunches();
    await pumpApp(tester, WebDemo.allSamplesAdded);

    expect(card, findsOneWidget);
    // Both releases, Android and Windows (#483), on one card.
    expect(
      find.descendant(
        of: card,
        matching: find.text('Get the app for Android or Windows'),
      ),
      findsOneWidget,
    );
    // Short: the label names the platforms, the release page the files.
    expect(
      find.descendant(
        of: card,
        matching: find.text('AI chats with your own DeepSeek key.'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.byIcon(Icons.download)),
      findsOneWidget,
    );
    await tester.tap(find.text(WebDemo.appLinkLabel));
    await tester.pumpAndSettle();

    expect(launches, hasLength(1));
    final arguments = launches.single.arguments as Map<Object?, Object?>;
    expect(
      arguments['url'],
      'https://github.com/patarapolw/lingua_srs/releases/latest',
    );
    expect(arguments['useWebView'], isFalse);
    // Tapping it does not close it.
    expect(card, findsOneWidget);
  });

  testWidgets('closing the card keeps it closed', (tester) async {
    WebDemo.debugEnabled = true;
    final launches = recordLaunches();
    await pumpApp(tester, WebDemo.allSamplesAdded);

    await tester.tap(
      find.descendant(of: card, matching: find.byTooltip('Close')),
    );
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    expect(launches, isEmpty);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('web_demo_app_link_closed'), isTrue);
    // Not a `lingua_srs_` setting, which a backup would copy.
    expect(await WebDemo.showAppLink(), isFalse);

    await pumpApp(tester, {
      ...WebDemo.allSamplesAdded,
      'web_demo_app_link_closed': true,
    });
    expect(card, findsNothing);
  });

  testWidgets('the card fits a phone with large text', (tester) async {
    WebDemo.debugEnabled = true;
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(tester, WebDemo.allSamplesAdded);

    expect(tester.takeException(), isNull);
    expect(card, findsOneWidget);
    for (final text in [WebDemo.appLinkLabel, WebDemo.appLinkDetail]) {
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: card, matching: find.text(text)),
      );
      expect(paragraph.didExceedMaxLines, isFalse, reason: text);
    }
    // The IconButton's own box: its tap target, padded to 48 on a phone.
    final close = tester.getRect(
      find.descendant(of: card, matching: find.byType(IconButton)),
    );
    expect(close.right, lessThanOrEqualTo(360));
    expect(close.width, greaterThanOrEqualTo(48));
    // The review queue is still on screen below it.
    expect(
      tester.getTopLeft(find.text('Daily Review Queue')).dy,
      lessThan(640),
    );
  });
}

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/views/ai/ai_settings_dialog.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';

void main() {
  setUpAppHarness();

  for (final size in const [
    Size(360, 640),
    Size(750, 832),
    Size(832, 750),
    Size(1440, 900),
  ]) {
    testWidgets('links to where to get a DeepSeek API key at '
        '${size.width.toInt()} × ${size.height.toInt()}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const channel = MethodChannel('plugins.flutter.io/url_launcher');
      final launches = <MethodCall>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        launches.add(call);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await pumpApp(tester);
      AiSettingsDialog.show(
        tester.element(find.byType(Scaffold).first),
        language: 'ja',
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      // On screen without scrolling, above the key field.
      final intro = find.textContaining('Add your DeepSeek API key to ask');
      expect(intro.hitTestable(), findsOneWidget);
      expect(
        tester.getBottomLeft(intro).dy,
        lessThan(
          tester
              .getTopLeft(find.widgetWithText(TextField, 'DeepSeek API key'))
              .dy,
        ),
      );
      await tester.tapOnText(
        find.textRange.ofSubstring('DeepSeek API key', descendentOf: intro),
      );
      await tester.pumpAndSettle();

      final launch = launches.singleWhere((call) => call.method == 'launch');
      expect(
        (launch.arguments as Map)['url'],
        'https://platform.deepseek.com/',
      );
      // The dialog stays open to paste the key in.
      expect(find.byType(AiSettingsDialog), findsOneWidget);
    });
  }
}

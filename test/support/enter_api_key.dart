import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/views/ai/ai_settings_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Saves [key] in the AI settings that *Enter new API key* or a snack bar's
/// *AI settings* opened.
Future<void> enterApiKey(WidgetTester tester, String key) async {
  final dialog = find.byType(AiSettingsDialog);
  expect(dialog, findsOneWidget);
  await tester.enterText(
    find.descendant(
      of: dialog,
      matching: find.widgetWithText(TextField, 'DeepSeek API key'),
    ),
    key,
  );
  await tester.tap(
    find.descendant(
      of: dialog,
      matching: find.widgetWithText(FilledButton, 'Save'),
    ),
  );
  for (var i = 0; i < 100 && dialog.evaluate().isNotEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(dialog, findsNothing);
}

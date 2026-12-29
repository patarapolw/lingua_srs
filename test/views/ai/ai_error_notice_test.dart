import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/ai/deepseek_service.dart';
import 'package:lingua_srs/views/ai/ai_error_notice.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';
import '../../support/enter_api_key.dart';

void main() {
  setUpAppHarness();

  const rejected = DeepSeekException.rejectedKey();
  final enter = find.text(EnterApiKeyButton.label);

  /// The provider with a key that DeepSeek rejected.
  Future<AppProvider> rejectedProvider(WidgetTester tester) async {
    final provider = await loadedProvider(tester);
    await tester.runAsync(() => provider.setDeepSeekApiKey('bad'));
    provider.noteAiError(rejected);
    return provider;
  }

  testWidgets('any other error has Retry, and no way to the key', (
    tester,
  ) async {
    var retries = 0;
    await pumpWith(
      tester,
      await loadedProvider(tester),
      AiErrorNotice(
        prefix: 'Failed: ',
        error: const DeepSeekException('busy', statusCode: 503),
        onRetry: () => retries++,
      ),
    );
    expect(find.text('Failed: busy'), findsOneWidget);
    expect(enter, findsNothing);
    await tester.tap(find.text('Retry'));
    expect(retries, 1);
  });

  testWidgets('a rejected key has Enter new API key, then Retry once one is '
      'saved', (tester) async {
    final provider = await rejectedProvider(tester);
    var retries = 0;
    await pumpWith(
      tester,
      provider,
      AiErrorNotice(error: rejected, onRetry: () => retries++),
    );
    expect(find.textContaining('rejected your API key'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);

    await tester.tap(enter);
    await tester.pumpAndSettle();
    await enterApiKey(tester, 'good');
    expect(provider.deepSeekApiKey, 'good');
    expect(enter, findsNothing);
    expect(find.textContaining('rejected your API key'), findsNothing);
    await tester.tap(find.text('Retry'));
    expect(retries, 1);
  });

  testWidgets('with no Retry of its own, it is gone once a key is saved', (
    tester,
  ) async {
    await pumpWith(
      tester,
      await rejectedProvider(tester),
      const AiErrorNotice(error: rejected),
    );
    await tester.tap(enter);
    await tester.pumpAndSettle();
    await enterApiKey(tester, 'good');
    expect(
      find.descendant(
        of: find.byType(AiErrorNotice),
        matching: find.byType(Text),
      ),
      findsNothing,
    );
  });

  for (final size in const [
    Size(360, 640),
    Size(750, 832),
    Size(832, 750),
    Size(1440, 900),
  ]) {
    testWidgets('the snack bar for a rejected key opens the AI settings, at '
        '${size.width.toInt()} × ${size.height.toInt()}', (tester) async {
      await pumpWith(
        tester,
        await rejectedProvider(tester),
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                aiErrorSnackBar(context, 'Could not get a hint: ', rejected),
              ),
              child: const Text('fail'),
            ),
          ),
        ),
      );
      // After pumpWith, which sets a size of its own.
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      await tester.tap(find.text('fail'));
      await tester.pumpAndSettle();
      final text = find.textContaining('Could not get a hint');
      expect(
        tester.renderObject<RenderParagraph>(text).didExceedMaxLines,
        isFalse,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('AI settings'));
      await tester.pumpAndSettle();
      await enterApiKey(tester, 'good');
    });
  }
}

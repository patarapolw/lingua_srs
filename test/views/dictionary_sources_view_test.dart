import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_store.dart';
import 'package:lingua_srs/languages/korean/krdict/krdict_store.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_store.dart';
import 'package:lingua_srs/views/dictionary_sources_view.dart';
import 'package:lingua_srs/views/settings_view.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';

/// The credits the dictionaries' licences ask for, on a page opened from
/// About in Settings.
void main() {
  setUpAppHarness();

  /// What each credit has to say, and the licence it links to.
  const credits = {
    'jmdict-credit': (
      texts: ['JMdict', 'Electronic Dictionary Research', 'CC BY-SA 4.0'],
      url: JmdictStore.licenceUrl,
    ),
    'tatoeba-credit': (
      texts: ['Tatoeba Project', 'CC BY 2.0 FR'],
      url: JmdictStore.examplesLicenceUrl,
    ),
    'krdict-credit': (
      texts: [
        'Korean Basic Dictionary',
        'National Institute of Korean Language',
        'CC BY-SA 2.0 KR',
      ],
      url: KrdictStore.licenceUrl,
    ),
    'wiktionary-credit': (
      texts: [
        'Words of Mandarin, Cantonese, Spanish, French, German, Italian, '
            'Portuguese, Russian and Vietnamese',
        'contributors of English Wiktionary, extracted by Kaikki',
        'CC BY-SA 4.0',
      ],
      url: WiktionaryStore.licenceUrl,
    ),
  };

  for (final (name, size) in const [
    ('phone', Size(360, 640)),
    ('foldable', Size(750, 832)),
    ('foldable on its side', Size(832, 750)),
    ('desktop', Size(1440, 900)),
  ]) {
    testWidgets('About opens the credits, each with its licence, on a $name', (
      tester,
    ) async {
      final urls = <String>[];
      const channel = MethodChannel('plugins.flutter.io/url_launcher');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'launch') {
          urls.add((call.arguments as Map)['url'] as String);
        }
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final provider = await loadedProvider(tester);
      await pumpWith(tester, provider, const SettingsView());
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpAndSettle();

      final row = find.byKey(const ValueKey('dictionary-sources'));
      await tester.scrollUntilVisible(
        row,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      // The names are in Settings too, and the credits only on their page.
      for (final name in DictionarySourcesView.names.split(', ')) {
        expect(
          find.descendant(of: row, matching: find.textContaining(name)),
          findsOneWidget,
        );
      }
      expect(find.byKey(const ValueKey('jmdict-credit')), findsNothing);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.byType(DictionarySourcesView), findsOneWidget);

      for (final MapEntry(:key, :value) in credits.entries) {
        final credit = find.byKey(ValueKey(key));
        await tester.ensureVisible(credit);
        await tester.pumpAndSettle();
        for (final text in value.texts) {
          expect(
            find.descendant(of: credit, matching: find.textContaining(text)),
            findsWidgets,
          );
        }
        expect(tester.getSize(credit).width, lessThanOrEqualTo(720));
        await tester.tap(credit);
        await tester.pumpAndSettle();
      }
      expect(urls, [for (final credit in credits.values) credit.url]);
      expect(tester.takeException(), isNull);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(row, findsOneWidget);
    });
  }
}

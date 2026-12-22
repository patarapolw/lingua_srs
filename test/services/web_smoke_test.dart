// Runs in a browser: `flutter test --platform chrome test/services/web_smoke_test.dart`.
// The VM run of `flutter test` skips it. It catches code that only fails on
// the web, such as `Platform` checks, which throw there (#277).
@TestOn('browser')
library;

import 'package:flutter_secure_storage_web/flutter_secure_storage_web.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/storage/library_store.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:lingua_srs/services/web_demo.dart';
import 'package:lingua_srs/views/settings_view.dart';
import 'package:lingua_srs/views/yaml_import_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  // `flutter test --platform chrome` registers no web plugins, unlike the
  // web build, so calls to flutter_secure_storage, which keeps the DeepSeek
  // key (#443), would never be answered and the provider never loads.
  setUpAll(() => FlutterSecureStorageWeb.registerWith(webPluginRegistrar));

  // Each test opens the library's database again.
  tearDown(LibraryStore.closeForTesting);

  Future<AppProvider> loadedProvider(WidgetTester tester) async {
    // Browser tests serve no assets, so the sample lessons are left out;
    // test/services/web_demo_test.dart covers them.
    SharedPreferences.setMockInitialValues(WebDemo.allSamplesAdded);
    // Made in the real zone: the library's database (#486) pauses between
    // records with timers, which the fake zone of testWidgets doesn't run.
    final provider = (await tester.runAsync(() async => AppProvider()))!;
    for (var i = 0; i < 200 && provider.isLoading; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(provider.isLoading, isFalse, reason: 'provider never loaded');
    return provider;
  }

  Future<void> show(WidgetTester tester, AppProvider provider, Widget page) =>
      tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: provider,
          child: MaterialApp(home: page),
        ),
      );

  testWidgets('the app loads as the demo', (tester) async {
    expect(WebDemo.enabled, isTrue);
    final provider = await loadedProvider(tester);
    // AI features are on, with the learner's own key (#443).
    expect(provider.showAi, isTrue);
    expect(provider.syncPairing, isNull);
  });

  test('the DeepSeek key is kept in the browser (#443)', () async {
    // flutter_secure_storage's web storage: encrypted with WebCrypto, in
    // the browser's local storage.
    await StorageService.saveDeepSeekApiKey('sk-web-test');
    addTearDown(() => StorageService.saveDeepSeekApiKey(''));
    expect(await StorageService.loadDeepSeekApiKey(), 'sk-web-test');
    await StorageService.saveDeepSeekApiKey('');
    expect(await StorageService.loadDeepSeekApiKey(), isEmpty);
  });

  testWidgets('Add Lessons opens', (tester) async {
    final provider = await loadedProvider(tester);
    await show(tester, provider, const YamlImportView());
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Files'), findsOneWidget);
  });

  testWidgets('Settings opens', (tester) async {
    final provider = await loadedProvider(tester);
    await show(tester, provider, const SettingsView());
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Web version'), findsOneWidget);
  });
}

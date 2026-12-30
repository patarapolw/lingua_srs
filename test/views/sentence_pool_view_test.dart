import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/services/audio/tts_voice.dart';
import 'package:lingua_srs/views/sentence_pool_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/library_files.dart';
import '../support/secret_storage_mock.dart';

/// Touches no audio plugin.
class _SilentAudioService extends ChangeNotifier implements AudioService {
  @override
  TtsVoiceUsed? get lastVoice => null;
  @override
  bool get isPlaying => false;
  @override
  String? get currentlyPlayingKey => null;
  @override
  bool get usesOfflineTts => true;
  @override
  Future<void> stop() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

/// Counts how often the sentences of the language shown are worked out.
class _CountingProvider extends AppProvider {
  int activeSentenceReads = 0;

  @override
  List<Sentence> get activeSentences {
    activeSentenceReads++;
    return super.activeSentences;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(setUpSecretStorage);
  keepLibraryInPreferences();

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory storageDirectory;

  setUp(() {
    storageDirectory = Directory.systemTemp.createTempSync(
      'lingua_srs_sentence_pool_view_test_',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
          if (call.method == 'getApplicationSupportDirectory') {
            return storageDirectory.path;
          }
          throw MissingPluginException('Unexpected method: ${call.method}');
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    if (storageDirectory.existsSync()) {
      await storageDirectory.delete(recursive: true);
    }
  });

  /// Shows the pool with [sentences] in it, for [provider].
  Future<void> showPool(
    WidgetTester tester,
    AppProvider provider,
    List<Sentence> sentences,
  ) async {
    SharedPreferences.setMockInitialValues({
      'lingua_srs_windows_legacy_migration_complete': true,
    });
    for (var i = 0; i < 100 && provider.isLoading; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    for (final sentence in sentences) {
      await tester.runAsync(() => provider.addSentenceToPool(sentence));
    }
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppProvider>.value(value: provider),
          ChangeNotifierProvider<AudioService>(
            create: (_) => _SilentAudioService(),
          ),
        ],
        child: const MaterialApp(home: SentencePoolView()),
      ),
    );
    await tester.pump();
  }

  testWidgets('reads the sentences shown once per build', (tester) async {
    final provider = _CountingProvider();
    addTearDown(provider.dispose);
    await showPool(tester, provider, [
      for (final text in ['りんごを食べます', 'なしを食べます'])
        Sentence(targetText: text, translationText: text),
    ]);
    expect(find.text('2 sentences'), findsOneWidget);

    provider.activeSentenceReads = 0;
    provider.notifyListeners();
    await tester.pump();

    expect(provider.activeSentenceReads, 1);
  });

  testWidgets('a tap on a sentence\'s notes opens it, as on the card', (
    tester,
  ) async {
    final provider = AppProvider();
    addTearDown(provider.dispose);
    await showPool(tester, provider, [
      Sentence(
        targetText: 'はしを渡ります',
        translationText: 'I cross the bridge',
        notes: 'Suggested by AI',
      ),
    ]);

    await tester.tap(find.text('Suggested by AI'));
    await tester.pumpAndSettle();
    expect(find.text('Edit Sentence'), findsOneWidget);
  });

  testWidgets('a search without accents finds words with them', (tester) async {
    final provider = AppProvider();
    addTearDown(provider.dispose);
    await showPool(tester, provider, [
      Sentence(targetText: "L'école est fermée", translationText: 'closed'),
      Sentence(targetText: 'Il fait beau', translationText: 'nice weather'),
    ]);

    await tester.enterText(find.byType(TextField).first, 'Ecole');
    await tester.pumpAndSettle();

    expect(find.textContaining('fermée', findRichText: true), findsOneWidget);
    expect(find.textContaining('beau', findRichText: true), findsNothing);
  });
}

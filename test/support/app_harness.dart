import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/services/audio/tts_voice.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/storage/backup_schedule.dart';
import 'package:lingua_srs/services/update/update_check.dart';
import 'package:lingua_srs/main.dart';
import 'package:lingua_srs/models/vocab_merge_record.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/views/vocab/vocab_merge_dialogs.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

export 'lesson_yaml.dart';
import 'lesson_yaml.dart';
import 'library_files.dart';
import 'secret_storage_mock.dart';

/// The setup and helpers widget tests of the whole app share.

/// A study screen must not touch real audio plugins.
class FakeAudioService extends ChangeNotifier implements AudioService {
  @override
  TtsVoiceUsed? get lastVoice => null;
  @override
  bool get isPlaying => false;
  @override
  String? get currentlyPlayingKey => null;
  @override
  bool get usesOfflineTts => true;
  @override
  void prefetchAudios(List<String?> urls) {}
  @override
  String getTtsUrl(String text, {String? language}) => '';
  @override
  Future<void> stop() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

/// A lesson of [language] (Japanese unless the test is about another one,
/// see AGENTS.md) named [title], with one word under [pos]: [word], read
/// [reading] when given, meaning [meaning] in English.
String vocabYaml(
  String title,
  String pos,
  String word,
  String meaning, {
  String language = 'ja',
  String reading = '',
}) => lessonOfWords(title, language, {
  pos: [(word, reading, meaning)],
});

http.Response aiOk(Object content) => http.Response(
  jsonEncode({
    'choices': [
      {
        'message': {'content': jsonEncode(content)},
      },
    ],
  }),
  200,
);

/// Registers the setup every test of the file needs: the secret storage
/// mock, and per test a temporary storage directory and the app_links
/// channel.
void setUpAppHarness() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(setUpSecretStorage);
  // The backup state is read once and kept; each test starts without it.
  setUp(BackupSchedule.resetForTesting);
  // Each test starts with no update state, as on no released platform
  // (test/flutter_test_config.dart), whatever the machine.
  setUp(() {
    UpdateCheck.resetForTesting();
    UpdateCheck.debugPlatform = null;
  });
  keepLibraryInPreferences();
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  const appLinksChannel = MethodChannel('com.llfbandit.app_links/events');
  late Directory storageDirectory;

  setUp(() {
    storageDirectory = Directory.systemTemp.createTempSync(
      'lingua_srs_widget_test_',
    );
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(pathProviderChannel, (call) async {
      if (call.method == 'getApplicationSupportDirectory') {
        return storageDirectory.path;
      }
      throw MissingPluginException('Unexpected method: ${call.method}');
    });
    messenger.setMockMethodCallHandler(appLinksChannel, (call) async => null);
  });

  tearDown(() async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(pathProviderChannel, null);
    messenger.setMockMethodCallHandler(appLinksChannel, null);
    if (storageDirectory.existsSync()) {
      await storageDirectory.delete(recursive: true);
    }
  });
}

/// Pumps the app and waits until the provider has really finished loading.
Future<AppProvider> pumpApp(
  WidgetTester tester, [
  Map<String, Object> prefs = const {},
]) async {
  SharedPreferences.setMockInitialValues({
    'lingua_srs_windows_legacy_migration_complete': true,
    ...prefs,
  });
  final provider = AppProvider();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppProvider>(create: (_) => provider),
        // main.dart provides the real one; the edit dialogs preview audio.
        ChangeNotifierProvider<AudioService>(create: (_) => FakeAudioService()),
      ],
      child: const LinguaSrsApp(),
    ),
  );
  // File I/O completes on the real event loop; init() also waits on a fake
  // Future.delayed(Duration.zero), so both clocks have to advance.
  for (var i = 0; i < 100 && provider.isLoading; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(
    provider.isLoading,
    isFalse,
    reason: 'provider never finished loading',
  );
  await tester.pumpAndSettle();
  return provider;
}

/// Like pumpApp's loading loop, but without mounting the app.
Future<AppProvider> loadedProvider(
  WidgetTester tester, [
  Map<String, Object> prefs = const {},
]) async {
  SharedPreferences.setMockInitialValues({
    'lingua_srs_windows_legacy_migration_complete': true,
    ...prefs,
  });
  final provider = AppProvider();
  addTearDown(provider.dispose);
  for (var i = 0; i < 100 && provider.isLoading; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(
    provider.isLoading,
    isFalse,
    reason: 'provider never finished loading',
  );
  return provider;
}

Future<Lesson> seed(
  WidgetTester tester,
  AppProvider p,
  String title,
  String pos,
  String word,
  String meaning, {
  String language = 'ja',
  String reading = '',
}) async => (await tester.runAsync(
  () => p.importYaml(
    vocabYaml(title, pos, word, meaning, language: language, reading: reading),
  ),
))!;

VocabItem only(Lesson l) => l.vocabularies.single;

/// Mounts [home] with the provider, without the full app.
Future<void> pumpWith(
  WidgetTester tester,
  AppProvider provider,
  Widget home,
) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppProvider>.value(value: provider),
        ChangeNotifierProvider<AudioService>(create: (_) => FakeAudioService()),
      ],
      child: MaterialApp(home: home),
    ),
  );
  await tester.pump();
  await tester.pump();
}

/// A button that runs [onOpen] with a BuildContext.
Widget opener(Future<void> Function(BuildContext) onOpen) => Scaffold(
  body: Builder(
    builder: (context) =>
        TextButton(onPressed: () => onOpen(context), child: const Text('open')),
  ),
);

Future<void> waitFor(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
  }
  expect(done(), isTrue, reason: 'condition never became true');
}

/// One word, with every lesson that uses it, for the merge and duplicate
/// views: [word], read [reading], meaning [meaning], a word of [language]
/// (Japanese by default), whose rules tell its other forms (#517).
VocabGroup vg(
  String id,
  String word,
  String meaning, {
  String reading = '',
  int reviews = 0,
  String language = 'ja',
}) => VocabGroup(
  id: id,
  entry: VocabItem(
    id: id,
    targetWord: word,
    reading: reading,
    translation: meaning,
    pos: 'adjectives',
  ),
  reviews: reviews,
  language: language,
)..lessonTitles.add('L');

Future<void> openDialog(
  WidgetTester tester,
  Widget Function() dialog,
  void Function(Object?) onResult,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => onResult(
            await showDialog<Object>(
              context: context,
              builder: (_) => dialog(),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

/// Waits for Find duplicates to finish looking, in the background.
Future<void> waitForDuplicates(WidgetTester tester) async {
  final spinner = find.descendant(
    of: find.byType(DuplicateMergesDialog),
    matching: find.byType(CircularProgressIndicator),
  );
  for (var i = 0; i < 100 && spinner.evaluate().isNotEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  expect(spinner, findsNothing, reason: 'duplicates never came');
  await tester.pumpAndSettle();
}

Future<void> openSuggestMerges(WidgetTester tester) async {
  await tester.tap(find.byTooltip('More options'));
  await tester.pumpAndSettle();
  // The menu item is named like the dialog it opens.
  expect(find.text('Suggest merges'), findsNothing);
  await tester.tap(find.text('Find duplicates'));
  await tester.pump();
  expect(find.byType(DuplicateMergesDialog), findsOneWidget);
  await waitForDuplicates(tester);
}

/// Opens the ⋮ menu of Find duplicates: Undo last merge, and AI.
Future<void> openMoreMergeOptions(WidgetTester tester) async {
  await tester.tap(find.byTooltip('More merge options'));
  await tester.pumpAndSettle();
}

ListTile suggestMergesTile(WidgetTester tester, String title) =>
    tester.widget<ListTile>(find.widgetWithText(ListTile, title));

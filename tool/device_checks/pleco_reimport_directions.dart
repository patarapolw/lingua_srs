// Checks which card directions importing a Pleco export again changes on the
// real library, with sync off: a word the app had keeps the directions the
// person set (no card turned on, and a card turned off only while it is new
// and the word keeps another on), and a word new to the app comes in with
// exactly one direction.
//
// It writes the app's real data, so back it up first and restore it after,
// with windows_data.sh (AGENTS.md, "Automated device checks"):
//
//   tool/device_checks/windows_data.sh backup
//   flutter drive --profile -d windows \
//     --driver=tool/device_checks/driver.dart \
//     --target=tool/device_checks/pleco_reimport_directions.dart \
//     --dart-define=PLECO_XML=C:/path/to/flash-2612031019.xml
//   tool/device_checks/windows_data.sh restore
//
// The counts are printed on a PLECO_DIRECTIONS line and written to
// build/integration_response_data.json; no word is named. Each word of the
// export is counted by its directions before and after, as `zhEn+enZh`,
// `zhEn`, `enZh` or `none`. The check fails if a word the app had gets a
// card turned on, loses its last card, or loses a card that was not new,
// or if a new word has other than one direction.
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lingua_srs/main.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/services/storage/coalescing_preferences_store.dart';
import 'package:lingua_srs/services/sync/sync_engine.dart';
import 'package:lingua_srs/views/yaml_import_view.dart';
import 'package:provider/provider.dart';

/// The app's provider with sync turned off.
class _NoSyncProvider extends AppProvider {
  @override
  Future<SyncResult?> syncNow() async => null;
}

/// The path of the Pleco export to import: `--dart-define=PLECO_XML=…`.
const _xmlPath = String.fromEnvironment('PLECO_XML');

/// A word's directions: which cards are on, and whether its
/// native-to-target card is new.
typedef _Cards = ({bool forward, bool cloze, bool clozeNew});

_Cards _cards(VocabItem word) => (
  forward: word.cardTargetToNative.isEnabled,
  cloze: word.cardNativeToTarget.isEnabled,
  clozeNew: word.cardNativeToTarget.status == SrsStatus.isNew,
);

String _name(_Cards cards) => switch ((cards.forward, cards.cloze)) {
  (true, true) => 'zhEn+enZh',
  (true, false) => 'zhEn',
  (false, true) => 'enZh',
  (false, false) => 'none',
};

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Pleco re-import keeps the directions set', (tester) async {
    expect(_xmlPath, isNotEmpty, reason: 'give --dart-define=PLECO_XML=');
    CoalescingPreferencesStore.install();
    final provider = _NoSyncProvider();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppProvider>.value(value: provider),
          ChangeNotifierProvider(create: (_) => AudioService()),
        ],
        child: const LinguaSrsApp(),
      ),
    );
    for (var i = 0; i < 600 && provider.isLoading; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(provider.isLoading, isFalse, reason: 'library never loaded');

    final file = File(_xmlPath);
    final source = PickedMarkdownSource(
      name: file.uri.pathSegments.last,
      sourceKey: file.uri.toString(),
      bytes: await file.readAsBytes(),
    );
    // As a later export: every lesson offered, none skipped as unchanged.
    final read = parsePickedMarkdownSources([source], const {});
    expect(read.errors, isEmpty);
    final exported = {...exportedWordIds(read.imports)};

    Map<String, _Cards> snapshot() => {
      for (final lesson in provider.lessons)
        for (final word in lesson.vocabularies)
          if (exported.contains(word.id)) word.id: _cards(word),
    };
    final before = snapshot();

    var done = false;
    final running = provider
        .importLessonFiles(
          [for (final file in read.imports) file.preview],
          reviews: [for (final file in read.imports) ...file.reviews],
          exported: exported,
        )
        .then((_) => done = true);
    while (!done) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await running;
    await tester.pumpAndSettle();
    final after = snapshot();

    final changes = <String, int>{};
    final newWords = <String, int>{};
    final broken = <String, int>{};
    void count(Map<String, int> counts, String key) =>
        counts[key] = (counts[key] ?? 0) + 1;
    for (final MapEntry(key: id, value: now) in after.entries) {
      final was = before[id];
      if (was == null) {
        count(newWords, _name(now));
        if (now.forward == now.cloze) count(broken, 'new word not one way');
        continue;
      }
      count(changes, '${_name(was)} -> ${_name(now)}');
      if ((now.forward && !was.forward) || (now.cloze && !was.cloze)) {
        count(broken, 'card turned on');
      }
      if (was.forward && !now.forward) count(broken, 'zhEn turned off');
      if (was.cloze && !now.cloze && !was.clozeNew) {
        count(broken, 'reviewed enZh turned off');
      }
      if ((was.forward || was.cloze) && !now.forward && !now.cloze) {
        count(broken, 'last card turned off');
      }
    }

    final report = {
      'lessonsRead': read.imports.length,
      'exportedWords': exported.length,
      'wordsBefore': before.length,
      'changes': changes,
      'newWords': newWords,
      'broken': broken,
    };
    binding.reportData = report;
    debugPrint('PLECO_DIRECTIONS $report');
    expect(broken, isEmpty);
  });
}

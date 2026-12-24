import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_platform.dart'
    as platform;
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_store.dart';

import '../../../support/jmdict_sample.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> download(JmdictStore store, {bool cancel = false}) async {
    await store.download(
      await store.latest(),
      onProgress: (_) {},
      cancelled: () => cancel,
    );
  }

  test('keeps a download, and reads its words from it', () async {
    final store = MemoryJmdictStore();
    expect(await store.load(), isNull);
    await download(store);
    final index = (await store.load())!;
    final found = await store.entries(index.matching({'food'}));
    expect([for (final entry in found) entry.id], [1002, 1003, 1005]);
  });

  test('a damaged, cancelled or failed one leaves the one kept', () async {
    final kept = jmdictSampleFile();
    final damaged = MemoryJmdictStore(kept: kept, sha: 'other');
    await expectLater(download(damaged), throwsFormatException);
    expect(damaged.kept, same(kept));

    final cancelled = MemoryJmdictStore(kept: kept);
    await download(cancelled, cancel: true);
    expect(cancelled.kept, same(kept));

    final offline = MemoryJmdictStore(kept: kept, offline: true);
    await expectLater(offline.latest(), throwsException);
    expect(offline.kept, same(kept));
  });

  test('is a file in the support folder, which a restart finds', () async {
    final folder = Directory.systemTemp.createTempSync('jmdict_test_');
    addTearDown(() => folder.deleteSync(recursive: true));
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => folder.path);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await platform.writeDictionary(JmdictStore.fileName, jmdictSampleFile());
    final names = [
      for (final file in folder.listSync(recursive: true).whereType<File>())
        file.uri.pathSegments.last,
    ];
    expect(names, [JmdictStore.fileName]);
    final index = await JmdictStore().load();
    expect(index!.header.entries, 6);
    await JmdictStore().remove();
    expect(await JmdictStore().load(), isNull);
  });
}

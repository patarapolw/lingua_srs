import 'package:flutter_test/flutter_test.dart';

import '../../../support/krdict_sample.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('keeps a download, and reads its words from it', () async {
    final store = MemoryKrdictStore();
    expect(await store.load(), isNull);
    await store.download(
      await store.latest(),
      onProgress: (_) {},
      cancelled: () => false,
    );
    expect(store.kept, isNotNull);
    final index = (await store.load())!;
    expect(index.entries, krdictSample.$2.length);
    final found = await store.entries(index.matching({'meaning:식생활'}));
    expect([for (final entry in found) entry.word], ['음식', '갈비탕']);
    expect(found.first.senses.single.glosses, ['food', 'dish']);
  });

  test('offline, nothing is downloaded or kept', () async {
    final store = MemoryKrdictStore(offline: true);
    await expectLater(store.latest(), throwsException);
    expect(store.kept, isNull);
  });
}

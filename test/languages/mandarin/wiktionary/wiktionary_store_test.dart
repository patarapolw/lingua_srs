import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_index.dart';

import '../../../support/wiktionary_sample.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('keeps a download, and reads its words back whole', () async {
    final store = MemoryWiktionaryStore();
    expect(await store.load(), isNull);
    await store.download(
      await store.latest(),
      onProgress: (_) {},
      cancelled: () => false,
    );
    final index = (await store.load())!;
    expect(index.date, '2026-10-30');
    expect(index.entries, wiktionarySample.$2.length);
    final read = await store.entries([0, 1, 2]);
    for (final (place, entry) in read.indexed) {
      final made = wiktionarySample.$2[place];
      expect(entry.word, made.word);
      expect(entry.simplified, made.simplified);
      expect(entry.reading, made.reading);
      expect(entry.otherReading, made.otherReading);
      expect(entry.rank, made.rank);
      expect(entry.senses, hasLength(made.senses.length));
      for (final (at, sense) in entry.senses.indexed) {
        expect(sense.tags, made.senses[at].tags);
        expect(sense.gloss, made.senses[at].gloss);
        expect(sense.context, made.senses[at].context);
        expect(
          [
            for (final e in sense.examples)
              [e.text, e.simplified, e.reading, e.english],
          ],
          [
            for (final e in made.senses[at].examples)
              [e.text, e.simplified, e.reading, e.english],
          ],
        );
      }
    }
  });

  test('finds words by tag, those with a level first', () async {
    final store = MemoryWiktionaryStore(kept: wiktionarySampleFile());
    final index = (await store.load())!;
    final fruits = await store.entries(index.matching({'subject:Fruits'}));
    expect(fruits, hasLength(21));
    expect(fruits.first.word, '蘋果');
    // The meaning with the tag, not the word's first.
    final spam = await store.entries(index.matching({'usage:Internet'}));
    expect(spam.single.word, '垃圾');
    expect(
      WiktionaryIndex.senseOf(spam.single, {
        'usage:Internet',
      }, index.tags)!.gloss,
      'junk messages; spam',
    );
  });

  test('a file cut short, or of another format, can\'t be read', () {
    expect(WiktionaryIndexBuilder().build, throwsFormatException);
    expect(
      () => WiktionaryIndexBuilder().add('{"format":99}'),
      throwsFormatException,
    );
  });
}

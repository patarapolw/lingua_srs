import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_store.dart';
import 'package:lingua_srs/languages/korean/krdict/krdict_store.dart';
import 'package:lingua_srs/services/dictionary/dictionary_store.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_language.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_store.dart';

void main() {
  // Released apps ask for these very names. When a format changes, its new
  // names go here, and the deploy has to keep the old files on the site too:
  // see "When a dictionary's format changes" in docs/web-demo.md.
  final stores =
      <
        String,
        DictionaryStore<Object?, Object?, Object?> Function(
          http.Client Function() client,
        )
      >{
        'jmdict-2': (http.Client Function() client) =>
            JmdictStore(newClient: client),
        'krdict-1': (http.Client Function() client) =>
            KrdictStore(newClient: client),
        'wiktionary-spanish-1': (http.Client Function() client) =>
            WiktionaryStore(
              WiktionaryLanguage.all.firstWhere(
                (language) => language.code == 'es',
              ),
              newClient: client,
            ),
      };
  for (final MapEntry(key: name, value: make) in stores.entries) {
    test('downloads $name, whose name has its format', () async {
      final asked = <String>[];
      late final DictionaryStore<Object?, Object?, Object?> store;
      store = make(
        () => MockClient((request) async {
          asked.add(request.url.toString());
          return http.Response(
            jsonEncode({
              'format': store.format,
              'date': '2026-12-25',
              'bytes': 1,
              'sha256': 'of another file, so that nothing is kept',
            }),
            200,
          );
        }),
      );
      final release = await store.latest();
      await expectLater(
        store.download(release, onProgress: (_) {}, cancelled: () => false),
        throwsFormatException,
      );
      const site = 'https://lingua-srs.polv.cc/dictionaries';
      expect(asked, ['$site/$name.json', '$site/$name.jsonl.gz']);
      // Kept without it, so that a new format's file replaces the old one.
      expect(store.file, '${store.stem}.jsonl.gz');
    });
  }
}

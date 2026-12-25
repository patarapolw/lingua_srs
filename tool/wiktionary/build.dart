// Makes the dictionary files the app downloads of a language's words in
// English Wiktionary from Kaikki's extract of it, for the web demo's site
// (docs/web-demo.md):
//
//   dart tool/wiktionary/build.dart --language=es --date=2026-10-30 \
//     kaikki.org-dictionary-Spanish.jsonl.gz build/web/dictionaries
//
// `--language` is the code of a WiktionaryLanguage, `--date` the date Kaikki
// made the file, which only its server says, and `--key` what fetch.sh knows
// the version by. It writes wiktionary-spanish-1.jsonl.gz (WiktionaryFormat)
// and wiktionary-spanish-1.json, which says its date, size and SHA-256.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:lingua_srs/languages/cantonese/wiktionary/cantonese_wiktionary_json.dart';
import 'package:lingua_srs/languages/mandarin/wiktionary/wiktionary_json.dart';
import 'package:lingua_srs/services/dictionary/dictionary_file.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_data.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_language.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_reader.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_words_json.dart';

Future<void> main(List<String> arguments) async {
  final paths = arguments.where((a) => !a.startsWith('--')).toList();
  String? option(String name) => arguments
      .where((a) => a.startsWith('--$name='))
      .map((a) => a.substring('--$name='.length))
      .firstOrNull;
  final date = option('date');
  final language = WiktionaryLanguage.all
      .where((language) => language.code == option('language'))
      .firstOrNull;
  if (paths.length != 2 || date == null || language == null) {
    stderr.writeln(
      'Usage: build.dart [--any-size] '
      '--language=<${WiktionaryLanguage.all.map((l) => l.code).join('|')}> '
      '--date=<of the file> [--key=<version>] '
      "<Kaikki's file of the language, .jsonl.gz> <folder>",
    );
    exit(64);
  }
  final [source, folder] = paths;
  final WiktionaryReader reader = switch (language) {
    WiktionaryLanguage.mandarin => MandarinWiktionaryJson(),
    WiktionaryLanguage.cantonese => CantoneseWiktionaryJson(),
    _ => WiktionaryWordsJson(language.code),
  };
  // A line at a time: the Chinese file is 1.2 GB unzipped.
  await File(source)
      .openRead()
      .transform(gzip.decoder)
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .forEach(reader.add);
  final (header, entries) = reader.build(date: date);
  // `--any-size` turns the check off, for samples.
  if (!arguments.contains('--any-size') && entries.length < language.fewest) {
    stderr.writeln('Only ${entries.length} ${language.name} words in $source.');
    exit(1);
  }
  final text = '${WiktionaryFormat.encode(header, entries).join('\n')}\n';
  final bytes = GZipCodec(level: 9).encode(utf8.encode(text));
  Directory(folder).createSync(recursive: true);
  const format = WiktionaryHeader.format;
  File('$folder/${DictionaryFile.hosted(language.file, format)}')
      .writeAsBytesSync(bytes);
  File('$folder/${DictionaryFile.hostedRelease(language.file, format)}')
      .writeAsStringSync(
        jsonEncode({
          'format': format,
          'date': header.date,
          'key': ?option('key'),
          'source':
              'English Wiktionary, extracted by Kaikki (https://kaikki.org), '
              'converted for LinguaSRS',
          'copyright': 'Wiktionary contributors, https://en.wiktionary.org',
          'licence':
              'CC BY-SA 4.0, https://creativecommons.org/licenses/by-sa/4.0/',
          'entries': entries.length,
          'bytes': bytes.length,
          'sha256': sha256.convert(bytes).toString(),
        }),
      );
  stdout.writeln(
    '${language.name}: ${entries.length} words, ${header.tags.length} tags, '
    '${bytes.length} bytes, made $date.',
  );
}

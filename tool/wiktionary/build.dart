// Makes the Mandarin dictionary files the app downloads from Kaikki's
// extract of English Wiktionary's Chinese entries, for the web demo's site
// (docs/web-demo.md):
//
//   dart tool/wiktionary/build.dart --date=2026-10-30 \
//     kaikki.org-dictionary-Chinese.jsonl.gz build/web/dictionaries
//
// `--date` is the date Kaikki made the file, which only its server says, and
// `--key` what fetch.sh knows the version by. It writes wiktionary-mandarin.jsonl.gz
// (WiktionaryFormat) and wiktionary-mandarin.json, which says its date, size
// and SHA-256.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:lingua_srs/languages/mandarin/wiktionary/wiktionary_data.dart';
import 'package:lingua_srs/languages/mandarin/wiktionary/wiktionary_json.dart';

/// Fewer entries than this mean a damaged or changed source. `--any-size`
/// turns the check off, for samples.
const _fewest = 100000;

Future<void> main(List<String> arguments) async {
  final paths = arguments.where((a) => !a.startsWith('--')).toList();
  String? option(String name) => arguments
      .where((a) => a.startsWith('--$name='))
      .map((a) => a.substring('--$name='.length))
      .firstOrNull;
  final date = option('date');
  if (paths.length != 2 || date == null) {
    stderr.writeln(
      'Usage: build.dart [--any-size] --date=<of the file> [--key=<version>] '
      '<kaikki.org-dictionary-Chinese.jsonl.gz> <folder>',
    );
    exit(64);
  }
  final [source, folder] = paths;
  final reader = WiktionaryJson();
  // A line at a time: it is 1.2 GB unzipped.
  await File(source)
      .openRead()
      .transform(gzip.decoder)
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .forEach(reader.add);
  final (header, entries) = reader.build(date: date);
  if (!arguments.contains('--any-size') && entries.length < _fewest) {
    stderr.writeln('Only ${entries.length} entries in $source.');
    exit(1);
  }
  final text = '${WiktionaryFormat.encode(header, entries).join('\n')}\n';
  final bytes = GZipCodec(level: 9).encode(utf8.encode(text));
  Directory(folder).createSync(recursive: true);
  File('$folder/wiktionary-mandarin.jsonl.gz').writeAsBytesSync(bytes);
  File('$folder/wiktionary-mandarin.json').writeAsStringSync(
    jsonEncode({
      'format': WiktionaryHeader.format,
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
    '${entries.length} entries, ${header.tags.length} tags, '
    '${bytes.length} bytes, made $date.',
  );
}

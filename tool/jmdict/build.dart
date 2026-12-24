// Makes the JMdict files the app downloads from JMdict's own, for the web
// demo's site (docs/web-demo.md):
//
//   dart tool/jmdict/build.dart JMdict_e_examp.gz build/web/dictionaries
//
// With `dart`, not `dart run`, which would first build every dependency's
// native code (super_clipboard's Rust) that the converter doesn't need.
//
// It writes jmdict.jsonl.gz (JmdictFormat) and jmdict.json, which says its
// date, size and SHA-256.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_data.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_xml.dart';

/// Fewer entries than this mean a damaged or changed source: JMdict has had
/// over 200,000 for years. `--any-size` turns the check off, for samples.
const _fewest = 150000;

void main(List<String> arguments) {
  final paths = arguments.where((a) => !a.startsWith('--')).toList();
  if (paths.length != 2) {
    stderr.writeln(
      'Usage: build.dart [--any-size] <JMdict_e_examp.gz> <folder>',
    );
    exit(64);
  }
  final [source, folder] = paths;
  final (header, entries) = JmdictXml.read(
    const LineSplitter().convert(
      utf8.decode(gzip.decode(File(source).readAsBytesSync())),
    ),
  );
  if (!arguments.contains('--any-size') && entries.length < _fewest) {
    stderr.writeln('Only ${entries.length} entries in $source.');
    exit(1);
  }
  final text = '${JmdictFormat.encode(header, entries).join('\n')}\n';
  final bytes = GZipCodec(level: 9).encode(utf8.encode(text));
  Directory(folder).createSync(recursive: true);
  File('$folder/jmdict.jsonl.gz').writeAsBytesSync(bytes);
  File('$folder/jmdict.json').writeAsStringSync(
    jsonEncode({
      'format': JmdictHeader.format,
      'date': header.date,
      'source': 'JMdict, converted for LinguaSRS',
      'copyright': 'Electronic Dictionary Research and Development Group',
      'licence': 'CC BY-SA 4.0, https://www.edrdg.org/edrdg/licence.html',
      'examples':
          'Tatoeba Project, CC BY 2.0 FR, '
          'https://tatoeba.org/en/terms_of_use',
      'entries': entries.length,
      'bytes': bytes.length,
      'sha256': sha256.convert(bytes).toString(),
    }),
  );
  stdout.writeln(
    '${entries.length} entries, ${header.tags.length} tags, '
    '${bytes.length} bytes, made ${header.date}.',
  );
}

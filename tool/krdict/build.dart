// Makes the krdict files the app downloads from the Korean Basic
// Dictionary's own export (사전 전체 내려받기, JSON), for the web demo's site
// (docs/web-demo.md):
//
//   dart tool/krdict/build.dart krdict_json.zip build/web/dictionaries
//
// Given a file it made (`.jsonl.gz`) in place of the export, it only puts
// the words in order again, for when krdict's site can't be read.
//
// It writes krdict-1.jsonl.gz (KrdictFormat) and krdict-1.json, which says its
// date, size and SHA-256.
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:lingua_srs/languages/korean/krdict/krdict_data.dart';
import 'package:lingua_srs/languages/korean/krdict/krdict_json.dart';
import 'package:lingua_srs/languages/korean/krdict/krdict_order.dart';
import 'package:lingua_srs/services/dictionary/dictionary_file.dart';

/// Fewer entries than this mean a damaged or changed source: krdict has
/// had over 50,000 for years. `--any-size` turns the check off, for samples.
const _fewest = 40000;

void main(List<String> arguments) {
  final paths = arguments.where((a) => !a.startsWith('--')).toList();
  if (paths.length != 2) {
    stderr.writeln('Usage: build.dart [--any-size] <krdict_json.zip or .jsonl.gz> <folder>');
    exit(64);
  }
  final [source, folder] = paths;
  final read = File(source).readAsBytesSync();
  final (header, entries) = source.endsWith('.jsonl.gz')
      ? KrdictFormat.decode(
          const LineSplitter().convert(utf8.decode(gzip.decode(read))),
        )
      : _export(read);
  if (!arguments.contains('--any-size') && entries.length < _fewest) {
    stderr.writeln('Only ${entries.length} entries in $source.');
    exit(1);
  }
  final sorted = KrdictOrder.sorted(entries);
  final text = '${KrdictFormat.encode(header, sorted).join('\n')}\n';
  final bytes = GZipCodec(level: 9).encode(utf8.encode(text));
  Directory(folder).createSync(recursive: true);
  const format = KrdictHeader.format;
  File('$folder/${DictionaryFile.hosted('krdict', format)}')
      .writeAsBytesSync(bytes);
  File(
    '$folder/${DictionaryFile.hostedRelease('krdict', format)}',
  ).writeAsStringSync(
    jsonEncode({
      'format': format,
      'date': header.date,
      'source': 'Korean Basic Dictionary (한국어기초사전), converted for LinguaSRS',
      'copyright': 'National Institute of Korean Language (국립국어원)',
      'licence':
          'CC BY-SA 2.0 KR, '
          'https://krdict.korean.go.kr/kor/kboardPolicy/copyRightTermsInfo',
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

/// The entries of krdict's export, a zip of files numbered from 1
/// (`1_5000_20261219.json`), in krdict's order.
(KrdictHeader, List<KrdictEntry>) _export(List<int> zip) {
  final files = [
    for (final file in ZipDecoder().decodeBytes(zip).files)
      if (file.isFile && file.name.endsWith('.json')) file,
  ]..sort((a, b) => _number(a.name).compareTo(_number(b.name)));
  return KrdictJson.read(
    files.map((file) => jsonDecode(utf8.decode(file.content))),
  );
}

int _number(String name) =>
    int.tryParse(name.split('/').last.split('_').first) ?? 0;

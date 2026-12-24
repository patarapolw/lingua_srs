/// Where the apps keep a downloaded dictionary: a file in the app's support
/// folder, which stays until it is removed or the app is. Android's backup leaves it out
/// (`data_extraction_rules.xml` names what it takes).
library;

import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// The address its files are downloaded from: the web demo's site.
Uri dictionarySource() => Uri.parse('https://lingua-srs.polv.cc/dictionaries/');

Future<File> _file(String name) async {
  final folder = await getApplicationSupportDirectory();
  return File([folder.path, 'dictionaries', name].join(Platform.pathSeparator));
}

/// The kept file [name], or null when there is none.
Future<Uint8List?> readDictionary(String name) async {
  final file = await _file(name);
  return await file.exists() ? file.readAsBytes() : null;
}

Future<void> writeDictionary(String name, Uint8List bytes) async {
  final file = await _file(name);
  await file.parent.create(recursive: true);
  // Renamed once whole, so that closing the app midway leaves the old one.
  final part = File('${file.path}.part');
  await part.writeAsBytes(bytes, flush: true);
  await part.rename(file.path);
}

Future<void> deleteDictionary(String name) async {
  final file = await _file(name);
  if (await file.exists()) await file.delete();
}

Future<Uint8List> gunzip(Uint8List bytes) async =>
    Uint8List.fromList(gzip.decode(bytes));

/// Runs [work] in another isolate, so the UI keeps drawing.
Future<T> inBackground<T>(Future<T> Function() work) => Isolate.run(work);

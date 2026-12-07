/// A folder automatic backups are saved in (#356): picked once, written to
/// later without asking. Android keeps access to it through the Storage
/// Access Framework (`MainActivity.kt`); Windows and Linux use its path.
/// Other platforms have none, so only the backup reminder is offered there:
/// macOS and iOS lose access to a picked folder when the app quits, and a
/// browser has no folder to keep.
library;

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// A folder picked for automatic backups: [id] is how it is reached again,
/// [name] how the learner knows it.
typedef PickedBackupFolder = ({String id, String name});

abstract class BackupFolder {
  /// The folder access of this platform, or null where automatic backups
  /// are not offered.
  static BackupFolder? forPlatform() {
    if (kIsWeb) return null;
    if (Platform.isAndroid) return const AndroidBackupFolder();
    if (Platform.isWindows || Platform.isLinux) return const PathBackupFolder();
    return null;
  }

  /// Asks the learner for a folder; null when they cancel.
  Future<PickedBackupFolder?> pick();

  /// Saves [content] as the file [name] in [folder], replacing one of that
  /// name.
  Future<void> write(String folder, String name, String content);

  /// The names of the files in [folder].
  Future<List<String>> list(String folder);

  /// Deletes the file [name] from [folder].
  Future<void> delete(String folder, String name);

  /// Gives up access to [folder], once it is no longer used.
  Future<void> release(String folder);
}

/// A folder of the Storage Access Framework, through the app's own
/// channel: the picker grants lasting access to the tree it returns.
class AndroidBackupFolder implements BackupFolder {
  const AndroidBackupFolder();

  static const _channel = MethodChannel('lingua/backup_folder');

  @override
  Future<PickedBackupFolder?> pick() async {
    final picked = await _channel.invokeMapMethod<String, String>('pick');
    if (picked == null) return null;
    return (id: picked['uri']!, name: picked['name'] ?? picked['uri']!);
  }

  @override
  Future<void> write(String folder, String name, String content) =>
      _channel.invokeMethod<void>('write', {
        'uri': folder,
        'name': name,
        'content': content,
      });

  @override
  Future<List<String>> list(String folder) async =>
      await _channel.invokeListMethod<String>('list', {'uri': folder}) ??
      const [];

  @override
  Future<void> delete(String folder, String name) =>
      _channel.invokeMethod<void>('delete', {'uri': folder, 'name': name});

  @override
  Future<void> release(String folder) =>
      _channel.invokeMethod<void>('release', {'uri': folder});
}

/// A folder reached by its path, on Windows and Linux.
class PathBackupFolder implements BackupFolder {
  const PathBackupFolder();

  @override
  Future<PickedBackupFolder?> pick() async {
    final path = await FilePicker.getDirectoryPath(
      dialogTitle: 'Folder for automatic backups',
    );
    if (path == null) return null;
    return (id: path, name: path);
  }

  @override
  Future<void> write(String folder, String name, String content) async {
    // Written beside it first, so a failed write leaves the old file whole.
    final file = File('$folder${Platform.pathSeparator}$name');
    final partial = File('${file.path}.partial');
    await partial.writeAsString(content, flush: true);
    await partial.rename(file.path);
  }

  @override
  Future<List<String>> list(String folder) async => [
    await for (final entity in Directory(folder).list())
      if (entity is File) entity.uri.pathSegments.last,
  ];

  @override
  Future<void> delete(String folder, String name) =>
      File('$folder${Platform.pathSeparator}$name').delete();

  @override
  Future<void> release(String folder) async {}
}

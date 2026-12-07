import 'package:lingua_srs/services/storage/backup_folder.dart';

/// A backup folder in memory; [failWith] makes writes fail.
class FakeBackupFolder implements BackupFolder {
  final files = <String, Map<String, String>>{};
  final released = <String>[];
  PickedBackupFolder? nextPick = (id: 'tree-1', name: 'Backups');
  Object? failWith;

  @override
  Future<PickedBackupFolder?> pick() async => nextPick;

  @override
  Future<void> write(String folder, String name, String content) async {
    if (failWith != null) throw failWith!;
    (files[folder] ??= {})[name] = content;
  }

  @override
  Future<List<String>> list(String folder) async =>
      files[folder]?.keys.toList() ?? const [];

  @override
  Future<void> delete(String folder, String name) async =>
      files[folder]?.remove(name);

  @override
  Future<void> release(String folder) async => released.add(folder);
}

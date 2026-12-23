import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/storage/backup_folder.dart';
import 'package:lingua_srs/services/sync/sync_engine.dart';

/// The app's provider for every check in this folder: it keeps a run inside
/// the app's own data, which windows_data.sh restores.
///
/// - Sync does nothing, so no change reaches the server.
/// - Automatic backups are off. They go to a folder the person chose,
///   outside the app's data: a check's changes would be saved there as a
///   backup, the oldest real one deleted to make room, and restoring would
///   undo neither.
class DeviceCheckProvider extends AppProvider {
  DeviceCheckProvider({this.fakeDeepSeekApiKey});

  /// The key shown to the app in a check that fakes DeepSeek; null leaves
  /// the saved one.
  final String? fakeDeepSeekApiKey;

  @override
  String get deepSeekApiKey => fakeDeepSeekApiKey ?? super.deepSeekApiKey;

  @override
  Future<SyncResult?> syncNow() async => null;

  @override
  BackupFolder? get backupFolderAccess => null;

  /// Tells the screens to rebuild, as the end of a sync or an edit does.
  void notifyAsAfterSync() => notifyListeners();
}

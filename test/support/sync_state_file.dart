import 'dart:io';

import 'package:lingua_srs/services/sync/sync_state_store.dart';

/// Removes the sync state's file from [directory], the app support folder a
/// test file's path_provider mock returns. Preferences start empty in every
/// test, but a folder shared by a file's tests keeps the sync state from one
/// test to the next unless it is removed in `setUp`.
void deleteSyncStateFile(Directory directory) {
  final file = File(
    '${directory.path}${Platform.pathSeparator}${SyncStateStore.fileName}',
  );
  if (file.existsSync()) file.deleteSync();
}

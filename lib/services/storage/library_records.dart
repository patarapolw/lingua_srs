/// Where the library database (LibraryStore) keeps its records: sembast in
/// a file off the web, IndexedDB on the web (#486).
library;

/// The records of the library database, by store and key. Values are JSON:
/// maps, lists, strings, numbers, booleans and nulls.
abstract class LibraryRecords {
  /// The stores the library keeps its records in.
  static const stores = [
    'lessons',
    'lesson_words',
    'shared_vocab',
    'sentences',
    'ai_discussions',
    'present',
  ];

  /// Every record of [store], by key.
  Future<Map<String, Object?>> all(String store);

  /// The record of [store] under [key], or null.
  Future<Object?> get(String store, String key);

  /// Empties the [clears] stores, then removes the [deletes] records and
  /// writes the [puts], all in one transaction.
  Future<void> commit({
    List<String> clears = const [],
    List<(String store, String key)> deletes = const [],
    List<(String store, String key, Object? value)> puts = const [],
  });

  Future<void> close();
}

/// Local persistence and debug seed data.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../study/language_activity.dart';
import '../study/new_card_lesson.dart';
import '../ai/question_log_store.dart';
import '../study/review_limit.dart';
import '../study/review_log_store.dart';
import '../lesson/lesson_markdown_store.dart';
import '../../languages/reading_style.dart';
import '../../models/ai_discussion_message.dart';
import '../../models/lesson.dart';
import '../../models/question_offer_entry.dart';
import '../../models/review_log_entry.dart';
import '../../models/saved_time.dart';
import '../../models/seen_sentence.dart';
import '../../models/sentence.dart';
import '../../models/shared_vocab.dart';
import '../../models/srs_card.dart';
import '../../models/suggested_question_tap.dart';
import '../../models/typed_question.dart';
import '../../models/vocab_item.dart';
import '../../models/vocab_merge_record.dart';
import '../../models/vocab_split_record.dart';
import 'backup_schedule.dart';
import 'json_slices.dart';
import 'library_store.dart';
import 'secret_storage.dart';
import '../sync/sync_change_tracker.dart';
import '../sync/sync_pairing.dart';
import '../sync/sync_record_cipher.dart';
import '../sync/sync_state_store.dart';
import '../perf_log.dart';
import '../web_demo.dart';

class StorageService {
  static const String _keyLessons = LibraryStore.lessonsKey;
  static const String _keyLessonMarkdownIds = 'lingua_srs_lesson_markdown_ids';
  static const String _keyImportedMarkdownSources =
      'lingua_srs_imported_markdown_sources';
  static const String _keySentences = LibraryStore.sentencesKey;
  static const String _keySharedVocab = LibraryStore.sharedVocabKey;
  static const String _keyDeepSeekApiKey = 'lingua_srs_deepseek_api_key';
  static const String _keySyncPairing = 'lingua_srs_sync_pairing';
  static const String _keySyncDeviceMark = 'lingua_srs_sync_device_mark';
  static const String _keySyncDataKey = 'lingua_srs_sync_data_key';
  static const String _keySyncLastSyncedAt = 'lingua_srs_sync_last_synced_at';
  static const String _keySyncRemoteActivity =
      'lingua_srs_sync_remote_activity';
  static const String _keyVocabMergeHistory = 'lingua_srs_vocab_merge_history';
  static const String _keyVocabSplitHistory = 'lingua_srs_vocab_split_history';
  static const String _keyLastReviewLeftAt = 'lingua_srs_last_review_left_at';
  static const String _keyAiDiscussions = LibraryStore.aiDiscussionsKey;
  static const String _keyTypedQuestions = 'lingua_srs_typed_questions';
  static const String _keySuggestedQuestionTaps =
      'lingua_srs_suggested_question_taps';
  static const String _keyAutoplay = 'lingua_srs_autoplay';
  static const String _keyShowAi = 'lingua_srs_show_ai';
  static const String _keyKanaInput = 'lingua_srs_kana_input';
  static const String _keyAiInstructions = 'lingua_srs_ai_instructions';
  static const String _keyLanguageAiInstructions =
      'lingua_srs_language_ai_instructions';
  static const String _keyActiveLanguage = 'lingua_srs_active_language';
  static const String _keyPronunciation = 'lingua_srs_pronunciation';
  static const String _keyReadingStyles = 'lingua_srs_reading_styles';
  static const String _keyLessonHierarchyOrder =
      'lingua_srs_lesson_hierarchy_order';
  static const String _keyLessonFolderExpansion =
      'lingua_srs_lesson_folder_expansion';
  static const String _keyWindowsMigration =
      'lingua_srs_windows_legacy_migration_complete';

  static const String _keyMaxReviews24h = 'lingua_srs_max_reviews_24h';
  static const String _keyMaxNewCards24h = 'lingua_srs_max_new_cards_24h';
  static const String _keyLanguageMaxReviews24h =
      'lingua_srs_language_max_reviews_24h';
  static const String _keyLanguageMaxNewCards24h =
      'lingua_srs_language_max_new_cards_24h';
  static const String _keyReviewTimestamps = 'lingua_srs_review_timestamps_24h';
  static const String _keyDailyReviewCounts = 'lingua_srs_daily_review_counts';
  static const String _keyDailyRatingCounts = 'lingua_srs_daily_rating_counts';
  static const String _keyDailyNewCardCounts =
      'lingua_srs_daily_new_card_counts';
  static const String _keyLanguageActivity = 'lingua_srs_language_activity';
  static const String _keyActivityRestLanguage =
      'lingua_srs_activity_rest_language';
  static const String _keyNewCardLessons = 'lingua_srs_new_card_lessons';
  static const String _keySeenSentences = 'lingua_srs_seen_sentences';
  static const String _keyNewCardLessonsGuessed =
      'lingua_srs_new_card_lessons_guessed';
  static const String _keyRomanizedReadingsCleared =
      'lingua_srs_romanized_readings_cleared';

  /// Defaults for the rolling 24-hour limits.
  static const int defaultMaxReviews24h = 100;
  static const int defaultMaxNewCards24h = 10;

  /// How a limit set to no limit is saved; 0 is a size like any other.
  static const int _noLimit = -1;
  static final Map<String, String> _lessonMarkdownCache = {};
  static Set<String> _storedLessonMarkdownIds = {};
  static SecretStorage _secretStorage = const PlatformSecretStorage();

  /// Whether Android may have restored preferences from its backup without
  /// secure storage (see `_forgetRestoredSyncState`).
  static bool _detectsRestoredSyncState = !kIsWeb && Platform.isAndroid;
  static Future<SyncChangeTracker?>? _restoredSyncStateCheck;
  static String? _markedDeviceId;

  @visibleForTesting
  static set secretStorageForTesting(SecretStorage? storage) {
    _secretStorage = storage ?? const PlatformSecretStorage();
  }

  static bool _syncStateInPreferences = false;

  /// Keeps the sync state in a preference, as on the web, instead of its
  /// file. For widget tests that sign in or out through the UI: the file is
  /// written off the UI isolate, which never finishes in their fake-async
  /// zone. Tests of the file itself are in `sync_state_store_test.dart`.
  @visibleForTesting
  static set syncStateInPreferencesForTesting(bool inPreferences) =>
      _syncStateInPreferences = inPreferences;

  static bool _libraryInPreferences = false;

  /// Keeps lessons, shared vocab, sentences and AI chats in preferences, as
  /// the web did before #486, instead of their database ([LibraryStore]).
  /// For widget tests that wait for a save in their fake-async zone, where
  /// the database, written in a background isolate, is never done. Tests of
  /// the database are in `library_store_test.dart`.
  @visibleForTesting
  static set libraryInPreferencesForTesting(bool inPreferences) =>
      _libraryInPreferences = inPreferences;

  /// Where lessons, shared vocab, sentences and AI chats are kept: a
  /// database (in IndexedDB on the web, #486), or preferences in tests that
  /// ask for them.
  static Future<LibraryStore> openLibraryStore([
    SharedPreferences? prefs,
  ]) async {
    prefs ??= await SharedPreferences.getInstance();
    return _libraryInPreferences
        ? LibraryStore.inPreferences(prefs)
        : LibraryStore.open(prefs);
  }

  /// Reads [key] from the [LibraryStore]; null when there is nothing, or it
  /// cannot be read, which loads as an empty library, as before.
  static Future<Object?> _readLibrary(String key) async {
    try {
      return await (await openLibraryStore()).read(key);
    } catch (error) {
      debugPrint('Could not read $key: $error');
      return null;
    }
  }

  static Future<SyncStateStore> _syncStateStore() async {
    final prefs = await SharedPreferences.getInstance();
    return _syncStateInPreferences
        ? SyncStateStore.inPreferences(prefs)
        : SyncStateStore.open(prefs);
  }

  @visibleForTesting
  static set detectsRestoredSyncStateForTesting(bool? detects) {
    _detectsRestoredSyncState = detects ?? (!kIsWeb && Platform.isAndroid);
    _restoredSyncStateCheck = null;
    _markedDeviceId = null;
  }

  /// Forgets what the library database held after the last full save or
  /// load of lessons, once something else has written it, as a restore
  /// does, so the next [saveWords] saves everything rather than patch a
  /// library it was not made against (#484).
  static void forgetSavedLessons() => _savedLessons = null;

  static void resetLessonMarkdownCache() {
    _lessonMarkdownCache.clear();
    _storedLessonMarkdownIds = {};
  }

  /// The DeepSeek key, per device. In the web demo, which saves it only when
  /// the visitor asks to (#632), flutter_secure_storage keeps it encrypted in
  /// the browser's local storage, with the key it is encrypted with: it stays
  /// in that browser, but is not protected there as a keychain protects it
  /// (#443).
  static Future<String> loadDeepSeekApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    return (await _loadSecret(prefs, _keyDeepSeekApiKey)) ?? '';
  }

  static Future<void> saveDeepSeekApiKey(String apiKey) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmedApiKey = apiKey.trim();
    if (trimmedApiKey.isEmpty) {
      await _secretStorage.delete(_keyDeepSeekApiKey);
    } else {
      await _secretStorage.write(_keyDeepSeekApiKey, trimmedApiKey);
    }
    await prefs.remove(_keyDeepSeekApiKey);
  }

  /// The sync account this device is signed in to, or null when signed out or
  /// the stored link can no longer be read.
  static Future<SyncPairing?> loadSyncPairing() async {
    // The web demo never signs in to sync.
    if (WebDemo.enabled) return null;
    final prefs = await SharedPreferences.getInstance();
    final raw = await _loadSecret(prefs, _keySyncPairing);
    if (raw == null || raw.isEmpty) return null;
    try {
      return SyncPairing.parse(raw);
    } on FormatException {
      return null;
    }
  }

  /// The unlocked data key of the account this device is signed in to, from
  /// the keychain. Null when there is none, or it cannot be read; the sync
  /// then unlocks it again with the password.
  static Future<SyncDataKey?> loadSyncDataKey() async {
    try {
      final raw = await _secretStorage.read(_keySyncDataKey);
      if (raw == null || raw.isEmpty) return null;
      return SyncDataKey.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
    } catch (error) {
      debugPrint('Could not read the sync data key: $error');
      return null;
    }
  }

  static Future<void> saveSyncDataKey(SyncDataKey? key) async {
    if (key == null) {
      await _secretStorage.delete(_keySyncDataKey);
    } else {
      await _secretStorage.write(_keySyncDataKey, jsonEncode(key.toJson()));
    }
  }

  /// When this device last finished a sync, or null.
  static Future<DateTime?> loadLastSyncedAt() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keySyncLastSyncedAt);
    return raw == null ? null : tryLoadedTime(raw);
  }

  static Future<void> saveLastSyncedAt(DateTime? time) async {
    final prefs = await SharedPreferences.getInstance();
    if (time == null) {
      await prefs.remove(_keySyncLastSyncedAt);
    } else {
      await prefs.setString(_keySyncLastSyncedAt, savedTime(time));
    }
  }

  /// When a review was last left with something done in it, by language
  /// ([Lesson.languageKey]), so that Undo on the lesson list knows, even
  /// after a restart, that a merge before it is no longer the last action
  /// in that language. An older single time, of no language, is dropped.
  static Future<Map<String, DateTime>> loadLastReviewLeftAt() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyLastReviewLeftAt);
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return {
        for (final MapEntry(:key, :value) in decoded.entries)
          if (value is String) '$key': ?tryLoadedTime(value),
      };
    } on FormatException {
      return {};
    }
  }

  static Future<void> saveLastReviewLeftAt(Map<String, DateTime> times) async {
    final prefs = await SharedPreferences.getInstance();
    if (times.isEmpty) {
      await prefs.remove(_keyLastReviewLeftAt);
    } else {
      await prefs.setString(
        _keyLastReviewLeftAt,
        jsonEncode({
          for (final MapEntry(:key, :value) in times.entries)
            key: savedTime(value),
        }),
      );
    }
  }

  /// Other devices' study activity, pulled by sync, by `<device id>:<day>`.
  static Future<Map<String, Map<String, dynamic>>>
  loadSyncRemoteActivity() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keySyncRemoteActivity);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map;
      return {
        for (final entry in decoded.entries)
          entry.key as String: Map<String, dynamic>.from(entry.value as Map),
      };
    } catch (error) {
      debugPrint('Could not read synced activity: $error');
      return {};
    }
  }

  static Future<void> saveSyncRemoteActivity(
    Map<String, Map<String, dynamic>> activity,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keySyncRemoteActivity, jsonEncode(activity));
  }

  /// What this device knows about its synced records, kept in a file of its
  /// own ([SyncStateStore]). A missing or unreadable state starts again,
  /// which only means every record is pushed once more.
  static Future<SyncChangeTracker> loadSyncChangeTracker() async {
    if (_detectsRestoredSyncState) {
      final check = _restoredSyncStateCheck;
      if (check == null) {
        // The first load of this start reads the state for the check.
        final checked = _restoredSyncStateCheck = _forgetRestoredSyncState();
        return (await checked) ?? SyncChangeTracker();
      }
      await check;
    }
    return (await _readSyncState()) ?? SyncChangeTracker();
  }

  static Future<SyncChangeTracker?> _readSyncState() async {
    try {
      return await (await _syncStateStore()).read();
    } catch (error) {
      debugPrint('Could not read the sync state: $error');
      return null;
    }
  }

  static Future<void> saveSyncChangeTracker(SyncChangeTracker tracker) async {
    await PerfLog.time(
      'save.sync_state',
      () async => (await _syncStateStore()).write(tracker),
    );
    if (_detectsRestoredSyncState) await _markDevice(tracker.deviceId);
  }

  /// Android backs up preferences and lesson Markdown to the Google account
  /// and copies them to a new phone, but never secure storage
  /// (`android/app/src/main/res/xml/data_extraction_rules.xml`). The sync
  /// state's own file is not backed up either, but the app kept it in the
  /// preferences before, so a phone restored from a backup made then gets
  /// the old device's sync state, which [SyncStateStore] moves to its file:
  /// its device id, which names its activity records, and what it had
  /// pushed and pulled. Secure storage keeps a mark of this device's id.
  /// Sync state without a matching mark was restored, so it starts again
  /// with a new device id and no sign-in, as on a device a backup file was
  /// restored to.
  ///
  /// Devices that synced before marks were kept have none. One still signed
  /// in has its sync state marked as its own; one signed out gets a new
  /// device id once.
  ///
  /// Returns the sync state to use: the one read, a new one, or null when
  /// there is none or it cannot be read.
  static Future<SyncChangeTracker?> _forgetRestoredSyncState() async {
    final tracker = await _readSyncState();
    if (tracker == null) return null;
    final deviceId = tracker.deviceId;

    final String? mark;
    final String? pairing;
    try {
      mark = await _secretStorage.read(_keySyncDeviceMark);
      pairing = mark == null
          ? await _secretStorage.read(_keySyncPairing)
          : null;
    } catch (error) {
      // Without secure storage nothing tells a restored copy apart, and
      // keeping the device id is what this device did before marks.
      debugPrint('Could not read the sync device mark: $error');
      return tracker;
    }
    if (mark == deviceId) {
      _markedDeviceId = mark;
      return tracker;
    }
    if (mark == null && pairing != null) {
      await _markDevice(deviceId);
      return tracker;
    }

    debugPrint('Sync state was restored from another device; starting again.');
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keySyncLastSyncedAt);
    final fresh = SyncChangeTracker();
    await saveSyncChangeTracker(fresh);
    return fresh;
  }

  static Future<void> _markDevice(String deviceId) async {
    if (_markedDeviceId == deviceId) return;
    try {
      await _secretStorage.write(_keySyncDeviceMark, deviceId);
      _markedDeviceId = deviceId;
    } catch (error) {
      debugPrint('Could not mark the sync device: $error');
    }
  }

  static Future<void> saveSyncPairing(SyncPairing? pairing) async {
    final prefs = await SharedPreferences.getInstance();
    if (pairing == null) {
      await _secretStorage.delete(_keySyncPairing);
    } else {
      await _secretStorage.write(_keySyncPairing, pairing.link);
    }
    await prefs.remove(_keySyncPairing);
  }

  static Future<String?> _loadSecret(
    SharedPreferences prefs,
    String key,
  ) async {
    final String? value;
    try {
      value = await _secretStorage.read(key);
    } catch (error) {
      // For example a locked or missing keyring on Linux. Starting without the
      // secret is better than not starting, and anything still in preferences
      // is left for the next start.
      debugPrint('Could not read $key from secure storage: $error');
      return null;
    }
    if (value != null) {
      await prefs.remove(key);
      return value;
    }

    final legacyValue = prefs.getString(key);
    if (legacyValue == null) return null;
    if (legacyValue.isNotEmpty) {
      try {
        await _secretStorage.write(key, legacyValue);
      } catch (error) {
        debugPrint('Could not move $key to secure storage: $error');
        return legacyValue; // keep it in preferences until that works
      }
    }
    await prefs.remove(key);
    return legacyValue;
  }

  static Future<List<VocabMergeRecord>> loadMergeHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyVocabMergeHistory);
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List)
          .map(
            (e) =>
                VocabMergeRecord.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveMergeHistory(List<VocabMergeRecord> records) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyVocabMergeHistory,
      jsonEncode(records.map((r) => r.toJson()).toList()),
    );
  }

  /// The senses split off words as new words, newest first (#478).
  static Future<List<VocabSplitRecord>> loadSplitHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyVocabSplitHistory);
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List)
          .map(
            (e) =>
                VocabSplitRecord.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveSplitHistory(List<VocabSplitRecord> records) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyVocabSplitHistory,
      jsonEncode(records.map((r) => r.toJson()).toList()),
    );
  }

  static Future<Map<String, String>> loadImportedMarkdownSources() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_keyImportedMarkdownSources);
    if (json == null || json.isEmpty) return {};

    final decoded = jsonDecode(json);
    if (decoded is! Map) {
      throw const FormatException('Imported Markdown sources must be a map.');
    }
    return decoded.map((key, value) {
      if (value is! String) {
        throw FormatException('Invalid source fingerprint for "$key".');
      }
      return MapEntry(key.toString(), value);
    });
  }

  static Future<void> saveImportedMarkdownSources(
    Map<String, String> sources,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyImportedMarkdownSources, jsonEncode(sources));
  }

  /// The AI chats, kept in the [LibraryStore] (#477). They come in no
  /// particular order: every list of them sorts them itself.
  ///
  /// The first load after the update moves them there from the preference
  /// that held them. Throws when they cannot be read (the database does not
  /// open, or the old preference cannot be decoded), as a preference that
  /// could not be decoded did before, rather than load none, which the next
  /// save would keep. Lessons are unchanged: they load as none.
  static Future<Map<String, List<AiDiscussionMessage>>> loadAiDiscussions() =>
      PerfLog.time('load.ai_discussions', _loadAiDiscussions);

  static Future<Map<String, List<AiDiscussionMessage>>>
  _loadAiDiscussions() async {
    final decoded = await (await openLibraryStore()).read(_keyAiDiscussions);
    if (decoded == null) return {};
    if (decoded is! Map) {
      throw const FormatException('AI discussions must be a map.');
    }
    final discussions = <String, List<AiDiscussionMessage>>{};
    for (final entry in decoded.entries) {
      if (entry.value is! List) {
        throw FormatException(
          'Invalid AI discussion history for "${entry.key}".',
        );
      }
      discussions[entry.key.toString()] = (entry.value as List).map((message) {
        if (message is! Map) {
          throw const FormatException('Invalid AI discussion message.');
        }
        return AiDiscussionMessage.fromJson(Map<String, dynamic>.from(message));
      }).toList();
    }
    return discussions;
  }

  /// Saves [discussions] to the [LibraryStore], which writes only the chats
  /// that changed (#477).
  ///
  /// Only the chats not saved before are encoded ([_encodedChat]), in slices
  /// when the store is the database. The first save after a start has none
  /// saved before: encoding all 497 chats of a real library in one go took
  /// about 50 ms.
  static Future<void> saveAiDiscussions(
    Map<String, List<AiDiscussionMessage>> discussions,
  ) {
    // Taken now, so the save keeps the chats as they are when it is made:
    // the map is changed in place, a chat's list never is.
    final chats = discussions.entries.toList();
    return _inOrder(
      _keyAiDiscussions,
      () => PerfLog.time('save.ai_discussions', () async {
        final library = await openLibraryStore();
        final text = await _jsonSlices(library).mapOfJson(chats, _encodedChat);
        await library.writeRaw(_keyAiDiscussions, text);
      }),
    );
  }

  /// The JSON of each chat's message list, kept on the list itself. Every
  /// change to a chat makes a new list, so a save encodes only the chats
  /// that changed, not all of them: a reply added to one chat used to
  /// encode every chat kept, over a million characters, while the screen
  /// waited (#411). The length guards against a list changed in place.
  static final Expando<(int, String)> _encodedChats = Expando(
    'encoded AI chat',
  );

  /// [discussions] as the JSON [saveAiDiscussions] stores, the same as
  /// `jsonEncode` gives, with each chat's part reused from its last save
  /// when its list is the same.
  @visibleForTesting
  static String encodeAiDiscussions(
    Map<String, List<AiDiscussionMessage>> discussions,
  ) {
    final out = StringBuffer('{');
    var first = true;
    for (final MapEntry(:key, value: messages) in discussions.entries) {
      if (!first) out.write(',');
      first = false;
      out
        ..write(jsonEncode(key))
        ..write(':')
        ..write(_encodedChat(messages));
    }
    out.write('}');
    return out.toString();
  }

  /// [messages] as JSON, from [_encodedChats] when the list was encoded
  /// before.
  static String _encodedChat(List<AiDiscussionMessage> messages) {
    final cached = _encodedChats[messages];
    if (cached != null && cached.$1 == messages.length) return cached.$2;
    final encoded = jsonEncode([
      for (final message in messages) message.toJson(),
    ]);
    _encodedChats[messages] = (messages.length, encoded);
    return encoded;
  }

  /// Questions typed in AI chats, by id. See `TypedQuestions`.
  static Future<Map<String, TypedQuestion>> loadTypedQuestions() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_keyTypedQuestions);
    if (json == null || json.isEmpty) return {};
    return parseTypedQuestions(jsonDecode(json));
  }

  /// [decoded] as stored by [saveTypedQuestions]. Throws a
  /// [FormatException] when it is not.
  static Map<String, TypedQuestion> parseTypedQuestions(Object? decoded) {
    if (decoded is! Map) {
      throw const FormatException('Typed questions must be a map.');
    }
    return {
      for (final entry in decoded.entries)
        entry.key.toString(): entry.value is Map
            ? TypedQuestion.fromJson(Map<String, dynamic>.from(entry.value))
            : throw const FormatException('Invalid typed question.'),
    };
  }

  static Future<void> saveTypedQuestions(
    Map<String, TypedQuestion> questions,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyTypedQuestions,
      jsonEncode(
        questions.map((id, question) => MapEntry(id, question.toJson())),
      ),
    );
  }

  /// The review log, in the order it was recorded. See `ReviewLog`. An
  /// entry that can't be read is left out rather than losing the rest; a log
  /// that can't be read at all loads empty.
  static Future<List<ReviewLogEntry>> loadReviewLog() async {
    try {
      return await (await openReviewLogStore()).read();
    } catch (error) {
      debugPrint('Could not read the review log: $error');
      return [];
    }
  }

  /// [decoded] as a backup carries the log: a JSON list of entries. Throws a
  /// [FormatException] when it is not.
  static List<ReviewLogEntry> parseReviewLog(Object? decoded) {
    if (decoded is! List) {
      throw const FormatException('The review log must be a list.');
    }
    return [
      for (final item in decoded)
        item is Map
            ? ReviewLogEntry.fromJson(Map<String, dynamic>.from(item))
            : throw const FormatException('Invalid review log entry.'),
    ];
  }

  /// Adds the last of [entries], the whole review log, to the saved log: one
  /// line in its file.
  static Future<void> appendReviewLog(List<ReviewLogEntry> entries) async =>
      (await openReviewLogStore()).append(entries.last, entries);

  /// Saves the whole review log again, as undo and re-rating do.
  static Future<void> saveReviewLog(List<ReviewLogEntry> entries) async =>
      (await openReviewLogStore()).write(entries);

  /// The review log as JSON Lines, as its file keeps it, for the export.
  static Future<String> reviewLogJsonl() async =>
      (await openReviewLogStore()).readJsonl();

  static bool _reviewLogInPreferences = false;

  /// Keeps the review log in a preference, as on the web, instead of its
  /// file. For widget tests that rate cards: the file is written off the UI
  /// isolate, which never finishes in their fake-async zone. Tests of the file
  /// itself are in `review_log_store_test.dart`.
  @visibleForTesting
  static set reviewLogInPreferencesForTesting(bool inPreferences) =>
      _reviewLogInPreferences = inPreferences;

  /// Where the review log is kept: its file, or a preference on the web and
  /// in tests that ask for one.
  static Future<ReviewLogStore> openReviewLogStore([
    SharedPreferences? prefs,
  ]) async {
    prefs ??= await SharedPreferences.getInstance();
    return _reviewLogInPreferences
        ? ReviewLogStore.inPreferences(prefs)
        : ReviewLogStore.open(prefs);
  }

  /// Adds [entry] at the end of the question-offer log. See `QuestionLog`.
  static Future<void> appendQuestionLog(QuestionOfferEntry entry) async =>
      (await openQuestionLogStore()).append(entry);

  /// The question-offer log, in the order it was recorded, for a backup. An
  /// entry that can't be read is left out.
  static Future<List<QuestionOfferEntry>> loadQuestionLog() async =>
      (await openQuestionLogStore()).read();

  /// The question-offer log as JSON Lines, for the export.
  static Future<String> questionLogJsonl() async =>
      (await openQuestionLogStore()).readJsonl();

  /// [decoded] as a backup carries the question-offer log: a JSON list of
  /// entries. Throws a [FormatException] when it is not.
  static List<QuestionOfferEntry> parseQuestionLog(Object? decoded) {
    if (decoded is! List) {
      throw const FormatException('The question log must be a list.');
    }
    return [
      for (final item in decoded)
        item is Map
            ? QuestionOfferEntry.fromJson(Map<String, dynamic>.from(item))
            : throw const FormatException('Invalid question log entry.'),
    ];
  }

  static bool _questionLogInPreferences = false;

  /// Keeps the question-offer log in a preference, as on the web, instead
  /// of its file, for widget tests, as [reviewLogInPreferencesForTesting]
  /// does for the review log. Tests of the file itself are in
  /// `question_log_store_test.dart`.
  @visibleForTesting
  static set questionLogInPreferencesForTesting(bool inPreferences) =>
      _questionLogInPreferences = inPreferences;

  /// Where the question-offer log is kept: its file, or a preference on the
  /// web and in tests that ask for one.
  static Future<QuestionLogStore> openQuestionLogStore([
    SharedPreferences? prefs,
  ]) async {
    prefs ??= await SharedPreferences.getInstance();
    return _questionLogInPreferences
        ? QuestionLogStore.inPreferences(prefs)
        : QuestionLogStore.open(prefs);
  }

  /// How often each offered AI question was tapped and sent, by id. See
  /// `SuggestedQuestionTaps`. Kept on the device and in backups; not synced.
  static Future<Map<String, SuggestedQuestionTap>>
  loadSuggestedQuestionTaps() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_keySuggestedQuestionTaps);
    if (json == null || json.isEmpty) return {};
    try {
      return parseSuggestedQuestionTaps(jsonDecode(json));
    } on FormatException {
      // Only counts; starting again is better than failing to load.
      return {};
    }
  }

  /// [decoded] as stored by [saveSuggestedQuestionTaps]. Throws a
  /// [FormatException] when it is not.
  static Map<String, SuggestedQuestionTap> parseSuggestedQuestionTaps(
    Object? decoded,
  ) {
    if (decoded is! Map) {
      throw const FormatException('Suggested question taps must be a map.');
    }
    return {
      for (final entry in decoded.entries)
        entry.key.toString(): entry.value is Map
            ? SuggestedQuestionTap.fromJson(
                Map<String, dynamic>.from(entry.value),
              )
            : throw const FormatException('Invalid suggested question tap.'),
    };
  }

  static Future<void> saveSuggestedQuestionTaps(
    Map<String, SuggestedQuestionTap> taps,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keySuggestedQuestionTaps,
      jsonEncode(taps.map((id, tap) => MapEntry(id, tap.toJson()))),
    );
  }

  static Future<bool> loadAutoplay() async {
    final prefs = await SharedPreferences.getInstance();
    await _migrateLegacyWindowsPreferences(prefs);
    return prefs.getBool(_keyAutoplay) ?? true;
  }

  static Future<void> saveAutoplay(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAutoplay, value);
  }

  /// Whether AI features are shown on this device. On by default.
  static Future<bool> loadShowAi() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyShowAi) ?? true;
  }

  static Future<void> saveShowAi(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyShowAi, value);
  }

  /// Whether Latin letters typed in a reading card's answer turn into kana
  /// as they are typed (this device only; on by default).
  static Future<bool> loadKanaInput() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyKanaInput) ?? true;
  }

  static Future<void> saveKanaInput(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyKanaInput, value);
  }

  /// The learner's own instructions for the AI tutor (this device only).
  static Future<String> loadAiInstructions() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyAiInstructions) ?? '';
  }

  static Future<void> saveAiInstructions(String value) async {
    final prefs = await SharedPreferences.getInstance();
    final text = value.trim();
    if (text.isEmpty) {
      await prefs.remove(_keyAiInstructions);
    } else {
      await prefs.setString(_keyAiInstructions, text);
    }
  }

  /// The learner's AI instructions for one language each, by
  /// `Lesson.aiInstructionsKeyOf`. Entries that are not text are skipped.
  static Future<Map<String, String>> loadLanguageAiInstructions() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_keyLanguageAiInstructions);
    if (json == null || json.isEmpty) return {};
    try {
      final decoded = jsonDecode(json);
      if (decoded is! Map) return {};
      return {
        for (final entry in decoded.entries)
          if (entry.value is String && (entry.value as String).isNotEmpty)
            '${entry.key}': entry.value as String,
      };
    } on FormatException {
      return {};
    }
  }

  static Future<void> saveLanguageAiInstructions(
    Map<String, String> instructions,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    if (instructions.isEmpty) {
      await prefs.remove(_keyLanguageAiInstructions);
    } else {
      await prefs.setString(
        _keyLanguageAiInstructions,
        jsonEncode(instructions),
      );
    }
  }

  /// The language whose lessons are shown on this device, as a
  /// `Lesson.languageKey`, or null when none was picked.
  static Future<String?> loadActiveLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyActiveLanguage);
  }

  static Future<void> saveActiveLanguage(String language) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyActiveLanguage, language);
  }

  static Future<Set<String>> loadPronunciationOptions() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_keyPronunciation) ?? const <String>[]).toSet();
  }

  static Future<void> savePronunciationOptions(Set<String> options) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyPronunciation, options.toList()..sort());
  }

  /// How each language's readings are shown where the learner chose
  /// otherwise than the default, by `Lesson.languageKey`. Entries that can't
  /// be read are skipped.
  static Future<Map<String, ReadingStyle>> loadReadingStyles() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_keyReadingStyles);
    if (json == null || json.isEmpty) return {};
    try {
      final decoded = jsonDecode(json);
      if (decoded is! Map) return {};
      return {
        for (final entry in decoded.entries)
          '${entry.key}': ?ReadingStyle.fromJson(entry.value),
      };
    } on FormatException {
      return {};
    }
  }

  static Future<void> saveReadingStyles(
    Map<String, ReadingStyle> styles,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    if (styles.isEmpty) {
      await prefs.remove(_keyReadingStyles);
    } else {
      await prefs.setString(_keyReadingStyles, jsonEncode(styles));
    }
  }

  static Future<Map<String, int>> loadLessonHierarchyOrder() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_keyLessonHierarchyOrder);
    if (json == null || json.isEmpty) return {};

    final decoded = jsonDecode(json);
    if (decoded is! Map) {
      throw const FormatException('Lesson hierarchy order must be a map.');
    }
    return decoded.map((key, value) {
      if (value is! int) {
        throw FormatException('Invalid order value for "$key".');
      }
      return MapEntry(key.toString(), value);
    });
  }

  static Future<void> saveLessonHierarchyOrder(Map<String, int> order) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLessonHierarchyOrder, jsonEncode(order));
  }

  static Future<Map<String, bool>> loadLessonFolderExpansion() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_keyLessonFolderExpansion);
    if (json == null || json.isEmpty) return {};

    final decoded = jsonDecode(json);
    if (decoded is! Map) {
      throw const FormatException('Lesson folder expansion must be a map.');
    }
    return decoded.map((key, value) {
      if (value is! bool) {
        throw FormatException('Invalid expansion value for "$key".');
      }
      return MapEntry(key.toString(), value);
    });
  }

  static Future<void> saveLessonFolderExpansion(
    Map<String, bool> expansion,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLessonFolderExpansion, jsonEncode(expansion));
  }

  /// The review limit's default size, or null for no limit.
  static Future<int?> loadMaxReviews24h() =>
      _loadLimit(_keyMaxReviews24h, defaultMaxReviews24h);

  static Future<void> saveMaxReviews24h(int? limit) =>
      _saveLimit(_keyMaxReviews24h, limit);

  /// The new-card limit's default size, or null for no limit.
  static Future<int?> loadMaxNewCards24h() =>
      _loadLimit(_keyMaxNewCards24h, defaultMaxNewCards24h);

  static Future<void> saveMaxNewCards24h(int? limit) =>
      _saveLimit(_keyMaxNewCards24h, limit);

  /// A limit's size: [fallback] when none was saved, null for no limit,
  /// which is saved as [_noLimit]. 0 is a size.
  static Future<int?> _loadLimit(String key, int fallback) async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getInt(key) ?? fallback;
    return value < 0 ? null : value;
  }

  static Future<void> _saveLimit(String key, int? limit) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(key, limit ?? _noLimit);
  }

  /// The review limit's size of each language that has its own, by
  /// `Lesson.languageKey`. Other languages use [loadMaxReviews24h].
  static Future<Map<String, int?>> loadLanguageMaxReviews24h() =>
      _loadLanguageLimits(_keyLanguageMaxReviews24h);

  static Future<void> saveLanguageMaxReviews24h(Map<String, int?> limits) =>
      _saveLanguageLimits(_keyLanguageMaxReviews24h, limits);

  /// The new-card limit's size of each language that has its own, by
  /// `Lesson.languageKey`. Other languages use [loadMaxNewCards24h].
  static Future<Map<String, int?>> loadLanguageMaxNewCards24h() =>
      _loadLanguageLimits(_keyLanguageMaxNewCards24h);

  static Future<void> saveLanguageMaxNewCards24h(Map<String, int?> limits) =>
      _saveLanguageLimits(_keyLanguageMaxNewCards24h, limits);

  /// Sizes by language, null for no limit, skipping any other entry that is
  /// not a whole number.
  static Future<Map<String, int?>> _loadLanguageLimits(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(key);
    if (json == null || json.isEmpty) return {};
    try {
      final decoded = jsonDecode(json);
      if (decoded is! Map) return {};
      return {
        for (final entry in decoded.entries)
          if (entry.value == null || entry.value is int)
            '${entry.key}': entry.value as int?,
      };
    } on FormatException {
      return {};
    }
  }

  static Future<void> _saveLanguageLimits(
    String key,
    Map<String, int?> limits,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    if (limits.isEmpty) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, jsonEncode(limits));
    }
  }

  /// When reviews that count toward the review limit were made, for as long
  /// as [ReviewLimit.keepTimes].
  static Future<List<DateTime>> loadReviewTimestamps() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyReviewTimestamps) ?? [];
    final now = DateTime.now();
    final valid = <DateTime>[];
    for (final s in list) {
      final dt = tryLoadedTime(s);
      if (dt != null && ReviewLimit.keeps(dt, now)) {
        valid.add(dt);
      }
    }
    return valid;
  }

  static Future<void> saveReviewTimestamps(List<DateTime> timestamps) async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final strings = timestamps
        .where((t) => ReviewLimit.keeps(t, now))
        .map(savedTime)
        .toList();
    await prefs.setStringList(_keyReviewTimestamps, strings);
  }

  static Future<Map<DateTime, int>> loadDailyReviewCounts() =>
      _loadDayCounts(_keyDailyReviewCounts);

  static Future<void> saveDailyReviewCounts(Map<DateTime, int> counts) =>
      _saveDayCounts(_keyDailyReviewCounts, counts);

  /// New cards started (given their first review) per day, counted since
  /// this was added.
  static Future<Map<DateTime, int>> loadDailyNewCardCounts() =>
      _loadDayCounts(_keyDailyNewCardCounts);

  static Future<void> saveDailyNewCardCounts(Map<DateTime, int> counts) =>
      _saveDayCounts(_keyDailyNewCardCounts, counts);

  /// This device's reviews by language, kept next to the totals above.
  static Future<LanguageActivity> loadLanguageActivity() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyLanguageActivity);
    if (raw == null || raw.isEmpty) return LanguageActivity();
    try {
      return LanguageActivity.fromJson(jsonDecode(raw));
    } catch (_) {
      return LanguageActivity();
    }
  }

  static Future<void> saveLanguageActivity(LanguageActivity activity) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLanguageActivity, jsonEncode(activity.toJson()));
  }

  /// The language (a `Lesson.languageKey`) that reviews counted before
  /// languages were recorded belong to, or null when it was not settled yet.
  static Future<String?> loadActivityRestLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyActivityRestLanguage);
  }

  static Future<void> saveActivityRestLanguage(String language) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyActivityRestLanguage, language);
  }

  /// The lesson each language (a `Lesson.languageKey`) starts its new
  /// cards at ([NewCardLesson]), skipping any entry that is not one.
  static Future<Map<String, NewCardLesson>> loadNewCardLessons() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_keyNewCardLessons);
    if (json == null || json.isEmpty) return {};
    try {
      final decoded = jsonDecode(json);
      if (decoded is! Map) return {};
      return {
        for (final entry in decoded.entries)
          '${entry.key}': ?NewCardLesson.fromJson(entry.value),
      };
    } on FormatException {
      return {};
    }
  }

  static Future<void> saveNewCardLessons(
    Map<String, NewCardLesson> lessons,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    if (lessons.isEmpty) {
      await prefs.remove(_keyNewCardLessons);
    } else {
      await prefs.setString(
        _keyNewCardLessons,
        jsonEncode({
          for (final entry in lessons.entries) entry.key: entry.value.toJson(),
        }),
      );
    }
  }

  /// The sentences review cards have shown, by language (a
  /// `Lesson.languageKey`) and sentence id.
  static Future<Map<String, Map<String, SeenSentence>>>
  loadSeenSentences() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_keySeenSentences);
    if (json == null || json.isEmpty) return {};
    try {
      return parseSeenSentences(jsonDecode(json));
    } on FormatException {
      // Only orders new cards; starting again is better than failing to load.
      return {};
    }
  }

  /// [decoded] as stored by [saveSeenSentences]. Throws a [FormatException]
  /// when it is not.
  static Map<String, Map<String, SeenSentence>> parseSeenSentences(
    Object? decoded,
  ) {
    if (decoded is! Map || decoded.values.any((value) => value is! Map)) {
      throw const FormatException('Seen sentences must be maps by language.');
    }
    return {
      for (final MapEntry(key: language, value: seen) in decoded.entries)
        '$language': {
          for (final MapEntry(key: id, :value) in (seen as Map).entries)
            '$id':
                SeenSentence.fromJson(value) ??
                (throw const FormatException('Invalid seen sentence.')),
        },
    };
  }

  /// Saves [sentences], as each card that shows its answer does. A record is
  /// never changed in place, so its JSON is kept with it, and a save encodes
  /// only the new one, not the thousands a library collects.
  static Future<void> saveSeenSentences(
    Map<String, Map<String, SeenSentence>> sentences,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    String object<T>(Map<String, T> map, String Function(T value) encode) =>
        '{${[for (final MapEntry(:key, :value) in map.entries) '${jsonEncode(key)}:${encode(value)}'].join(',')}}';
    await prefs.setString(
      _keySeenSentences,
      object(
        sentences,
        (seen) => object(
          seen,
          (record) => _encodedSeen[record] ??= jsonEncode(record.toJson()),
        ),
      ),
    );
  }

  static final Expando<String> _encodedSeen = Expando('encoded seen sentence');

  /// Whether the first guess of [NewCardLesson.guess] was made, once, for a
  /// library from before these were recorded.
  static Future<bool> loadNewCardLessonsGuessed() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyNewCardLessonsGuessed) ?? false;
  }

  static Future<void> saveNewCardLessonsGuessed() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyNewCardLessonsGuessed, true);
  }

  /// Whether the romanized readings saved before #586 were cleared, once.
  /// Kept in backups, so restoring one from before it clears them again.
  static Future<bool> loadRomanizedReadingsCleared() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyRomanizedReadingsCleared) ?? false;
  }

  static Future<void> saveRomanizedReadingsCleared() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyRomanizedReadingsCleared, true);
  }

  /// A count per day, saved as `{"YYYY-MM-DD": count}`.
  static Future<Map<DateTime, int>> _loadDayCounts(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return {};

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final counts = <DateTime, int>{};
      for (final entry in decoded.entries) {
        final date = DateTime.tryParse(entry.key.toString());
        if (date != null && entry.value is int && entry.value > 0) {
          final day = DateTime(date.year, date.month, date.day);
          counts[day] = entry.value as int;
        }
      }
      return counts;
    } catch (_) {
      return {};
    }
  }

  static Future<void> _saveDayCounts(
    String key,
    Map<DateTime, int> counts,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      key,
      jsonEncode({
        for (final entry in counts.entries)
          '${entry.key.year.toString().padLeft(4, '0')}-'
                  '${entry.key.month.toString().padLeft(2, '0')}-'
                  '${entry.key.day.toString().padLeft(2, '0')}':
              entry.value,
      }),
    );
  }

  /// Reviews per day and rating, recorded since ratings were first counted.
  /// Saved as `{"YYYY-MM-DD": {"good": 3, "again": 1}}`.
  static Future<Map<DateTime, Map<SrsRating, int>>>
  loadDailyRatingCounts() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyDailyRatingCounts);
    if (raw == null || raw.isEmpty) return {};

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final counts = <DateTime, Map<SrsRating, int>>{};
      for (final entry in decoded.entries) {
        final date = DateTime.tryParse(entry.key.toString());
        final ratings = ratingCountsFromJson(entry.value);
        if (date != null && ratings.isNotEmpty) {
          counts[DateTime(date.year, date.month, date.day)] = ratings;
        }
      }
      return counts;
    } catch (_) {
      return {};
    }
  }

  static Future<void> saveDailyRatingCounts(
    Map<DateTime, Map<SrsRating, int>> counts,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyDailyRatingCounts,
      jsonEncode({
        for (final entry in counts.entries)
          '${entry.key.year.toString().padLeft(4, '0')}-'
              '${entry.key.month.toString().padLeft(2, '0')}-'
              '${entry.key.day.toString().padLeft(2, '0')}': ratingCountsToJson(
            entry.value,
          ),
      }),
    );
  }

  static Future<List<Sentence>> loadSentences() =>
      PerfLog.time('load.sentences', _loadSentences);

  static Future<List<Sentence>> _loadSentences() async {
    final list = await _readLibrary(_keySentences);
    if (list is! List) return [];
    try {
      return list
          .map((e) => Sentence.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (e) {
      return [];
    }
  }

  static Future<void> saveSentences(List<Sentence> sentences) {
    // Which sentences are saved is taken now; each one's contents when its
    // slice is encoded. The save takes its turn now too (#393).
    final saved = List.of(sentences);
    unawaited(BackupSchedule.noteChange());
    return _inOrder(
      _keySentences,
      () => PerfLog.time('save.sentences', () async {
        final library = await openLibraryStore();
        final text = await _jsonSlices(library)
            .list(saved, (sentence) => sentence.toJson());
        await library.writeRaw(_keySentences, text);
      }),
    );
  }

  /// How long a save encodes the library before letting frames be drawn
  /// (#393).
  static const _saveSlice = Duration(milliseconds: 8);

  /// Encodes in slices when [library] is the database, the web's too; in
  /// one go when it is preferences, as in widget tests.
  static JsonSlices _jsonSlices(LibraryStore library) =>
      JsonSlices(slice: library.inDatabase ? _saveSlice : null);

  /// The save of each library key under way, so that saves of one key,
  /// which take turns with frames, still land in the order they were made.
  static final _libraryWrites = <String, Future<void>>{};

  /// Completes once every save of lessons, shared vocab, sentences and AI
  /// chats started so far has reached the [LibraryStore], so a backup reads
  /// what they saved and a restore is not overwritten by one still encoding.
  static Future<void> librarySaved() =>
      Future.wait(_libraryWrites.values.toList());

  /// Runs [write] after the saves of [key] made before it, when the library
  /// is in its database: those are encoded in slices, so a later save could
  /// otherwise land first. Saves to preferences (widget tests) are encoded
  /// in one go, in the order they are made, and are not queued; a widget
  /// test's save that never finishes would otherwise hold back every save
  /// after it.
  static Future<void> _inOrder(String key, Future<void> Function() write) {
    if (_libraryInPreferences) return write();
    final result = (_libraryWrites[key] ?? Future<void>.value()).then(
      (_) => write(),
    );
    _libraryWrites[key] = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  static Future<List<Lesson>> loadLessons() =>
      PerfLog.time('load.lessons', _loadLessons);

  static Future<List<Lesson>> _loadLessons() async {
    final list = await _readLibrary(_keyLessons);
    if (list is! List) return [];
    final List<Lesson> lessons;
    try {
      lessons = list
          .map((e) => Lesson.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (e) {
      return [];
    }
    final prefs = await SharedPreferences.getInstance();
    await _loadLessonMarkdown(prefs, lessons);
    _bindSharedVocab(await _readLibrary(_keySharedVocab), lessons);
    // The database holds these lessons as they are now, so a review can
    // patch them without a full save first (#484).
    final path = (await openLibraryStore(prefs)).databaseId;
    _savedLessons = path == null ? null : _SavedLessons(path, _toSave(lessons));
    return lessons;
  }

  static Future<void> saveLessons(List<Lesson> lessons) {
    // Which lessons are saved, and which words each holds, are taken now,
    // so a word moved while the save is encoded in slices is neither saved
    // twice nor lost. Their contents are read when their slice is encoded; a
    // change made meanwhile is saved by the save it brings. The save takes
    // its turn now too, so saves land in the order they were made (#393).
    final saved = _toSave(lessons);
    // A review or an edit: one more reason for a backup (#356).
    unawaited(BackupSchedule.noteChange());
    return _inOrder(
      _keyLessons,
      () => PerfLog.time('save.lessons', () => _saveLessons(saved)),
    );
  }

  /// Each of [lessons] with the words it holds now, which a save keeps to.
  static List<_LessonToSave> _toSave(List<Lesson> lessons) => [
    for (final lesson in lessons)
      (lesson: lesson, words: List.of(lesson.vocabularies)),
  ];

  /// What the library database holds of the lessons: what the last full
  /// save wrote, or a load read, while nothing else wrote it since. Null
  /// when that is not known, such as after a restore or a save that
  /// failed, and in preferences (widget tests).
  static _SavedLessons? _savedLessons;

  /// Saves the words with these [wordIds], after a review changed their
  /// cards: their shared part, and their records in each lesson that holds
  /// them, as [saveLessons] would, but nothing else (#484). Saving every
  /// lesson encoded and decoded the whole library, about a second on a
  /// phone with 11,000 words, for each card rated.
  ///
  /// Only these words' contents are saved: a change to anything else, such
  /// as a lesson's title, is saved with [saveLessons]. When the patch can't
  /// be made, all of [lessons] is saved instead: with no full save or load
  /// since the start or a restore, when [lessons] don't hold the same words
  /// in the same places as then (a word added, moved or replaced without a
  /// full save), or with the library in preferences (widget tests).
  static Future<void> saveWords(
    List<Lesson> lessons,
    Iterable<String> wordIds,
  ) {
    if (_libraryInPreferences) return saveLessons(lessons);
    final ids = wordIds.toSet();
    // Taken now, as saveLessons does, in case the patch can't be made.
    final saved = _toSave(lessons);
    unawaited(BackupSchedule.noteChange());
    return _inOrder(
      _keyLessons,
      () => PerfLog.time('save.words', () async {
        if (await _patchWords(lessons, ids)) return;
        await PerfLog.time('save.lessons', () => _saveLessons(saved));
      }),
    );
  }

  /// Writes the records of the words with [ids], with their contents as
  /// they are now, when [lessons] hold the same words in the same places as
  /// [_savedLessons]. Returns false, having written nothing, when it can't.
  static Future<bool> _patchWords(List<Lesson> lessons, Set<String> ids) async {
    final savedLessons = _savedLessons;
    if (savedLessons == null || !savedLessons.holdsAsSaved(lessons)) {
      return false;
    }
    final library = await openLibraryStore();
    if (library.databaseId != savedLessons.path) return false;
    final shared = <String, Object?>{};
    final words = <String, Object?>{};
    for (final id in ids) {
      final places = savedLessons.placesOf(id);
      if (places.isEmpty) return false;
      for (final (:key, :word) in places) {
        words[key] = word.toJson();
      }
      shared[id] = places.first.word.shared.toJson();
    }
    if (shared.isEmpty) return true;
    return library.patchWords(sharedVocab: shared, lessonWords: words);
  }

  static Future<void> _saveLessons(List<_LessonToSave> saved) async {
    // Unknown until this save is written, should it fail half way.
    _savedLessons = null;
    final lessons = [for (final entry in saved) entry.lesson];
    final prefs = await SharedPreferences.getInstance();
    final markdownIds = <String>[];
    if (lessons.any((lesson) => lesson.markdownContent.isNotEmpty) ||
        _storedLessonMarkdownIds.isNotEmpty ||
        prefs.getStringList(_keyLessonMarkdownIds)?.isNotEmpty == true) {
      final store = await LessonMarkdownStore.open(prefs);
      final previousIds = {
        ..._storedLessonMarkdownIds,
        ...?prefs.getStringList(_keyLessonMarkdownIds),
      };
      // Each file is written and flushed on its own, so they are written
      // side by side: one after another, the 65 lessons of a Pleco export
      // took seconds to save on Android (#345).
      final writes = <Future<void>>[];
      for (final lesson in lessons) {
        final markdown = lesson.markdownContent;
        if (markdown.isEmpty) continue;
        markdownIds.add(lesson.id);
        if (_lessonMarkdownCache[lesson.id] == markdown) continue;

        writes.add(
          store.write(lesson.id, markdown).then((_) {
            _lessonMarkdownCache[lesson.id] = markdown;
          }),
        );
      }
      await Future.wait(writes);
      for (final removedId in previousIds.difference(markdownIds.toSet())) {
        await store.delete(removedId);
        _lessonMarkdownCache.remove(removedId);
      }
      _storedLessonMarkdownIds = markdownIds.toSet();
      await prefs.setStringList(_keyLessonMarkdownIds, markdownIds);
    }

    final sharedVocab = <String, VocabItem>{};
    for (final entry in saved) {
      for (final vocab in entry.words) {
        sharedVocab.putIfAbsent(vocab.id, () => vocab);
      }
    }
    final library = await openLibraryStore(prefs);
    final slices = _jsonSlices(library);
    final sharedText = await slices.map(
      sharedVocab.entries.toList(),
      (vocab) => vocab.shared.toJson(),
    );
    final lessonsText = await slices.list(
      saved,
      (entry) => entry.lesson.toJsonWithWords(entry.words),
    );
    await Future.wait([
      library.writeRaw(_keySharedVocab, sharedText),
      library.writeRaw(_keyLessons, lessonsText),
    ]);
    final path = library.databaseId;
    if (path != null) _savedLessons = _SavedLessons(path, saved);
  }

  static void _bindSharedVocab(Object? storedJson, List<Lesson> lessons) {
    var stored = <String, dynamic>{};
    if (storedJson is Map) stored = Map<String, dynamic>.from(storedJson);

    final bound = <String, SharedVocab>{};
    final legacy = <String, List<MapEntry<Lesson, VocabItem>>>{};
    for (final lesson in lessons) {
      for (final vocab in lesson.vocabularies) {
        final existing = bound[vocab.id];
        if (existing != null) {
          vocab.shared = existing;
          continue;
        }
        final json = stored[vocab.id];
        if (json != null) {
          try {
            final shared = SharedVocab.fromJson(
              Map<String, dynamic>.from(json as Map),
            );
            bound[vocab.id] = shared;
            vocab.shared = shared;
            continue;
          } catch (_) {}
        }
        legacy.putIfAbsent(vocab.id, () => []).add(MapEntry(lesson, vocab));
      }
    }

    // No stored record: merge the per-lesson copies (old format).
    for (final group in legacy.values) {
      final base = group.reduce(
        (a, b) => _isMoreProgressed(b.value, a.value) ? b : a,
      );
      final shared = SharedVocab(
        cardTargetToNative: base.value.cardTargetToNative,
        cardNativeToTarget: base.value.cardNativeToTarget,
        readingCards: base.value.shared.readingCards,
      );
      for (final entry in group) {
        for (final field in SharedVocab.detailFields) {
          shared.mergeImport(
            field,
            entry.value.shared.valueOf(field),
            lessonId: entry.key.id,
          );
        }
      }
      for (final entry in group) {
        entry.value.shared = shared;
      }
    }
  }

  static DateTime _lastReviewed(VocabItem v) {
    var latest = DateTime.fromMillisecondsSinceEpoch(0);
    for (final card in v.cards) {
      final at = card.lastReviewed;
      if (at != null && at.isAfter(latest)) latest = at;
    }
    return latest;
  }

  static bool _isMoreProgressed(VocabItem a, VocabItem b) {
    final byDate = _lastReviewed(a).compareTo(_lastReviewed(b));
    if (byDate != 0) return byDate > 0;
    return a.repetitions > b.repetitions;
  }

  static Future<void> _loadLessonMarkdown(
    SharedPreferences prefs,
    List<Lesson> lessons,
  ) async {
    final ids = prefs.getStringList(_keyLessonMarkdownIds) ?? const [];
    if (ids.isEmpty) {
      _storedLessonMarkdownIds = {};
      return;
    }

    final store = await LessonMarkdownStore.open(prefs);
    final lessonsById = {for (final lesson in lessons) lesson.id: lesson};
    for (final id in ids) {
      final lesson = lessonsById[id];
      if (lesson == null) continue;
      final markdown = await store.read(id);
      if (markdown == null) {
        debugPrint(
          'Markdown content for lesson "$id" is missing from storage.',
        );
        continue;
      }
      lesson.markdownContent = markdown;
      _lessonMarkdownCache[id] = markdown;
    }
    _storedLessonMarkdownIds = ids.toSet();
  }

  static Future<void> _migrateLegacyWindowsPreferences(
    SharedPreferences prefs,
  ) async {
    if (kIsWeb ||
        !Platform.isWindows ||
        prefs.getBool(_keyWindowsMigration) == true) {
      return;
    }

    final roamingPath = Platform.environment['APPDATA'];
    if (roamingPath == null || roamingPath.isEmpty) return;

    final legacyFile = File(
      '$roamingPath${Platform.pathSeparator}com.example${Platform.pathSeparator}'
      'lingua_srs${Platform.pathSeparator}shared_preferences.json',
    );
    if (!await legacyFile.exists()) {
      await prefs.setBool(_keyWindowsMigration, true);
      return;
    }

    final Object? decodedLegacyStore;
    try {
      decodedLegacyStore = jsonDecode(await legacyFile.readAsString());
    } on FormatException catch (error) {
      debugPrint('Legacy LinguaSRS preferences could not be decoded: $error');
      return;
    }
    if (decodedLegacyStore is! Map) {
      debugPrint(
        'Legacy LinguaSRS preferences have an invalid format; migration was skipped.',
      );
      return;
    }
    await _migrateLegacyWindowsStore(
      prefs,
      Map<String, dynamic>.from(decodedLegacyStore),
    );
  }

  /// The part of the Windows migration after the old preferences file was
  /// read, which tests can run on any platform.
  @visibleForTesting
  static Future<void> migrateLegacyWindowsStoreForTesting(
    Map<String, dynamic> legacyStore,
  ) async => _migrateLegacyWindowsStore(
    await SharedPreferences.getInstance(),
    legacyStore,
  );

  /// Copies the lessons, sentences and autoplay setting from [legacyStore],
  /// the previous Windows app's preferences, unless this one already has a
  /// library.
  static Future<void> _migrateLegacyWindowsStore(
    SharedPreferences prefs,
    Map<String, dynamic> legacyStore,
  ) async {
    final legacyLessons = legacyStore['flutter.$_keyLessons'];
    final legacySentences = legacyStore['flutter.$_keySentences'];
    if (legacyLessons is! String ||
        legacySentences is! String ||
        !_isValidStoredLessonData(legacyLessons, legacySentences)) {
      debugPrint(
        'Legacy LinguaSRS preferences were found but are invalid; migration was skipped.',
      );
      return;
    }

    final library = await openLibraryStore(prefs);
    final currentLessons = await library.readRaw(_keyLessons);
    final currentSentences = await library.readRaw(_keySentences);
    final currentStoreIsEmpty =
        currentLessons == null && currentSentences == null;

    if (!currentStoreIsEmpty) {
      await prefs.setBool(_keyWindowsMigration, true);
      debugPrint(
        'Existing LinguaSRS preferences were preserved; legacy migration was not needed.',
      );
      return;
    }

    await library.writeRaw(_keyLessons, legacyLessons);
    await library.writeRaw(_keySentences, legacySentences);
    final legacyAutoplay = legacyStore['flutter.$_keyAutoplay'];
    if (legacyAutoplay is bool) {
      await prefs.setBool(_keyAutoplay, legacyAutoplay);
    }
    await prefs.setBool(_keyWindowsMigration, true);
    debugPrint(
      'Migrated LinguaSRS preferences from the previous Windows app data directory.',
    );
  }

  static bool _isValidStoredLessonData(
    String lessonsJson,
    String sentencesJson,
  ) {
    try {
      final lessonsData = jsonDecode(lessonsJson);
      final sentencesData = jsonDecode(sentencesJson);
      if (lessonsData is! List || sentencesData is! List) return false;

      for (final lessonData in lessonsData) {
        Lesson.fromJson(Map<String, dynamic>.from(lessonData as Map));
      }
      for (final sentenceData in sentencesData) {
        Sentence.fromJson(Map<String, dynamic>.from(sentenceData as Map));
      }
      return true;
    } on FormatException {
      return false;
    } on TypeError {
      return false;
    }
  }
}

/// A lesson and the words it held when a save began (#393).
typedef _LessonToSave = ({Lesson lesson, List<VocabItem> words});

/// A word's record in the library database: its [key], and the [word]
/// saved in it.
typedef _WordPlace = ({String key, VocabItem word});

/// The lessons as the library database at [path] holds them, after a full
/// save or a load: which word is in which record, so that
/// [StorageService.saveWords] writes the records of a word and no others
/// (#484).
class _SavedLessons {
  _SavedLessons(this.path, List<_LessonToSave> lessons)
    : _keys = LibraryStore.lessonRecordKeys([
        for (final entry in lessons) entry.lesson.id,
      ]),
      _lessons = lessons;

  final String path;
  final List<String> _keys;
  final List<_LessonToSave> _lessons;

  /// Each word's records, by its id: built the first time it is asked for,
  /// not on every full save.
  late final Map<String, List<_WordPlace>> _places = () {
    final places = <String, List<_WordPlace>>{};
    for (var i = 0; i < _lessons.length; i++) {
      final words = _lessons[i].words;
      for (var j = 0; j < words.length; j++) {
        places.putIfAbsent(words[j].id, () => []).add((
          key: LibraryStore.lessonWordKey(_keys[i], j),
          word: words[j],
        ));
      }
    }
    return places;
  }();

  /// Whether [lessons] are the lessons saved, holding the words saved in
  /// the same places: the same objects, so a word added, removed, moved or
  /// replaced since, without a full save, is noticed. It goes over every
  /// word, which takes well under a millisecond for 11,000.
  bool holdsAsSaved(List<Lesson> lessons) {
    if (lessons.length != _lessons.length) return false;
    for (var i = 0; i < lessons.length; i++) {
      final (:lesson, :words) = _lessons[i];
      if (!identical(lessons[i], lesson)) return false;
      final now = lesson.vocabularies;
      if (now.length != words.length) return false;
      for (var j = 0; j < now.length; j++) {
        if (!identical(now[j], words[j])) return false;
      }
    }
    return true;
  }

  /// The records of the word with [id]; none when no lesson held it.
  List<_WordPlace> placesOf(String id) => _places[id] ?? const [];
}

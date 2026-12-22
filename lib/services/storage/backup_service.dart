/// Versioned local data backup and restore.
library;

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../models/ai_discussion_message.dart';
import '../../models/lesson.dart';
import '../../models/sentence.dart';
import '../../models/shared_vocab.dart';
import '../../models/vocab_merge_record.dart';
import '../../models/vocab_split_record.dart';
import '../lesson/lesson_markdown_store.dart';
import '../perf_log.dart';
import '../ai/question_log_store.dart';
import '../study/review_log_store.dart';
import '../sync/sync_state_store.dart';
import '../update/update_check.dart';
import 'backup_schedule.dart';
import 'library_store.dart';
import 'storage_service.dart';

class BackupService {
  static const _format = 'lingua_srs_backup';
  static const _version = 1;
  static const _keyPrefix = 'lingua_srs_';
  static const _keyDeepSeekApiKey = 'lingua_srs_deepseek_api_key';
  static const _keySyncPairing = 'lingua_srs_sync_pairing';
  // The sync state has a file of its own, which backups never read; this is
  // where it was kept before, and where it is kept on the web.
  static const _keySyncState = SyncStateStore.prefsKey;
  static const _keySyncLastSyncedAt = 'lingua_srs_sync_last_synced_at';

  /// Secrets and sync state that stay on the device: never written to a
  /// backup, and left alone by a restore.
  static const _deviceOnlyKeys = {
    _keyDeepSeekApiKey,
    _keySyncPairing,
    _keySyncState,
    _keySyncLastSyncedAt,
    // When this device last backed up, and its backup folder (#356).
    BackupSchedule.prefsKey,
    // The update check's state and setting (#355).
    UpdateCheck.prefsKey,
  };
  static const _keyLessonMarkdownIds = 'lingua_srs_lesson_markdown_ids';
  // The review log has a file of its own; a backup carries it under the name
  // of the preference that held it, as a JSON list, so older backups restore
  // as they are.
  static const _keyReviewLog = ReviewLogStore.prefsKey;
  // The question-offer log (#340) too, under its web preference's name.
  static const _keyQuestionLog = QuestionLogStore.prefsKey;
  static const _stringPreferenceKeys = {
    'lingua_srs_lessons',
    'lingua_srs_imported_markdown_sources',
    'lingua_srs_sentences',
    'lingua_srs_shared_vocab',
    'lingua_srs_vocab_merge_history',
    'lingua_srs_vocab_split_history',
    'lingua_srs_ai_discussions',
    'lingua_srs_typed_questions',
    _keyReviewLog,
    _keyQuestionLog,
    'lingua_srs_suggested_question_taps',
    'lingua_srs_seen_sentences',
    'lingua_srs_lesson_hierarchy_order',
    'lingua_srs_lesson_folder_expansion',
  };
  static const _stringListPreferenceKeys = {
    _keyLessonMarkdownIds,
    'lingua_srs_pronunciation',
    'lingua_srs_review_timestamps_24h',
  };

  static Future<String> createBackup() => PerfLog.time(
    'backup',
    _createBackup,
    always: true,
    detail: (backup) => {'chars': backup.length},
  );

  static Future<String> _createBackup() async {
    final prefs = await SharedPreferences.getInstance();
    final preferences = <String, Object>{};
    for (final key in prefs.getKeys()) {
      if (!key.startsWith(_keyPrefix) || _deviceOnlyKeys.contains(key)) {
        continue;
      }
      final value = prefs.get(key);
      if (!_isSupportedPreference(value)) {
        throw StateError('Unsupported preference value for "$key".');
      }
      preferences[key] = value is List ? List<String>.from(value) : value!;
    }

    // Lessons, shared vocab, sentences and AI chats have a database of their
    // own; a backup carries them under the names of the preferences that
    // held them, as the saves started so far left them.
    await StorageService.librarySaved();
    final library = await StorageService.openLibraryStore(prefs);
    for (final key in LibraryStore.keys) {
      final raw = await library.readRaw(key);
      if (raw == null) {
        preferences.remove(key);
      } else {
        preferences[key] = raw;
      }
    }

    final reviewLog = await (await StorageService.openReviewLogStore(prefs))
        .read();
    if (reviewLog.isEmpty) {
      preferences.remove(_keyReviewLog);
    } else {
      preferences[_keyReviewLog] = jsonEncode([
        for (final entry in reviewLog) entry.toJson(),
      ]);
    }

    final questionLog = await (await StorageService.openQuestionLogStore(prefs))
        .read();
    if (questionLog.isEmpty) {
      preferences.remove(_keyQuestionLog);
    } else {
      preferences[_keyQuestionLog] = jsonEncode([
        for (final entry in questionLog) entry.toJson(),
      ]);
    }

    final store = await LessonMarkdownStore.open(prefs);
    final lessonMarkdown = <String, String>{};
    final markdownIds =
        (preferences[_keyLessonMarkdownIds] as List<String>?) ?? const [];
    for (final id in markdownIds) {
      final markdown = await store.read(id);
      if (markdown != null) lessonMarkdown[id] = markdown;
    }
    preferences[_keyLessonMarkdownIds] = lessonMarkdown.keys.toList();

    return jsonEncode({
      'format': _format,
      'version': _version,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'preferences': preferences,
      'lessonMarkdown': lessonMarkdown,
    });
  }

  static Future<void> restoreBackup(String backup) => PerfLog.time(
    'restore',
    () => _restoreBackup(backup),
    always: true,
    detail: (_) => {'chars': backup.length},
  );

  static Future<void> _restoreBackup(String backup) async {
    final decoded = jsonDecode(backup);
    if (decoded is! Map ||
        decoded['format'] != _format ||
        decoded['version'] != _version ||
        decoded['preferences'] is! Map ||
        decoded['lessonMarkdown'] is! Map) {
      throw const FormatException('Unsupported LinguaSRS backup.');
    }

    final preferences = Map<String, dynamic>.from(
      decoded['preferences'] as Map,
    );
    final lessonMarkdown = Map<String, dynamic>.from(
      decoded['lessonMarkdown'] as Map,
    );
    if (preferences.entries.any(
          (entry) =>
              !entry.key.startsWith(_keyPrefix) ||
              _deviceOnlyKeys.contains(entry.key) ||
              !_isValidPreference(entry.key, entry.value),
        ) ||
        lessonMarkdown.entries.any((entry) => entry.value is! String)) {
      throw const FormatException('Invalid LinguaSRS backup data.');
    }
    for (final entry in preferences.entries.toList()) {
      if (entry.value is List) {
        preferences[entry.key] = (entry.value as List).cast<String>().toList();
      }
    }

    final markdownIds =
        (preferences[_keyLessonMarkdownIds] as List<String>?) ?? const [];
    if (lessonMarkdown.keys
            .toSet()
            .difference(markdownIds.toSet())
            .isNotEmpty ||
        markdownIds
            .toSet()
            .difference(lessonMarkdown.keys.toSet())
            .isNotEmpty) {
      throw const FormatException('Invalid lesson Markdown in backup.');
    }
    _validateStoredData(preferences);

    final prefs = await SharedPreferences.getInstance();
    final previousMarkdownIds =
        prefs.getStringList(_keyLessonMarkdownIds) ?? const [];
    final store = await LessonMarkdownStore.open(prefs);
    for (final entry in lessonMarkdown.entries) {
      await store.write(entry.key, entry.value as String);
    }
    for (final id in previousMarkdownIds.toSet().difference(
      markdownIds.toSet(),
    )) {
      await store.delete(id);
    }

    for (final key in prefs.getKeys()) {
      if (key.startsWith(_keyPrefix) && !_deviceOnlyKeys.contains(key)) {
        await prefs.remove(key);
      }
    }
    // A save still encoding would land over the restored library.
    await StorageService.librarySaved();
    // A review saved from now on must not patch the restored library.
    StorageService.forgetSavedLessons();
    final library = await StorageService.openLibraryStore(prefs);
    for (final key in LibraryStore.keys) {
      final value = preferences.remove(key);
      if (value is String) {
        await library.writeRaw(key, value);
      } else {
        await library.remove(key);
      }
    }
    // Nor may one by a save that landed while it was restored.
    StorageService.forgetSavedLessons();
    final reviewLog = preferences.remove(_keyReviewLog);
    final reviewLogStore = await StorageService.openReviewLogStore(prefs);
    if (reviewLog is String) {
      await reviewLogStore.write(
        StorageService.parseReviewLog(jsonDecode(reviewLog)),
      );
    } else {
      await reviewLogStore.clear();
    }
    final questionLog = preferences.remove(_keyQuestionLog);
    final questionLogStore = await StorageService.openQuestionLogStore(prefs);
    if (questionLog is String) {
      await questionLogStore.write(
        StorageService.parseQuestionLog(jsonDecode(questionLog)),
      );
    } else {
      await questionLogStore.clear();
    }
    for (final entry in preferences.entries) {
      final value = entry.value;
      if (value is String) {
        await prefs.setString(entry.key, value);
      } else if (value is bool) {
        await prefs.setBool(entry.key, value);
      } else if (value is int) {
        await prefs.setInt(entry.key, value);
      } else if (value is double) {
        await prefs.setDouble(entry.key, value);
      } else if (value is List<String>) {
        await prefs.setStringList(entry.key, value);
      }
    }
    StorageService.resetLessonMarkdownCache();
  }

  static void _validateStoredData(Map<String, dynamic> preferences) {
    try {
      final lessons = _decodePreference(preferences, 'lingua_srs_lessons');
      if (lessons != null) {
        if (lessons is! List) throw const FormatException();
        for (final lesson in lessons) {
          Lesson.fromJson(Map<String, dynamic>.from(lesson as Map));
        }
      }
      final sentences = _decodePreference(preferences, 'lingua_srs_sentences');
      if (sentences != null) {
        if (sentences is! List) throw const FormatException();
        for (final sentence in sentences) {
          Sentence.fromJson(Map<String, dynamic>.from(sentence as Map));
        }
      }

      final importedSources = _decodePreference(
        preferences,
        'lingua_srs_imported_markdown_sources',
      );
      if (importedSources != null &&
          (importedSources is! Map ||
              importedSources.values.any((value) => value is! String))) {
        throw const FormatException();
      }

      final sharedVocab = _decodePreference(
        preferences,
        'lingua_srs_shared_vocab',
      );
      if (sharedVocab != null) {
        if (sharedVocab is! Map) throw const FormatException();
        for (final shared in sharedVocab.values) {
          SharedVocab.fromJson(Map<String, dynamic>.from(shared as Map));
        }
      }

      final mergeHistory = _decodePreference(
        preferences,
        'lingua_srs_vocab_merge_history',
      );
      if (mergeHistory != null) {
        if (mergeHistory is! List) throw const FormatException();
        for (final record in mergeHistory) {
          VocabMergeRecord.fromJson(Map<String, dynamic>.from(record as Map));
        }
      }

      final splitHistory = _decodePreference(
        preferences,
        'lingua_srs_vocab_split_history',
      );
      if (splitHistory != null) {
        if (splitHistory is! List) throw const FormatException();
        for (final record in splitHistory) {
          VocabSplitRecord.fromJson(Map<String, dynamic>.from(record as Map));
        }
      }

      final discussions = _decodePreference(
        preferences,
        'lingua_srs_ai_discussions',
      );
      if (discussions != null) {
        if (discussions is! Map) throw const FormatException();
        for (final messages in discussions.values) {
          if (messages is! List) throw const FormatException();
          for (final message in messages) {
            AiDiscussionMessage.fromJson(
              Map<String, dynamic>.from(message as Map),
            );
          }
        }
      }

      final typedQuestions = _decodePreference(
        preferences,
        'lingua_srs_typed_questions',
      );
      if (typedQuestions != null) {
        StorageService.parseTypedQuestions(typedQuestions);
      }

      final reviewLog = _decodePreference(preferences, _keyReviewLog);
      if (reviewLog != null) StorageService.parseReviewLog(reviewLog);
      final questionLog = _decodePreference(preferences, _keyQuestionLog);
      if (questionLog != null) StorageService.parseQuestionLog(questionLog);
      final suggestedQuestionTaps = _decodePreference(
        preferences,
        'lingua_srs_suggested_question_taps',
      );
      if (suggestedQuestionTaps != null) {
        StorageService.parseSuggestedQuestionTaps(suggestedQuestionTaps);
      }

      final seenSentences = _decodePreference(
        preferences,
        'lingua_srs_seen_sentences',
      );
      if (seenSentences != null) {
        StorageService.parseSeenSentences(seenSentences);
      }

      final hierarchyOrder = _decodePreference(
        preferences,
        'lingua_srs_lesson_hierarchy_order',
      );
      if (hierarchyOrder != null &&
          (hierarchyOrder is! Map ||
              hierarchyOrder.values.any((value) => value is! int))) {
        throw const FormatException();
      }

      final folderExpansion = _decodePreference(
        preferences,
        'lingua_srs_lesson_folder_expansion',
      );
      if (folderExpansion != null &&
          (folderExpansion is! Map ||
              folderExpansion.values.any((value) => value is! bool))) {
        throw const FormatException();
      }
    } catch (_) {
      throw const FormatException('Invalid app data in backup.');
    }
  }

  static Object? _decodePreference(
    Map<String, dynamic> preferences,
    String key,
  ) {
    final value = preferences[key];
    return value == null ? null : jsonDecode(value as String);
  }

  static bool _isValidPreference(String key, Object? value) {
    if (!_isSupportedPreference(value)) return false;
    if (_stringPreferenceKeys.contains(key)) return value is String;
    if (_stringListPreferenceKeys.contains(key)) {
      return value is List && value.every((item) => item is String);
    }
    if (key == 'lingua_srs_max_reviews_24h' ||
        key == 'lingua_srs_max_new_cards_24h') {
      return value is int;
    }
    if (key == 'lingua_srs_autoplay' ||
        key == 'lingua_srs_show_ai' ||
        key == 'lingua_srs_windows_legacy_migration_complete') {
      return value is bool;
    }
    return true;
  }

  static bool _isSupportedPreference(Object? value) =>
      value is String ||
      value is bool ||
      value is int ||
      value is double ||
      (value is List && value.every((item) => item is String));
}

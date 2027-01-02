/// AppProvider: state management; startup, saving, and the area mixins below.
library;

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../languages/han_locale.dart';
import '../languages/language_support.dart';
import '../languages/reading_style.dart';
import '../languages/word_characters.dart';
import '../models/ai_discussion_message.dart';
import '../models/lesson.dart';
import '../models/seen_sentence.dart';
import '../models/sentence.dart';
import '../models/shared_vocab.dart';
import '../models/srs_card.dart';
import '../models/question_offer_entry.dart';
import '../models/review_log_entry.dart';
import '../models/suggested_question_tap.dart';
import '../models/typed_question.dart';
import '../models/vocab_item.dart';
import '../models/vocab_merge_record.dart';
import '../models/vocab_split_record.dart';
import '../services/ai/ai_discussion_search.dart';
import '../services/ai/ai_question_suggestions.dart';
import '../services/ai/deepseek_service.dart';
import '../languages/korean/hangul_text.dart';
import '../services/study/language_activity.dart';
import '../services/ai/lesson_ai_prompt.dart';
import '../services/ai/new_word_suggestions.dart';
import '../services/ai/question_log.dart';
import '../services/ai/split_update_suggestions.dart';
import '../services/lesson/import_duplicates.dart';
import '../services/lesson/lesson_file_update.dart';
import '../services/lesson/lesson_regroup.dart';
import '../services/lesson/lesson_word_match.dart';
import '../services/study/imported_review.dart';
import '../services/study/new_card_lesson.dart';
import '../services/study/new_card_quota.dart';
import '../services/study/review_limit.dart';
import '../services/study/review_log.dart';
import '../services/study/srs_service.dart';
import '../services/storage/backup_folder.dart';
import '../services/storage/backup_schedule.dart';
import '../services/storage/backup_service.dart';
import '../services/storage/leftover_data.dart';
import '../services/storage/storage_service.dart';
import '../services/study/study_queue_order.dart';
import '../services/study/word_readiness.dart';
import '../services/study/word_use.dart';
import '../services/sync/sync_account_service.dart';
import '../services/update/update_check.dart';
import '../services/sync/sync_apply.dart';
import '../services/sync/sync_client.dart';
import '../services/sync/sync_engine.dart';
import '../services/sync/sync_error_text.dart';
import '../services/sync/sync_pairing.dart';
import '../services/sync/sync_record_cipher.dart';
import '../services/sync/sync_records.dart';
import '../services/ai/suggested_question_taps.dart';
import '../services/ai/typed_questions.dart';
import '../services/ai/vocab_ai_service.dart';
import '../services/fallback_fonts.dart';
import '../services/han_fonts.dart';
import '../services/lesson/vocabulary_section_move.dart';
import '../services/perf_log.dart';
import '../services/web_demo.dart';
import '../services/yaml_parser_service.dart';

part 'app_provider/state.dart';
part 'app_provider/languages.dart';
part 'app_provider/activity.dart';
part 'app_provider/settings.dart';
part 'app_provider/study.dart';
part 'app_provider/merge.dart';
part 'app_provider/split.dart';
part 'app_provider/sync.dart';
part 'app_provider/ai_discussions.dart';
part 'app_provider/sentences.dart';
part 'app_provider/import.dart';
part 'app_provider/import_merge.dart';
part 'app_provider/vocab.dart';
part 'app_provider/ai.dart';
part 'app_provider/lessons.dart';
part 'app_provider/regroup.dart';
part 'app_provider/cleanup.dart';
part 'app_provider/characters.dart';
part 'app_provider/backup.dart';
part 'app_provider/update.dart';

class StudyCardItem {
  final VocabItem vocab;
  final SrsCard card;
  final Lesson lesson;
  final Sentence? Function()? _sentenceResolver;
  Sentence? _sentence;
  bool _sentenceResolved;

  StudyCardItem({
    required this.vocab,
    required this.card,
    required this.lesson,
    Sentence? sentence,
    Sentence? Function()? sentenceResolver,
  }) : _sentence = sentence, // ignore: prefer_initializing_formals
       _sentenceResolver = sentenceResolver,
       _sentenceResolved = sentenceResolver == null;

  /// Resolved lazily so building a large queue doesn't scan sentences per card.
  Sentence? get sentence {
    if (!_sentenceResolved) {
      _sentence = _sentenceResolver!();
      _sentenceResolved = true;
    }
    return _sentence;
  }

  set sentence(Sentence? value) {
    _sentence = value;
    _sentenceResolved = true;
  }

  bool get isTargetToNative => card.direction == CardDirection.targetToNative;
}

/// A review left for the lesson list with something done in it, which Undo
/// there reopens as it was left. The study view keeps its session in it.
abstract interface class LeftReview {
  /// When the review was left.
  DateTime get leftAt;

  /// Every card the session holds, in its queue or in its undo history.
  Iterable<SrsCard> get cards;

  /// The language studied ([Lesson.languageKey]): Undo on the lesson list
  /// offers the review only while that language is shown.
  String get language;

  /// The kind of session, as Undo names it: review, Recent Mistakes, cram,
  /// Learn New Words or preview.
  String get kind;
}

/// Where a pronunciation line can be shown. Each target has its own
/// romanization and IPA switches (sentences are usually left off).
enum PronunciationTarget {
  vocabulary('Vocabulary'),
  sentence('Sentence');

  const PronunciationTarget(this.label);
  final String label;
}

class AppProvider extends _AppProviderState
    with
        _LanguagesArea,
        _ActivityArea,
        _SettingsArea,
        _StudyArea,
        _MergeArea,
        _SplitArea,
        _SyncArea,
        _AiDiscussionsArea,
        _SentencesArea,
        _ImportArea,
        _ImportMergeArea,
        _VocabArea,
        _AiArea,
        _LessonsArea,
        _RegroupArea,
        _CleanupArea,
        _CharactersArea,
        _BackupArea,
        _UpdateArea {
  AppProvider() {
    init();
  }

  Future<void> init() => PerfLog.time(
    'load',
    _init,
    always: true,
    detail: (_) => {
      'lessons': _lessons.length,
      'words': _lessons.fold<int>(0, (sum, l) => sum + l.vocabularies.length),
      'sentences': _sentences.length,
    },
  );

  Future<void> _init() async {
    _isLoading = true;
    notifyListeners();

    // Let the first frame render before heavy storage work starts.
    await Future<void>.delayed(Duration.zero);

    final results = await (
      StorageService.loadAutoplay(),
      StorageService.loadDeepSeekApiKey(),
      StorageService.loadAiDiscussions(),
      StorageService.loadMaxReviews24h(),
      StorageService.loadReviewTimestamps(),
      StorageService.loadLessonHierarchyOrder(),
      StorageService.loadLessonFolderExpansion(),
      StorageService.loadPronunciationOptions(),
      StorageService.loadMaxNewCards24h(),
    ).wait;
    _autoplayAudio = results.$1;
    _apiKeyRemembered = results.$2.isNotEmpty;
    // A restore loads everything again: a key the web demo keeps only in this
    // tab isn't in storage, and stays (#632).
    if (_apiKeyRemembered || !WebDemo.enabled) _deepSeekApiKey = results.$2;
    _syncPairing = await StorageService.loadSyncPairing();
    _lastSyncedAt = await StorageService.loadLastSyncedAt();
    _mergeHistory = await StorageService.loadMergeHistory();
    _splitHistory = await StorageService.loadSplitHistory();
    _lastReviewLeftAt = _latestByKey(
      await StorageService.loadLastReviewLeftAt(),
    );
    _aiDiscussions = results.$3;
    _maxReviews24h = results.$4;
    _reviewTimestamps = results.$5;
    _lessonHierarchyOrder = _composedKeys(results.$6);
    _lessonFolderExpansion = _composedKeys(results.$7);
    _pronunciationOptions = results.$8;
    _maxNewCards24h = results.$9;
    // Records only have `.wait` up to nine fields, so this loads on its own.
    _showAi = await StorageService.loadShowAi();
    _kanaInput = await StorageService.loadKanaInput();
    _aiInstructions = await StorageService.loadAiInstructions();
    _languageAiInstructions = _currentInstructions(
      await StorageService.loadLanguageAiInstructions(),
    );
    _pickedLanguage = _currentKey(await StorageService.loadActiveLanguage());
    _languageMaxReviews24h = _currentLimits(
      await StorageService.loadLanguageMaxReviews24h(),
    );
    _languageMaxNewCards24h = _currentLimits(
      await StorageService.loadLanguageMaxNewCards24h(),
    );
    _readingStyles = _currentReadingStyles(
      await StorageService.loadReadingStyles(),
    );
    _typedQuestions = await StorageService.loadTypedQuestions();
    await BackupSchedule.load();
    await UpdateCheck.load();
    _reviewLog = await StorageService.loadReviewLog();
    _suggestedQuestionTaps = await StorageService.loadSuggestedQuestionTaps();
    _dailyReviewCounts = await StorageService.loadDailyReviewCounts();
    _dailyRatingCounts = await StorageService.loadDailyRatingCounts();
    _dailyNewCardCounts = await StorageService.loadDailyNewCardCounts();
    _remoteActivity = await StorageService.loadSyncRemoteActivity();
    _languageActivity = (await StorageService.loadLanguageActivity()).rekeyed(
      Lesson.languageKeyOf,
    );
    _activityRestLanguage = _currentKey(
      await StorageService.loadActivityRestLanguage(),
    );
    await _settleActivityRestLanguage();
    _newCardLessons = {
      for (final entry in (await StorageService.loadNewCardLessons()).entries)
        Lesson.languageKeyOf(entry.key): entry.value,
    };
    _seenSentences = {};
    for (final MapEntry(:key, :value)
        in (await StorageService.loadSeenSentences()).entries) {
      final seen = _seenSentences.putIfAbsent(
        Lesson.languageKeyOf(key),
        () => {},
      );
      for (final MapEntry(key: id, value: record) in value.entries) {
        seen[id] = seen[id]?.joinedWith(record) ?? record;
      }
    }
    _lessons = await StorageService.loadLessons();
    // Before anything saves lessons, which would count as a change today.
    await BackupSchedule.settleFirstStart(hasLessons: _lessons.isNotEmpty);
    if (_dailyReviewCounts.isEmpty && _backfillDailyReviewCounts()) {
      await StorageService.saveDailyReviewCounts(_dailyReviewCounts);
    }
    // Loaded after lessons because a fresh debug install seeds sentences there.
    _sentences = await StorageService.loadSentences();
    // Before canonicalizing: duplicates merge into one sentence, and each word
    // must have taken its own `**` marking by then.
    final splitEmphasis = _splitSentenceEmphasis();
    final canonicalized = _canonicalizeSentencePool();
    final deduped = _dedupeSentenceLinks();
    final merged = _mergeSameVirtualPathLessons();
    if (splitEmphasis || canonicalized || deduped || merged.lessons) {
      await StorageService.saveSentences(_sentences);
      await StorageService.saveLessons(_lessons);
    }
    // Before linking shared progress: a character moved off a word's id
    // must not be linked back to it (#211).
    final idsBefore = _currentVocabIds();
    if (_migrateCharacterEntries()) {
      await _followVocabIdChanges(idsBefore);
      await StorageService.saveLessons(_lessons);
    }
    _linkSharedVocabProgress();
    await _clearRomanizedReadingsOnce();
    await _guessNewCardLessonsOnce();
    if (_canonicalizeAiDiscussions() || merged.chats) {
      await StorageService.saveAiDiscussions(_aiDiscussions);
    }

    final samples = await WebDemo.samplesToAdd(hasLessons: _lessons.isNotEmpty);
    if (samples.isNotEmpty) await _addDemoSamples(samples);
    if (await WebDemo.needsAiNotes()) await _noteDemoSamples();
    // After the samples, whose languages a first visit's link may name.
    await _openLinkedLanguage();

    if (_lessons.isNotEmpty) {
      _selectedLessonId = _lessons.first.id;
    }
    // Here rather than at the first lookup, which a review makes as it
    // opens, in the frame that shows it (#403).
    _indexSentences();
    // Sentences deleted since; the next save leaves them out.
    for (final seen in _seenSentences.values) {
      seen.removeWhere((id, _) => _indexedSentence(id) == null);
    }
    // On the web, with the spinner still up: else Korean and Chinese text
    // shows as tofu until its fonts arrive. Each Han language's own font
    // first, so Flutter's fallback isn't asked for the characters it has
    // (#474). Only the language shown is waited for.
    final shown = _isEveryLanguage(activeLanguage) ? null : activeLanguage;
    await HanFonts.load(_hanTextsByLanguage(only: shown))
        .timeout(HanFonts.timeout, onTimeout: () {});
    await FallbackFonts.preload(
      shown == null ? _libraryTexts() : _textsOf(shown, withTranslations: true),
    );

    _isLoading = false;
    notifyListeners();
    if (shown != null) unawaited(_loadOtherLanguagesFonts());
    // At most once a day, on Android only; a failure is silent.
    unawaited(checkForUpdate());
  }

  /// Loads, on the web, the fonts of the languages that aren't shown once the
  /// app is open, so they are there by the time one is switched to. Switched
  /// to sooner, its text shows as tofu until they arrive.
  Future<void> _loadOtherLanguagesFonts() async {
    if (!HanFonts.enabled && !FallbackFonts.enabled) return;
    await HanFonts.load(_hanTextsByLanguage());
    await FallbackFonts.preload(_libraryTexts());
  }

  /// The library's text, for [FallbackFonts.preload]: made only as it is
  /// read, which off the web it isn't.
  Iterable<String> _libraryTexts() sync* {
    for (final lesson in _lessons) {
      yield jsonEncode(lesson.toJson());
    }
    for (final sentence in _sentences) {
      yield sentence.targetText;
      yield sentence.translationText;
      yield sentence.notes;
    }
  }

  /// The text of the language [key], a [Lesson.languageKey]: its lessons,
  /// and the sentences of its Sentence Pool. Made only as it is read.
  Iterable<String> _textsOf(String key, {bool withTranslations = false}) sync* {
    for (final lesson in _lessons) {
      if (lesson.languageKey == key) yield jsonEncode(lesson.toJson());
    }
    final code = Lesson.languageCodeOf(key);
    final languageOf = _sentenceLanguages({
      for (final language in languages) Lesson.languageCodeOf(language),
    });
    for (final sentence in _sentences) {
      if (languageOf[sentence.id] != code) continue;
      yield sentence.targetText;
      if (withTranslations) yield sentence.translationText;
      yield sentence.notes;
    }
  }

  /// The text of each language written with Han characters ([_textsOf]), by
  /// [Lesson.languageKey], for [HanFonts.load]; that of [only] alone when
  /// given.
  Map<String, Iterable<String>> _hanTextsByLanguage({String? only}) => {
    for (final key in languages)
      if (HanLocale.of(key) != null && (only == null || key == only))
        key: _textsOf(key),
  };

  /// Adds the web demo's sample lessons ([WebDemo.samplesToAdd]): all of
  /// them on a first visit, and later the ones new since the last visit. If
  /// they cannot be read, the demo opens without them.
  Future<void> _addDemoSamples(
    List<({String asset, String folder})> samples,
  ) async {
    try {
      final hadLessons = _lessons.isNotEmpty;
      final language = activeLanguage;
      final lessons = await importParsedLessons(
        await WebDemo.loadSamples(null, samples),
      );
      // Importing shows the language of the last sample. A first visit
      // opens on the first sample's; a returning visitor stays on theirs.
      final open = hadLessons ? language : lessons.firstOrNull?.languageKey;
      if (open != null && open.isNotEmpty) await setActiveLanguage(open);
      await WebDemo.markSamplesAdded(samples);
    } catch (error) {
      debugPrint('Could not add the demo lessons: $error');
    }
  }

  /// Shows the language the web demo's address asks for
  /// ([WebDemo.linkedLanguage]), and takes it out of the address once it is
  /// saved. If it can't be saved, the demo opens all the same.
  Future<void> _openLinkedLanguage() async {
    final linked = WebDemo.linkedLanguage(languages);
    if (linked == null) return;
    try {
      await setActiveLanguage(linked);
      WebDemo.clearLinkedLanguage();
    } catch (error) {
      debugPrint('Could not keep the language of the link: $error');
    }
  }

  /// Puts [WebDemo.aiNote] in the samples a returning visitor got before they
  /// had it. If it fails, the next visit tries again.
  Future<void> _noteDemoSamples() async {
    try {
      if (_lessons.isNotEmpty) {
        final samples = await WebDemo.loadSamples();
        if (WebDemo.addAiNotes(_lessons, samples.map((s) => s.lesson))) {
          await StorageService.saveLessons(_lessons);
        }
      }
      await WebDemo.markAiNoted();
    } catch (error) {
      debugPrint('Could not note the demo lessons: $error');
    }
  }

  /// The part of speech [item] is grouped by when a queue is interleaved.
  static String posKeyOf(StudyCardItem item) {
    final pos = item.vocab.pos.trim().toLowerCase();
    return pos.isEmpty ? 'general' : pos;
  }

  @override
  Future<void> saveState() async {
    await PerfLog.time('saveState', () async {
      await StorageService.saveLessons(_lessons);
      await StorageService.saveSentences(_sentences);
    });
    notifyListeners();
    _loadNewHanFonts();
  }

  @override
  void _loadNewHanFonts() {
    // As the app opens, loadState loads them, the language shown first.
    if (_isLoading || !HanFonts.enabled) return;
    unawaited(HanFonts.load(_hanTextsByLanguage()));
  }
}

/// Which lesson stays when two in one folder share a name.
enum LessonClashChoice {
  /// [LessonNameClash.existing] stays; the other is overwritten by it (an
  /// imported file is skipped). Either way, the lesson kept takes the other's
  /// file name if it has none, so it keeps a virtual path from a file.
  keepExisting,

  /// [LessonNameClash.incoming] stays and overwrites the other.
  keepIncoming,

  /// Both stay; the incoming one gets [LessonNameClash.renamedTitle].
  keepBoth,
}

/// Two lessons in one folder with the same name: a saved one and an
/// imported or later one.
class LessonNameClash {
  final Lesson existing;
  final Lesson incoming;

  /// The name [LessonClashChoice.keepBoth] gives [incoming]: its own when
  /// the two only share a file.
  final String renamedTitle;

  /// The two come from the same file (the same app folder and file name),
  /// such as one file imported on two devices before they synced, with
  /// different text.
  final bool sameFile;

  const LessonNameClash({
    required this.existing,
    required this.incoming,
    required this.renamedTitle,
    this.sameFile = false,
  });
}

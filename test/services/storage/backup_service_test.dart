import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/reading_style.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/question_offer_entry.dart';
import 'package:lingua_srs/models/review_log_entry.dart';
import 'package:lingua_srs/models/seen_sentence.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/suggested_question_tap.dart';
import 'package:lingua_srs/models/typed_question.dart';
import 'package:lingua_srs/models/vocab_split_record.dart';
import 'package:lingua_srs/services/storage/backup_schedule.dart';
import 'package:lingua_srs/services/storage/backup_service.dart';
import 'package:lingua_srs/services/storage/library_store.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:lingua_srs/services/ai/question_log_store.dart';
import 'package:lingua_srs/services/study/review_log_store.dart';
import 'package:lingua_srs/services/sync/sync_pairing.dart';
import 'package:lingua_srs/services/update/update_check.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _syncPassword = 'correct horse battery staple';
final _syncLink = SyncPairing(
  endpoint: Uri.parse('https://sync.example.com'),
  email: 'reader@example.com',
  password: _syncPassword,
).link;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory storageDirectory;

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'lingua_srs_deepseek_api_key': 'device-only-key',
      'lingua_srs_sync_pairing': _syncLink,
      'lingua_srs_lessons': jsonEncode([
        Lesson(targetLanguage: 'ko', id: 'lesson-id', title: 'Saved').toJson(),
      ]),
      'lingua_srs_sentences': '[]',
      'lingua_srs_lesson_markdown_ids': <dynamic>['lesson-id'],
      'lingua_srs_max_reviews_24h': 50,
    });
    storageDirectory = Directory.systemTemp.createTempSync(
      'lingua_srs_backup_test_',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
          if (call.method == 'getApplicationSupportDirectory') {
            return storageDirectory.path;
          }
          throw MissingPluginException('Unexpected method: ${call.method}');
        });
    final markdown =
        File('${storageDirectory.path}/lesson_markdown/bGVzc29uLWlk.md')
          ..createSync(recursive: true)
          ..writeAsStringSync('# Saved lesson');
    expect(markdown.existsSync(), isTrue);
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    await LibraryStore.closeForTesting();
    await storageDirectory.delete(recursive: true);
  });

  test('backup includes app data and Markdown but omits the API key', () async {
    final backup = jsonDecode(await BackupService.createBackup()) as Map;

    expect(backup['format'], 'lingua_srs_backup');
    expect(backup['version'], 1);
    expect(
      backup['preferences'],
      containsPair('lingua_srs_max_reviews_24h', 50),
    );
    expect(
      (backup['preferences'] as Map).containsKey('lingua_srs_deepseek_api_key'),
      isFalse,
    );
    expect(backup['lessonMarkdown'], {'lesson-id': '# Saved lesson'});
  });

  test('backup omits the sync pairing and restore keeps it', () async {
    final backup = await BackupService.createBackup();
    expect(
      (jsonDecode(backup) as Map)['preferences'] as Map,
      isNot(contains('lingua_srs_sync_pairing')),
    );
    expect(backup, isNot(contains(_syncPassword)));
    expect(backup, isNot(contains('reader@example.com')));

    final prefs = await SharedPreferences.getInstance();
    await BackupService.restoreBackup(backup);

    expect(prefs.getString('lingua_srs_sync_pairing'), _syncLink);
  });

  test('backup omits when this device last backed up, and restore keeps '
      'it (#356)', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(BackupSchedule.prefsKey, '{"autoFolder":"tree"}');
    final backup = await BackupService.createBackup();
    expect(
      (jsonDecode(backup) as Map)['preferences'] as Map,
      isNot(contains(BackupSchedule.prefsKey)),
    );

    await BackupService.restoreBackup(backup);
    expect(prefs.getString(BackupSchedule.prefsKey), '{"autoFolder":"tree"}');
  });

  test('backup omits the update check, and restore keeps it (#355)', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(UpdateCheck.prefsKey, '{"checkOn":false}');
    final backup = await BackupService.createBackup();
    expect(
      (jsonDecode(backup) as Map)['preferences'] as Map,
      isNot(contains(UpdateCheck.prefsKey)),
    );

    await BackupService.restoreBackup(backup);
    expect(prefs.getString(UpdateCheck.prefsKey), '{"checkOn":false}');
  });

  test('restore rejects a backup that carries a sync pairing', () async {
    final backup = jsonEncode({
      'format': 'lingua_srs_backup',
      'version': 1,
      'preferences': {
        'lingua_srs_sync_pairing': 'linguasrs://sync?email=other%40example.com',
        'lingua_srs_sentences': '[]',
      },
      'lessonMarkdown': {},
    });

    await expectLater(
      BackupService.restoreBackup(backup),
      throwsFormatException,
    );

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('lingua_srs_sync_pairing'), _syncLink);
  });

  test(
    'restore replaces app data and Markdown, preserving the local API key',
    () async {
      final backup = await BackupService.createBackup();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('lingua_srs_lessons', '[]');
      await prefs.setString('lingua_srs_unrelated_old_value', 'remove me');
      await prefs.setString('other_plugin_preference', 'keep me');
      await File('${storageDirectory.path}/lesson_markdown/bGVzc29uLWlk.md')
          .writeAsString('old content');

      await BackupService.restoreBackup(backup);

      expect(prefs.getString('lingua_srs_deepseek_api_key'), 'device-only-key');
      expect(prefs.getInt('lingua_srs_max_reviews_24h'), 50);
      expect(prefs.getString('lingua_srs_unrelated_old_value'), isNull);
      expect(prefs.getString('other_plugin_preference'), 'keep me');
      expect(
        await File('${storageDirectory.path}/lesson_markdown/bGVzc29uLWlk.md')
            .readAsString(),
        '# Saved lesson',
      );
      final lessons = await StorageService.loadLessons();
      expect(lessons.single.title, 'Saved');
      expect(lessons.single.markdownContent, '# Saved lesson');
    },
  );

  test('backup keeps typed AI questions and restore returns them', () async {
    final question = TypedQuestion(
      language: 'ko',
      scope: TypedQuestionScope.word,
      template: 'Is {word} formal?',
      uses: 2,
      lastUsed: DateTime.utc(2026, 11, 1),
    );
    await StorageService.saveTypedQuestions({'ko:word:is{}formal': question});
    final backup = await BackupService.createBackup();
    await StorageService.saveTypedQuestions({});

    await BackupService.restoreBackup(backup);

    final restored = await StorageService.loadTypedQuestions();
    expect(restored.keys, ['ko:word:is{}formal']);
    expect(restored.values.single.toJson(), question.toJson());
  });

  ReviewLogEntry reviewLogEntry(int hour) {
    final state = ReviewCardState(
      status: SrsStatus.review,
      interval: 6,
      repetitions: 2,
      ease: 2.5,
      lapses: 0,
      due: DateTime.utc(2026, 12, 1),
    );
    return ReviewLogEntry(
      at: DateTime.utc(2026, 12, 2, hour),
      cardId: 'v-apple_targetToNative',
      wordId: 'v-apple',
      direction: CardDirection.targetToNative,
      language: 'ko',
      rating: SrsRating.good,
      session: ReviewSessionKind.review,
      lastReviewed: DateTime.utc(2026, 11, 25, 9),
      before: state,
      after: state,
    );
  }

  test(
    'backup keeps an imported entry, and the export has it (#426)',
    () async {
      final imported = ReviewLogEntry.fromImport(
        at: DateTime.utc(2026, 11, 1, 9),
        cardId: 'pleco-PACE-1_targetToNative',
        wordId: 'pleco-PACE-1',
        direction: CardDirection.targetToNative,
        language: 'zh-cn',
        rating: SrsRating.good,
        after: reviewLogEntry(9).after,
        imported: ImportedHistory(
          source: 'pleco',
          firstReviewed: DateTime.utc(2026, 10, 1),
          grades: const [5, 3, 5],
          interval: 6,
          ease: 2.5,
          lapses: 1,
        ),
      );
      final log = [imported, reviewLogEntry(9)];
      await StorageService.saveReviewLog(log);
      expect(await StorageService.reviewLogJsonl(), contains('"imported"'));
      final backup = await BackupService.createBackup();
      await StorageService.saveReviewLog([]);

      await BackupService.restoreBackup(backup);

      expect(
        (await StorageService.loadReviewLog()).map((entry) => entry.toJson()),
        [for (final entry in log) entry.toJson()],
      );
    },
  );

  File reviewLogFile() => File(
    '${storageDirectory.path}${Platform.pathSeparator}'
    '${ReviewLogStore.fileName}',
  );

  test('backup keeps the review log and restore returns it', () async {
    final entry = reviewLogEntry(9);
    await StorageService.saveReviewLog([entry]);
    final backup = await BackupService.createBackup();
    await StorageService.saveReviewLog([]);

    await BackupService.restoreBackup(backup);

    final restored = await StorageService.loadReviewLog();
    expect(restored.single.toJson(), entry.toJson());
  });

  test('a backup carries the review log from its file, as older backups '
      'did from the preference', () async {
    final log = [reviewLogEntry(9), reviewLogEntry(10)];
    await StorageService.saveReviewLog(log);
    expect(reviewLogFile().existsSync(), isTrue);

    final backup = jsonDecode(await BackupService.createBackup()) as Map;

    final preferences = backup['preferences'] as Map;
    expect(jsonDecode(preferences[ReviewLogStore.prefsKey] as String), [
      for (final entry in log) entry.toJson(),
    ]);
  });

  test('a restore writes the review log to its file, from an older backup '
      'with the log in the preference too', () async {
    final log = [reviewLogEntry(9), reviewLogEntry(10)];
    final backup = jsonDecode(await BackupService.createBackup()) as Map;
    // As an older version wrote it: the log in the preference.
    (backup['preferences'] as Map)[ReviewLogStore.prefsKey] = jsonEncode([
      for (final entry in log) entry.toJson(),
    ]);
    await StorageService.saveReviewLog([reviewLogEntry(8)]);

    await BackupService.restoreBackup(jsonEncode(backup));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(ReviewLogStore.prefsKey), isFalse);
    expect(const LineSplitter().convert(reviewLogFile().readAsStringSync()), [
      for (final entry in log) jsonEncode(entry.toJson()),
    ]);
    expect(
      (await StorageService.loadReviewLog()).map((entry) => entry.toJson()),
      [for (final entry in log) entry.toJson()],
    );
  });

  test('restoring a backup without a review log removes the log', () async {
    final backup = await BackupService.createBackup();
    await StorageService.saveReviewLog([reviewLogEntry(9)]);

    await BackupService.restoreBackup(backup);

    expect(reviewLogFile().existsSync(), isFalse);
    expect(await StorageService.loadReviewLog(), isEmpty);
  });

  QuestionOfferEntry questionOffer(int minute) => QuestionOfferEntry(
    at: DateTime.utc(2026, 12, 22, 9, minute),
    discussionId: 'v-apple:new',
    turn: 0,
    language: 'ko',
    scope: TypedQuestionScope.word,
    wordId: 'v-apple',
    shown: const [OfferedChip.ai('Is 사과 also an apology?')],
    outcome: QuestionOfferOutcome.chip,
    chip: 0,
  );

  test('backup keeps the question log and restore returns it to its '
      'file (#340)', () async {
    await StorageService.appendQuestionLog(questionOffer(1));
    await StorageService.appendQuestionLog(questionOffer(2));
    final backup = await BackupService.createBackup();
    final preferences = (jsonDecode(backup) as Map)['preferences'] as Map;
    expect(jsonDecode(preferences[QuestionLogStore.prefsKey] as String), [
      questionOffer(1).toJson(),
      questionOffer(2).toJson(),
    ]);
    await StorageService.appendQuestionLog(questionOffer(3));

    await BackupService.restoreBackup(backup);

    expect(
      (await StorageService.loadQuestionLog()).map((entry) => entry.toJson()),
      [questionOffer(1).toJson(), questionOffer(2).toJson()],
    );
    final file = File(
      '${storageDirectory.path}${Platform.pathSeparator}'
      '${QuestionLogStore.fileName}',
    );
    expect(const LineSplitter().convert(file.readAsStringSync()), hasLength(2));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(QuestionLogStore.prefsKey), isFalse);
  });

  test('restoring a backup without a question log removes the log', () async {
    final backup = await BackupService.createBackup();
    await StorageService.appendQuestionLog(questionOffer(1));

    await BackupService.restoreBackup(backup);

    expect(await StorageService.loadQuestionLog(), isEmpty);
  });

  test(
    'backup keeps suggested question taps and restore returns them',
    () async {
      final tap = SuggestedQuestionTap(
        language: 'ko',
        scope: TypedQuestionScope.word,
        source: SuggestedQuestionSource.ai,
        turn: SuggestedQuestionTurn.followUp,
        template: null,
        uses: 3,
        lastUsed: DateTime.utc(2026, 12, 1),
      );
      await StorageService.saveSuggestedQuestionTaps({
        'ko:word:ai:followUp': tap,
      });
      final backup = await BackupService.createBackup();
      await StorageService.saveSuggestedQuestionTaps({});

      await BackupService.restoreBackup(backup);

      final restored = await StorageService.loadSuggestedQuestionTaps();
      expect(restored.keys, ['ko:word:ai:followUp']);
      expect(restored.values.single.turn, SuggestedQuestionTurn.followUp);
      expect(restored.values.single.toJson(), tap.toJson());
    },
  );

  test('backup keeps reading styles by language and restore returns '
      'them', () async {
    const styles = {
      'zh-cn': ReadingStyle(otherTones: true),
      'yue': ReadingStyle(toneColors: true),
      'fr': ReadingStyle(ipa: true),
    };
    await StorageService.saveReadingStyles(styles);
    final backup = await BackupService.createBackup();
    await StorageService.saveReadingStyles({});

    await BackupService.restoreBackup(backup);

    expect(await StorageService.loadReadingStyles(), styles);
  });

  test('backup keeps AI instructions by language and restore returns '
      'them', () async {
    await StorageService.saveLanguageAiInstructions({
      'ko': 'Give Hanja readings.',
      'zh': 'Explain tones.',
    });
    final backup = await BackupService.createBackup();
    await StorageService.saveLanguageAiInstructions({});

    await BackupService.restoreBackup(backup);

    expect(await StorageService.loadLanguageAiInstructions(), {
      'ko': 'Give Hanja readings.',
      'zh': 'Explain tones.',
    });
  });

  test(
    'backup keeps the split history and restore returns it (#478)',
    () async {
      final record = VocabSplitRecord(
        id: 'split-1',
        createdAt: DateTime.utc(2026, 12, 10),
        source: VocabSplitRecord.sourceAi,
        originalId: 'xing',
        original: const SplitSense(word: '行', meaning: 'to walk'),
        newId: 'hang',
        lessonId: 'lesson-id',
        saved: const SplitSense(word: '行', meaning: 'row', reading: 'hang2'),
      );
      await StorageService.saveSplitHistory([record]);
      final backup = await BackupService.createBackup();
      await StorageService.saveSplitHistory([]);

      await BackupService.restoreBackup(backup);

      final restored = await StorageService.loadSplitHistory();
      expect([for (final r in restored) r.toJson()], [record.toJson()]);
    },
  );

  test('restore rejects a split history it cannot read', () async {
    final backup = jsonEncode({
      'format': 'lingua_srs_backup',
      'version': 1,
      'preferences': {
        'lingua_srs_vocab_split_history': jsonEncode([
          {'id': 'split-1'},
        ]),
        'lingua_srs_sentences': '[]',
      },
      'lessonMarkdown': {},
    });

    await expectLater(
      BackupService.restoreBackup(backup),
      throwsFormatException,
    );
  });

  test('restore rejects typed AI questions it cannot read', () async {
    final backup = jsonEncode({
      'format': 'lingua_srs_backup',
      'version': 1,
      'preferences': {
        'lingua_srs_typed_questions': jsonEncode({
          'ko:word:x': {'template': 'x'},
        }),
        'lingua_srs_sentences': '[]',
      },
      'lessonMarkdown': {},
    });

    await expectLater(
      BackupService.restoreBackup(backup),
      throwsFormatException,
    );
  });

  test('seen sentences come back from a backup', () async {
    final seen = {
      'zh': {'s1': SeenSentence(lastShown: DateTime(2026, 12, 22), count: 3)},
    };
    await StorageService.saveSeenSentences(seen);
    final backup = await BackupService.createBackup();
    await StorageService.saveSeenSentences({});

    await BackupService.restoreBackup(backup);

    expect(await StorageService.loadSeenSentences(), seen);
  });

  test('restore rejects seen sentences it cannot read', () async {
    final backup = jsonEncode({
      'format': 'lingua_srs_backup',
      'version': 1,
      'preferences': {
        'lingua_srs_seen_sentences': jsonEncode({
          'zh': {
            's1': {'count': 3},
          },
        }),
        'lingua_srs_sentences': '[]',
      },
      'lessonMarkdown': {},
    });

    await expectLater(
      BackupService.restoreBackup(backup),
      throwsFormatException,
    );
  });

  test(
    'invalid lesson data is rejected before changing saved preferences',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final backup = jsonEncode({
        'format': 'lingua_srs_backup',
        'version': 1,
        'preferences': {
          'lingua_srs_lessons': 'invalid',
          'lingua_srs_sentences': '[]',
        },
        'lessonMarkdown': {},
      });

      await expectLater(
        BackupService.restoreBackup(backup),
        throwsFormatException,
      );

      expect(prefs.getString('lingua_srs_lessons'), isNot('invalid'));
      expect(prefs.getString('lingua_srs_deepseek_api_key'), 'device-only-key');
    },
  );

  group('lessons, shared vocab, sentences and AI chats in their database', () {
    /// What the library store holds for [key], as JSON, or null.
    Future<Object?> saved(String key) async {
      final raw = await (await StorageService.openLibraryStore()).readRaw(key);
      return raw == null ? null : jsonDecode(raw);
    }

    test('a backup made after the move holds what one made before '
        'did', () async {
      final prefs = await SharedPreferences.getInstance();
      final chats = jsonEncode({
        'lesson-id:no-sentence': [
          {'role': 'user', 'content': 'q'},
        ],
      });
      await prefs.setString(LibraryStore.aiDiscussionsKey, chats);
      final before = jsonDecode(await BackupService.createBackup()) as Map;

      // Loading moves lessons, sentences and AI chats to the database, and
      // saving writes shared vocab there too.
      await StorageService.saveLessons(await StorageService.loadLessons());
      await StorageService.loadSentences();
      await StorageService.loadAiDiscussions();
      for (final key in LibraryStore.keys) {
        expect(prefs.containsKey(key), isFalse, reason: key);
        expect(await saved(key), isNotNull, reason: key);
      }

      final after = jsonDecode(await BackupService.createBackup()) as Map;
      final beforePreferences = before['preferences'] as Map;
      final afterPreferences = after['preferences'] as Map;
      expect(afterPreferences.keys.toSet(), {
        ...beforePreferences.keys,
        LibraryStore.sharedVocabKey,
      });
      expect(after['version'], before['version']);
      expect(
        jsonDecode(afterPreferences[LibraryStore.lessonsKey] as String),
        jsonDecode(beforePreferences[LibraryStore.lessonsKey] as String),
      );
      expect(afterPreferences[LibraryStore.sentencesKey], '[]');
      expect(
        jsonDecode(afterPreferences[LibraryStore.aiDiscussionsKey] as String),
        jsonDecode(chats),
      );
      expect(after['lessonMarkdown'], before['lessonMarkdown']);
    });

    test(
      'restoring a backup made before the move writes the database',
      () async {
        final sentences = jsonEncode([
          Sentence(id: 's1', targetText: '안녕', translationText: 'hi').toJson(),
        ]);
        final backup = jsonEncode({
          'format': 'lingua_srs_backup',
          'version': 1,
          'preferences': {
            'lingua_srs_lessons': jsonEncode([
              Lesson(targetLanguage: 'ko', id: 'old', title: 'Old').toJson(),
            ]),
            'lingua_srs_sentences': sentences,
            'lingua_srs_ai_discussions': jsonEncode({
              'old:no-sentence': [
                {'role': 'user', 'content': 'q'},
              ],
            }),
            'lingua_srs_max_reviews_24h': 20,
          },
          'lessonMarkdown': {},
        });

        await BackupService.restoreBackup(backup);

        final prefs = await SharedPreferences.getInstance();
        for (final key in LibraryStore.keys) {
          expect(prefs.containsKey(key), isFalse, reason: key);
        }
        expect(prefs.getInt('lingua_srs_max_reviews_24h'), 20);
        expect(await saved(LibraryStore.sentencesKey), jsonDecode(sentences));
        expect(await saved(LibraryStore.sharedVocabKey), isNull);
        expect((await StorageService.loadLessons()).single.title, 'Old');
        expect((await StorageService.loadSentences()).single.targetText, '안녕');
        expect(await saved(LibraryStore.aiDiscussionsKey), {
          'old:no-sentence': [
            {'role': 'user', 'content': 'q'},
          ],
        });
        expect((await StorageService.loadAiDiscussions()).keys, [
          'old:no-sentence',
        ]);
      },
    );

    test('restoring a backup without sentences removes them', () async {
      await StorageService.saveSentences([
        Sentence(id: 's1', targetText: '안녕', translationText: 'hi'),
      ]);
      expect(await saved(LibraryStore.sentencesKey), hasLength(1));
      final backup = jsonEncode({
        'format': 'lingua_srs_backup',
        'version': 1,
        'preferences': {'lingua_srs_lessons': '[]'},
        'lessonMarkdown': {},
      });

      await BackupService.restoreBackup(backup);

      expect(await saved(LibraryStore.sentencesKey), isNull);
      expect(await StorageService.loadSentences(), isEmpty);
      expect(await StorageService.loadLessons(), isEmpty);
    });
  });
}

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/ai_discussion_message.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/services/sync/sync_records.dart';

const _settings = SyncSettings(
  maxReviews24h: 100,
  maxNewCards24h: 10,
  autoplayAudio: true,
  pronunciationOptions: {'vocabulary_ipa', 'sentence_romanization'},
);

Map<SyncRecordKey, Map<String, dynamic>> _build({
  List<Lesson> lessons = const [],
  List<Sentence> sentences = const [],
  Map<String, List<AiDiscussionMessage>> aiDiscussions = const {},
  Map<String, int> lessonOrder = const {},
  Map<DateTime, int> dailyReviewCounts = const {},
  Map<DateTime, Map<SrsRating, int>> dailyRatingCounts = const {},
  Map<DateTime, int> dailyNewCardCounts = const {},
  List<DateTime> reviewTimestamps = const [],
}) => SyncSnapshot.build(
  lessons: lessons,
  sentences: sentences,
  mergeHistory: const [],
  aiDiscussions: aiDiscussions,
  lessonOrder: lessonOrder,
  settings: _settings,
  dailyReviewCounts: dailyReviewCounts,
  dailyRatingCounts: dailyRatingCounts,
  dailyNewCardCounts: dailyNewCardCounts,
  reviewTimestamps: reviewTimestamps,
  deviceId: 'device-a',
);

VocabItem _vocab({String id = 'word'}) => VocabItem(
  id: id,
  targetWord: '목적지',
  translation: 'destination',
  pos: 'nouns',
  notes: 'A note',
  cardTargetToNative: SrsCard(
    id: 'card-tn',
    direction: CardDirection.targetToNative,
    backNotes: 'Back note',
    interval: 3,
  ),
  cardNativeToTarget: SrsCard(
    id: 'card-nt',
    direction: CardDirection.nativeToTarget,
    isEnabled: false,
  ),
);

void main() {
  group('SyncSnapshot.build', () {
    test('keeps shared details and cards out of the lesson record', () {
      final lesson = Lesson(
        targetLanguage: 'ko',
        id: 'lesson-1',
        title: 'L1',
        vocabularies: [_vocab()],
      );

      final records = _build(lessons: [lesson]);
      final entry =
          (records[const SyncRecordKey('lesson', 'lesson-1')]!['vocabularies']
                      as List)
                  .single
              as Map;

      expect(entry['targetWord'], '목적지');
      expect(entry['translation'], 'destination');
      for (final field in [
        'notes',
        'audioUrl',
        'cardTargetToNative',
        'cardNativeToTarget',
      ]) {
        expect(entry.containsKey(field), isFalse, reason: field);
      }
    });

    test('puts card settings in vocab and scheduling in card', () {
      final lesson = Lesson(
        targetLanguage: 'ko',
        id: 'lesson-1',
        title: 'L1',
        vocabularies: [_vocab()],
      );

      final records = _build(lessons: [lesson]);
      final vocab = records[const SyncRecordKey('vocab', 'word')]!;
      final card = records[const SyncRecordKey('card', 'card-tn')]!;

      expect(vocab['notes'], 'A note');
      expect(vocab['cards'], {
        'targetToNative': {
          'id': 'card-tn',
          'isEnabled': true,
          'isSuspended': false,
          'frontHint': '',
          'backNotes': 'Back note',
        },
        'nativeToTarget': {
          'id': 'card-nt',
          'isEnabled': false,
          'isSuspended': false,
          'frontHint': '',
          'backNotes': '',
        },
      });
      expect(card['interval'], 3);
      expect(card['vocabId'], 'word');
      expect(card.containsKey('backNotes'), isFalse);
      expect(card.containsKey('isEnabled'), isFalse);
      expect(card.containsKey('isSuspended'), isFalse);
      expect(
        records.containsKey(const SyncRecordKey('card', 'card-nt')),
        isTrue,
      );
    });

    test('keeps when a card was suspended with its settings', () {
      final word = _vocab();
      word.cardTargetToNative
        ..isSuspended = true
        ..suspendedAt = DateTime.utc(2026, 12, 1);
      final lesson = Lesson(
        targetLanguage: 'ko',
        id: 'lesson-1',
        title: 'L1',
        vocabularies: [word],
      );

      final records = _build(lessons: [lesson]);
      final vocab = records[const SyncRecordKey('vocab', 'word')]!;
      final card = records[const SyncRecordKey('card', 'card-tn')]!;
      final settings = (vocab['cards'] as Map)['targetToNative'] as Map;

      expect(
        SrsCard.fromJson(Map<String, dynamic>.from(settings)).suspendedAt!
            .toUtc(),
        DateTime.utc(2026, 12, 1),
      );
      expect(card.containsKey('suspendedAt'), isFalse);
    });

    test('keeps TTS text in vocab and sentence records under tts', () {
      final lesson = Lesson(
        targetLanguage: 'ko',
        id: 'lesson-1',
        title: 'L1',
        vocabularies: [_vocab()..ttsText = '목적 지'],
      );
      final sentence = Sentence(
        id: 'sentence-1',
        targetText: '3개 주세요',
        translationText: 'Three, please',
        ttsText: '세 개 주세요',
      );

      final records = _build(lessons: [lesson], sentences: [sentence]);
      final vocab = records[const SyncRecordKey('vocab', 'word')]!;
      final sentenceRecord =
          records[const SyncRecordKey('sentence', 'sentence-1')]!;
      final entry =
          (records[const SyncRecordKey('lesson', 'lesson-1')]!['vocabularies']
                      as List)
                  .single
              as Map;

      expect(vocab['tts'], '목적 지');
      expect(vocab.containsKey('ttsText'), isFalse);
      expect((vocab['meta'] as Map).keys, contains('tts'));
      expect(sentenceRecord['tts'], '세 개 주세요');
      expect(sentenceRecord.containsKey('ttsText'), isFalse);
      expect(entry.containsKey('tts'), isFalse);
      expect(entry.containsKey('ttsText'), isFalse);
    });

    test('stores a word used by two lessons once', () {
      final first = Lesson(
        targetLanguage: 'ko',
        id: 'a',
        title: 'A',
        vocabularies: [_vocab()],
      );
      final second = Lesson(
        targetLanguage: 'ko',
        id: 'b',
        title: 'B',
        vocabularies: [_vocab()],
      );

      final records = _build(lessons: [first, second]);

      expect(records.keys.where((key) => key.kind == 'vocab'), hasLength(1));
      expect(records.keys.where((key) => key.kind == 'card'), hasLength(2));
      expect(records.keys.where((key) => key.kind == 'lesson'), hasLength(2));
    });

    test('has a Markdown record only for a lesson with Markdown', () {
      final records = _build(
        lessons: [
          Lesson(
            targetLanguage: 'ko',
            id: 'with',
            title: 'With',
            markdownContent: '# Hello',
          ),
          Lesson(targetLanguage: 'ko', id: 'without', title: 'Without'),
        ],
      );

      expect(records[const SyncRecordKey('lesson_md', 'with')], {
        'markdown': '# Hello',
      });
      expect(
        records.containsKey(const SyncRecordKey('lesson_md', 'without')),
        isFalse,
      );
    });

    test('adds sentences, discussions, the lesson order and settings', () {
      final records = _build(
        sentences: [
          Sentence(id: 's1', targetText: '가요', translationText: 'Go'),
        ],
        aiDiscussions: {
          'word:none': [
            const AiDiscussionMessage(role: 'user', content: 'Why?'),
          ],
        },
        lessonOrder: {'folder:a': 2},
      );

      expect(
        records[const SyncRecordKey('sentence', 's1')]!['targetText'],
        '가요',
      );
      expect(records[const SyncRecordKey('discussion', 'word:none')], {
        'messages': [
          {'role': 'user', 'content': 'Why?'},
        ],
      });
      expect(records[const SyncRecordKey('lesson_order', 'lesson_order')], {
        'order': {'folder:a': 2},
      });
      expect(records[const SyncRecordKey('settings', 'settings')], {
        'maxReviews24h': 100,
        'maxNewCards24h': 10,
        'languageMaxReviews24h': <String, int>{},
        'languageMaxNewCards24h': <String, int>{},
        'autoplayAudio': true,
        'pronunciationOptions': ['sentence_romanization', 'vocabulary_ipa'],
        'showAi': true,
        'aiInstructions': '',
        'languageAiInstructions': <String, String>{},
      });
    });

    test("writes activity per device and day, with that day's reviews", () {
      final day = DateTime(2026, 11, 5);
      final review = DateTime(2026, 11, 5, 9, 30);
      final otherDay = DateTime(2026, 11, 4, 23, 0);

      final records = _build(
        dailyReviewCounts: {day: 7},
        reviewTimestamps: [review, otherDay],
      );

      expect(records[const SyncRecordKey('activity', 'device-a:2026-11-05')], {
        'day': '2026-11-05',
        'count': 7,
        'reviews': [review.toUtc().toIso8601String()],
      });
    });

    test('adds the new cards started on days that have them', () {
      final day = DateTime(2026, 11, 5);
      final olderDay = DateTime(2026, 11, 4);

      final records = _build(
        dailyReviewCounts: {day: 4, olderDay: 2},
        dailyNewCardCounts: {day: 3},
      );

      const withNew = SyncRecordKey('activity', 'device-a:2026-11-05');
      const withoutNew = SyncRecordKey('activity', 'device-a:2026-11-04');
      expect(records[withNew]!['newCards'], 3);
      expect(records[withoutNew]!.containsKey('newCards'), isFalse);
    });

    test('adds the per-rating counts of days that have them', () {
      final day = DateTime(2026, 11, 5);
      final olderDay = DateTime(2026, 11, 4);

      final records = _build(
        dailyReviewCounts: {day: 4, olderDay: 2},
        dailyRatingCounts: {
          day: {SrsRating.good: 3, SrsRating.again: 1},
        },
      );

      const withRatings = SyncRecordKey('activity', 'device-a:2026-11-05');
      expect(records[withRatings]!['ratings'], {'again': 1, 'good': 3});
      // Counted before ratings were: the record stays as it was.
      expect(records[const SyncRecordKey('activity', 'device-a:2026-11-04')], {
        'day': '2026-11-04',
        'count': 2,
        'reviews': <String>[],
      });
    });
  });

  group('SyncSnapshot.build, built when read (#371)', () {
    test('its keys are the records that existed when it was built', () {
      final lesson = Lesson(
        targetLanguage: 'ko',
        id: 'lesson-1',
        title: 'L1',
        vocabularies: [_vocab()],
      );
      final records = _build(lessons: [lesson]);

      lesson.vocabularies.add(_vocab(id: 'later'));

      expect(records.containsKey(const SyncRecordKey('vocab', 'word')), true);
      expect(records.containsKey(const SyncRecordKey('vocab', 'later')), false);
      expect(records[const SyncRecordKey('vocab', 'later')], isNull);
      expect(records[const SyncRecordKey('nothing', 'x')], isNull);
    });

    test(
      'a record is built from the app as it is when first read, then kept',
      () {
        final vocab = _vocab();
        final lesson = Lesson(
          targetLanguage: 'ko',
          id: 'lesson-1',
          title: 'L1',
          vocabularies: [vocab],
        );
        const card = SyncRecordKey('card', 'card-tn');
        final records = _build(lessons: [lesson]);

        vocab.cardTargetToNative.repetitions = 4;
        final first = records[card]!;
        vocab.cardTargetToNative.repetitions = 5;

        expect(first['repetitions'], 4);
        expect(identical(records[card], first), true);
      },
    );

    test('reads the same as a map built at once', () {
      final lesson = Lesson(
        targetLanguage: 'ko',
        id: 'lesson-1',
        title: 'L1',
        vocabularies: [_vocab()],
      );
      final records = _build(
        lessons: [lesson],
        sentences: [Sentence(id: 's1', targetText: 'S', translationText: 'T')],
      );

      final copy = Map.of(records);

      expect(copy.keys, records.keys);
      for (final key in records.keys) {
        expect(SyncSnapshot.hash(copy[key]!), SyncSnapshot.hash(records[key]!));
      }
      expect(records.length, copy.length);
      expect(() => records.remove(records.keys.first), throwsUnsupportedError);
    });
    for (final bFirst in [false, true]) {
      test('a word moved after it was built stays in its first lesson\'s '
          'record (${bFirst ? 'second' : 'first'} lesson read first, '
          '#397)', () {
        final vocab = _vocab();
        final a = Lesson(
          targetLanguage: 'ko',
          id: 'a',
          title: 'A',
          vocabularies: [vocab],
        );
        final b = Lesson(targetLanguage: 'ko', id: 'b', title: 'B');
        final records = _build(lessons: [a, b]);
        const keyA = SyncRecordKey('lesson', 'a');
        const keyB = SyncRecordKey('lesson', 'b');
        List<Object?> ids(Map<String, dynamic> record) => [
          for (final word in record['vocabularies'] as List)
            (word as Map)['id'],
        ];

        if (bFirst) records[keyB];
        a.vocabularies.remove(vocab);
        b.vocabularies.add(vocab);

        expect(ids(records[keyA]!), ['word']);
        expect(ids(records[keyB]!), isEmpty);
      });
    }

    test('a lesson\'s record is its fields, with each word without its '
        'shared fields', () {
      final vocab = _vocab();
      final lesson = Lesson(
        targetLanguage: 'ko',
        id: 'lesson-1',
        title: 'L1',
        unitTitle: 'Unit',
        vocabularies: [vocab],
      );

      final record = _build(
        lessons: [lesson],
      )[const SyncRecordKey('lesson', 'lesson-1')]!;

      const shared = {
        'audioUrl',
        'useAudio',
        'tts',
        'notes',
        'disambiguation',
        'cardTargetToNative',
        'cardNativeToTarget',
      };
      expect(record, {
        ...lesson.toJson(),
        'vocabularies': [
          Map<String, dynamic>.from(vocab.toJson())
            ..removeWhere((key, _) => shared.contains(key)),
        ],
      });
      final word = (record['vocabularies'] as List).single as Map;
      expect(word['targetWord'], '목적지');
      expect(word.containsKey('notes'), isFalse);
      expect(word.containsKey('cardTargetToNative'), isFalse);
    });
  });

  group('SyncSnapshot.hash', () {
    test('does not depend on the order of keys', () {
      expect(
        SyncSnapshot.hash({
          'a': 1,
          'b': {'x': 1, 'y': 2},
        }),
        SyncSnapshot.hash({
          'b': {'y': 2, 'x': 1},
          'a': 1,
        }),
      );
    });

    test('changes with the contents', () {
      expect(SyncSnapshot.hash({'a': 1}), isNot(SyncSnapshot.hash({'a': 2})));
    });

    test('is 22 characters of base64url', () {
      expect(
        SyncSnapshot.hash({'a': 1}),
        matches(RegExp(r'^[A-Za-z0-9_-]{22}$')),
      );
    });

    test('equals the full SHA-256 hash of the same data, shortened', () {
      final data = <String, dynamic>{
        'a': 1,
        'b': {
          'x': 'é',
          'y': [1, 2],
        },
      };
      // Version 1 of the sync state kept the full SHA-256 as hexadecimal.
      final full = sha256.convert(utf8.encode(jsonEncode(data))).toString();
      expect(full, hasLength(64));

      expect(SyncSnapshot.shortenHexHash(full), SyncSnapshot.hash(data));
    });

    test('shortening keeps an empty or unknown hash as it is', () {
      expect(SyncSnapshot.shortenHexHash(''), '');
      expect(SyncSnapshot.shortenHexHash('h'), 'h');
      final short = SyncSnapshot.hash({'a': 1});
      expect(SyncSnapshot.shortenHexHash(short), short);
    });
  });

  group('SyncRecordKey', () {
    test('round-trips an id that contains a slash', () {
      const key = SyncRecordKey('discussion', 'lesson:a/b');

      expect(SyncRecordKey.parse(key.storageKey), key);
    });

    test('rejects a key without a kind', () {
      expect(() => SyncRecordKey.parse('/id'), throwsFormatException);
      expect(() => SyncRecordKey.parse('nokind'), throwsFormatException);
    });
  });

  group('SyncSnapshot.knownChangeTime', () {
    test("is a card's last review", () {
      expect(
        SyncSnapshot.knownChangeTime(const SyncRecordKey('card', 'c'), {
          'lastReviewed': '2026-11-05T10:00:00.000Z',
        }),
        DateTime.utc(2026, 11, 5, 10).millisecondsSinceEpoch,
      );
      expect(
        SyncSnapshot.knownChangeTime(const SyncRecordKey('card', 'c'), {
          'lastReviewed': null,
        }),
        0,
      );
    });

    test("is a discussion's latest message", () {
      expect(
        SyncSnapshot.knownChangeTime(const SyncRecordKey('discussion', 'd'), {
          'messages': [
            {
              'role': 'user',
              'content': 'a',
              'createdAt': '2026-11-05T12:00:00.000Z',
            },
            {
              'role': 'user',
              'content': 'b',
              'createdAt': '2026-11-05T09:00:00.000Z',
            },
            {'role': 'user', 'content': 'c'},
          ],
        }),
        DateTime.utc(2026, 11, 5, 12).millisecondsSinceEpoch,
      );
    });

    test("is when a language's new cards last started in a lesson", () {
      expect(
        SyncSnapshot.knownChangeTime(
          const SyncRecordKey('new_card_lesson', 'ko'),
          {'lessonId': 'l1', 'at': '2026-11-05T09:00:00.000Z'},
        ),
        DateTime.utc(2026, 11, 5, 9).millisecondsSinceEpoch,
      );
    });

    test('is 0 when the contents do not tell', () {
      expect(
        SyncSnapshot.knownChangeTime(const SyncRecordKey('lesson', 'l'), {
          'title': 'Food',
        }),
        0,
      );
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/reading_style.dart';
import 'package:lingua_srs/models/ai_discussion_message.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/seen_sentence.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/models/vocab_split_record.dart';
import 'package:lingua_srs/services/study/new_card_lesson.dart';
import 'package:lingua_srs/services/sync/sync_apply.dart';
import 'package:lingua_srs/services/sync/sync_change_tracker.dart';
import 'package:lingua_srs/services/sync/sync_client.dart';
import 'package:lingua_srs/services/sync/sync_engine.dart';
import 'package:lingua_srs/services/sync/sync_record_cipher.dart';
import 'package:lingua_srs/services/sync/sync_records.dart';

import '../../support/fake_sync_worker.dart';

SyncAppData _empty(String deviceId) => SyncAppData(
  deviceId: deviceId,
  lessons: [],
  sentences: [],
  mergeHistory: [],
  aiDiscussions: {},
  lessonOrder: {},
  maxReviews24h: 100,
  maxNewCards24h: 10,
  autoplayAudio: true,
  pronunciationOptions: {},
  remoteActivity: {},
);

Map<SyncRecordKey, Map<String, dynamic>> _snapshot(
  SyncAppData data, {
  Map<DateTime, int> dailyReviewCounts = const {},
}) => SyncSnapshot.build(
  lessons: data.lessons,
  sentences: data.sentences,
  mergeHistory: data.mergeHistory,
  splitHistory: data.splitHistory,
  aiDiscussions: data.aiDiscussions,
  lessonOrder: data.lessonOrder,
  settings: SyncSettings(
    maxReviews24h: data.maxReviews24h,
    maxNewCards24h: data.maxNewCards24h,
    languageMaxReviews24h: data.languageMaxReviews24h,
    languageMaxNewCards24h: data.languageMaxNewCards24h,
    autoplayAudio: data.autoplayAudio,
    pronunciationOptions: data.pronunciationOptions,
    readingStyles: data.readingStyles,
    showAi: data.showAi,
    aiInstructions: data.aiInstructions,
    languageAiInstructions: data.languageAiInstructions,
  ),
  dailyReviewCounts: dailyReviewCounts,
  reviewTimestamps: const [],
  newCardLessons: data.newCardLessons,
  seenSentences: data.seenSentences,
  deviceId: data.deviceId,
);

/// A device whose records are its [SyncAppData], built and applied as the
/// app does, synced through a [FakeWorker].
class _AppDevice implements SyncRecordStore {
  _AppDevice(this.deviceId, this.worker, this.cipher, this.clock)
    : data = _empty(deviceId);

  final String deviceId;
  final FakeWorker worker;
  final SyncRecordCipher cipher;
  final int Function() clock;
  final SyncAppData data;
  final tracker = SyncChangeTracker();

  @override
  Map<SyncRecordKey, Map<String, dynamic>> snapshot(String deviceId) =>
      _snapshot(data);

  @override
  Future<void> apply(
    String deviceId,
    Map<SyncRecordKey, Map<String, dynamic>?> changes, {
    bool firstSync = false,
  }) async => SyncApplier.apply(data, changes, firstSync: firstSync);

  Future<SyncResult> sync() => SyncEngine(
    client: SyncClient(
      endpoint: Uri.parse('https://sync.example.com'),
      email: 'reader@example.com',
      authKey: 'test-auth-key',
      client: worker.client(),
    ),
    cipher: cipher,
    store: this,
    tracker: tracker,
    accountCreatedAt: 1000,
    save: () async {},
    clock: clock,
  ).sync();
}

VocabItem _word(String id, {int interval = 0, String notes = ''}) => VocabItem(
  id: id,
  targetWord: 'word-$id',
  translation: 'meaning-$id',
  pos: 'nouns',
  notes: notes,
  sentenceIds: ['s1'],
  cardTargetToNative: SrsCard(
    id: '$id-tn',
    direction: CardDirection.targetToNative,
    interval: interval,
    repetitions: interval > 0 ? 2 : 0,
    status: interval > 0 ? SrsStatus.review : SrsStatus.isNew,
    dueDate: DateTime.utc(2026, 11, 10),
    lastReviewed: interval > 0 ? DateTime.utc(2026, 11, 4) : null,
    backNotes: 'back of $id',
  ),
  cardNativeToTarget: SrsCard(
    id: '$id-nt',
    direction: CardDirection.nativeToTarget,
    isEnabled: false,
    dueDate: DateTime.utc(2026, 11, 10),
  ),
);

/// Two lessons sharing word `w2`, Markdown, a sentence, a discussion, an
/// order and settings.
SyncAppData _filled() {
  final data = _empty('device-a');
  final shared = _word('w2', interval: 4, notes: 'shared note');
  data.lessons = [
    Lesson(
      targetLanguage: 'ko',
      id: 'l1',
      title: 'Food',
      markdownContent: '# Food',
      vocabularies: [_word('w1', interval: 2), shared],
    ),
    Lesson(
      targetLanguage: 'ko',
      id: 'l2',
      title: 'Drink',
      vocabularies: [
        VocabItem(
          id: 'w2',
          targetWord: 'word-w2',
          translation: 'meaning-w2',
          pos: 'nouns',
        )..shared = shared.shared,
      ],
    ),
  ];
  data.sentences = [
    Sentence(id: 's1', targetText: '가요', translationText: 'Go'),
  ];
  data.aiDiscussions = {
    'w1:none': [
      AiDiscussionMessage(
        role: 'user',
        content: 'Why?',
        createdAt: DateTime.utc(2026, 11, 5, 9),
      ),
    ],
  };
  data.lessonOrder = {'folder:food': 1};
  data.maxReviews24h = 50;
  data.maxNewCards24h = 5;
  data.languageMaxReviews24h = {'zh-tw': 20, 'ko': 70};
  data.languageMaxNewCards24h = {'zh-tw': 0};
  data.autoplayAudio = false;
  data.pronunciationOptions = {'vocabulary_ipa'};
  data.showAi = false;
  data.aiInstructions = 'Explain for an ESL learner.';
  data.languageAiInstructions = {
    'zh': 'Explain tones.',
    'ko': 'Give Hanja readings.',
  };
  data.newCardLessons = {
    'ko': NewCardLesson('l2', DateTime.utc(2026, 11, 5, 10).toLocal()),
  };
  return data;
}

void main() {
  const settingsKey = SyncRecordKey('settings', 'settings');
  SyncRecordKey reviews(String language) =>
      SyncRecordKey(SyncKinds.languageMaxReviews, language);
  SyncRecordKey newCards(String language) =>
      SyncRecordKey(SyncKinds.languageMaxNewCards, language);
  SyncRecordKey instructions(String language) =>
      SyncRecordKey(SyncKinds.languageAiInstructions, language);

  test('limit sizes by language are a record per language (#494)', () {
    final records = _snapshot(_filled());
    expect(records[reviews('ko')], {'size': 70});
    expect(records[reviews('zh-tw')], {'size': 20});
    expect(records[newCards('zh-tw')], {'size': 0});
    expect(records.containsKey(newCards('ko')), isFalse);
    expect(
      records[settingsKey]!.keys,
      isNot(contains('languageMaxReviews24h')),
    );

    final target = _empty('device-b');
    final changed = SyncApplier.apply(target, records);
    expect(changed, contains(SyncAppPart.settings));
    expect(target.languageMaxReviews24h, {'ko': 70, 'zh-tw': 20});
    expect(target.languageMaxNewCards24h, {'zh-tw': 0});
  });

  test('AI instructions by language are a record per language (#494)', () {
    final records = _snapshot(_filled());
    expect(records[instructions('ko')], {'text': 'Give Hanja readings.'});
    expect(records[instructions('zh')], {'text': 'Explain tones.'});
    expect(
      records[settingsKey]!.keys,
      isNot(contains('languageAiInstructions')),
    );

    final target = _empty('device-b');
    SyncApplier.apply(target, records);
    expect(target.languageAiInstructions, {
      'ko': 'Give Hanja readings.',
      'zh': 'Explain tones.',
    });
  });

  test('reading styles are a record per language', () {
    SyncRecordKey style(String language) =>
        SyncRecordKey(SyncKinds.languageReadingStyle, language);
    const numbers = ReadingStyle(otherTones: true);
    const colored = ReadingStyle(toneColors: true);
    final records = _snapshot(
      _empty('device-a')..readingStyles = {'zh-cn': numbers, 'yue': colored},
    );
    expect(records[style('zh-cn')], {
      'style': {'otherTones': true, 'toneColors': false},
    });

    final target = _empty('device-b');
    expect(SyncApplier.apply(target, records), contains(SyncAppPart.settings));
    expect(target.readingStyles, {'zh-cn': numbers, 'yue': colored});

    // One changed, one that can't be read, and one deleted.
    target.readingStyles['zh-tw'] = numbers;
    SyncApplier.apply(target, {
      style('zh-cn'): {'style': colored.toJson()},
      style('yue'): {'style': 'red'},
      style('zh-tw'): null,
    });
    expect(target.readingStyles, {'zh-cn': colored, 'yue': colored});

    // Whether a word's IPA is shown is part of it.
    const ipa = ReadingStyle(ipa: true);
    final french = _snapshot(_empty('device-a')..readingStyles = {'fr': ipa});
    SyncApplier.apply(target, {style('fr'): french[style('fr')]});
    expect(target.readingStyles['fr'], ipa);
  });

  test('a pulled record changes only its own language', () {
    final target = _empty('device-b')
      ..languageMaxReviews24h = {'ko': 70, 'zh-tw': 20}
      ..languageAiInstructions = {'ko': 'Give Hanja readings.', 'zh': 'Tones.'};
    SyncApplier.apply(target, {
      reviews('ko'): {'size': 50},
      instructions('zh'): {'text': 'Explain tones.'},
    });
    expect(target.languageMaxReviews24h, {'ko': 50, 'zh-tw': 20});
    expect(target.languageAiInstructions, {
      'ko': 'Give Hanja readings.',
      'zh': 'Explain tones.',
    });
  });

  test('a deleted record drops its language, one that cannot be read is '
      'skipped', () {
    final target = _empty('device-b')
      ..languageMaxReviews24h = {'ko': 70, 'zh-tw': 20}
      ..languageMaxNewCards24h = {'ko': 3}
      ..languageAiInstructions = {'ko': 'Give Hanja readings.'};
    SyncApplier.apply(target, {
      reviews('zh-tw'): null,
      reviews('ko'): {'size': 'many'},
      newCards('ko'): {'other': 1},
      instructions('ko'): {'text': 7},
    });
    expect(target.languageMaxReviews24h, {'ko': 70});
    expect(target.languageMaxNewCards24h, {'ko': 3});
    expect(target.languageAiInstructions, {'ko': 'Give Hanja readings.'});
  });

  test('a settings record from before #494 changes nothing by language', () {
    final target = _empty('device-b')
      ..languageMaxReviews24h = {'ko': 70}
      ..languageMaxNewCards24h = {'zh-tw': 2}
      ..languageAiInstructions = {'ko': 'Give Hanja readings.'};
    SyncApplier.apply(target, {
      settingsKey: {
        'maxReviews24h': 90,
        'maxNewCards24h': 9,
        'languageMaxReviews24h': {'ko': 5, 'zh-tw': 5},
        'languageMaxNewCards24h': {'zh-tw': 0},
        'autoplayAudio': true,
        'pronunciationOptions': <String>[],
        'aiInstructions': 'Explain simply.',
        'languageAiInstructions': {'ko': 'Old text.'},
      },
    });
    expect(target.maxReviews24h, 90);
    expect(target.aiInstructions, 'Explain simply.');
    expect(target.languageMaxReviews24h, {'ko': 70});
    expect(target.languageMaxNewCards24h, {'zh-tw': 2});
    expect(target.languageAiInstructions, {'ko': 'Give Hanja readings.'});
  });

  test('no limit syncs as null, and 0 as a size', () {
    final source = _empty('device-a')
      ..maxReviews24h = null
      ..maxNewCards24h = 0
      ..languageMaxReviews24h = {'ko': null}
      ..languageMaxNewCards24h = {'ko': 0};
    final records = _snapshot(source);
    final settings = records[settingsKey]!;
    expect(settings['maxReviews24h'], isNull);
    expect(settings.containsKey('maxReviews24h'), isTrue);
    expect(settings['maxNewCards24h'], 0);
    expect(records[reviews('ko')], {'size': null});
    expect(records[newCards('ko')], {'size': 0});

    final target = _empty('device-b');
    SyncApplier.apply(target, records);
    expect(target.maxReviews24h, isNull);
    expect(target.maxNewCards24h, 0);
    expect(target.languageMaxReviews24h, {'ko': null});
    expect(target.languageMaxNewCards24h, {'ko': 0});
  });

  group('each language on two devices (#494)', () {
    late FakeWorker worker;
    late SyncRecordCipher cipher;
    late int now;
    late _AppDevice a;
    late _AppDevice b;

    setUp(() async {
      worker = FakeWorker();
      cipher = await SyncRecordCipher.create(List<int>.generate(32, (i) => i));
      now = 1000000;
      a = _AppDevice('device-a', worker, cipher, () => now);
      b = _AppDevice('device-b', worker, cipher, () => now);
      a.data
        ..languageMaxNewCards24h = {'ko': 10, 'zh-tw': 10}
        ..languageAiInstructions = {'ko': 'Korean.', 'zh': 'Mandarin.'};
      await a.sync();
      now += 1000;
      await b.sync();
      now += 1000;
    });

    test('changes to two languages on two devices are both kept', () async {
      a.data
        ..languageMaxNewCards24h = {...a.data.languageMaxNewCards24h, 'ko': 3}
        ..languageAiInstructions = {
          ...a.data.languageAiInstructions,
          'ko': 'Give Hanja readings.',
        };
      await a.sync();
      now += 1000;
      // B changes Chinese before it has pulled A's changes.
      b.data
        ..languageMaxNewCards24h = {
          ...b.data.languageMaxNewCards24h,
          'zh-tw': 5,
        }
        ..languageAiInstructions = {
          ...b.data.languageAiInstructions,
          'zh': 'Explain tones.',
        };
      await b.sync();
      now += 1000;
      await a.sync();

      for (final device in [a, b]) {
        expect(device.data.languageMaxNewCards24h, {'ko': 3, 'zh-tw': 5});
        expect(device.data.languageAiInstructions, {
          'ko': 'Give Hanja readings.',
          'zh': 'Explain tones.',
        });
      }
    });

    test('Mandarin AI instructions are one record whichever region is '
        'shown: the later change wins', () async {
      // AppProvider keeps them under Lesson.aiInstructionsKeyOf, `zh` for
      // both zh-TW and zh-CN.
      expect(Lesson.aiInstructionsKeyOf('zh-TW'), 'zh');
      expect(Lesson.aiInstructionsKeyOf('zh-CN'), 'zh');
      a.data.languageAiInstructions = {
        ...a.data.languageAiInstructions,
        Lesson.aiInstructionsKeyOf('zh-TW'): 'Taiwan first.',
      };
      await a.sync();
      now += 1000;
      b.data.languageAiInstructions = {
        ...b.data.languageAiInstructions,
        Lesson.aiInstructionsKeyOf('zh-CN'): 'Mainland later.',
      };
      await b.sync();
      now += 1000;
      await a.sync();

      for (final device in [a, b]) {
        expect(device.data.languageAiInstructions, {
          'ko': 'Korean.',
          'zh': 'Mainland later.',
        });
      }
    });
  });

  test('a whole snapshot applied to an empty device gives it back', () {
    final source = _filled();
    final records = _snapshot(source);
    final target = _empty('device-b');

    SyncApplier.apply(target, records);

    final copied = _snapshot(target);
    // Activity is per device, so it is not part of the comparison.
    bool notActivity(SyncRecordKey key) => key.kind != SyncKinds.activity;
    expect(
      {
        for (final e in copied.entries)
          if (notActivity(e.key)) e.key: e.value,
      },
      {
        for (final e in records.entries)
          if (notActivity(e.key)) e.key: e.value,
      },
    );
    expect(target.lessons.first.markdownContent, '# Food');
    expect(target.autoplayAudio, isFalse);
    expect(target.showAi, isFalse);
    expect(target.aiInstructions, 'Explain for an ESL learner.');
    expect(target.pronunciationOptions, {'vocabulary_ipa'});
  });

  group('where new cards go on from (#225)', () {
    NewCardLesson at(String lessonId, int hour) =>
        NewCardLesson(lessonId, DateTime.utc(2026, 11, 5, hour).toLocal());
    Map<SyncRecordKey, Map<String, dynamic>?> pulled(
      String language,
      NewCardLesson lesson,
    ) => {SyncRecordKey(SyncKinds.newCardLesson, language): lesson.toJson()};

    test('is one record per language', () {
      final data = _empty('device-a')
        ..newCardLessons = {'ko': at('l1', 9), 'zh-tw': at('l9', 10)};

      final records = _snapshot(data);

      expect(records[const SyncRecordKey('new_card_lesson', 'ko')], {
        'lessonId': 'l1',
        'at': '2026-11-05T09:00:00.000Z',
      });
      expect(
        records[const SyncRecordKey('new_card_lesson', 'zh-tw')]?['lessonId'],
        'l9',
      );
    });

    test('a lesson started there later is taken, other languages kept', () {
      final target = _empty('device-b')
        ..newCardLessons = {'ko': at('l1', 9), 'zh-tw': at('l9', 9)};

      final changed = SyncApplier.apply(target, pulled('ko', at('l2', 10)));

      expect(changed, contains(SyncAppPart.newCardLessons));
      expect(target.newCardLessons, {'ko': at('l2', 10), 'zh-tw': at('l9', 9)});
    });

    test('a lesson started here later is kept', () {
      final target = _empty('device-b')..newCardLessons = {'ko': at('l1', 11)};

      SyncApplier.apply(target, pulled('ko', at('l2', 10)));

      expect(target.newCardLessons, {'ko': at('l1', 11)});
    });

    test('a record that cannot be read changes nothing', () {
      final target = _empty('device-b')..newCardLessons = {'ko': at('l1', 9)};

      SyncApplier.apply(target, {
        const SyncRecordKey(SyncKinds.newCardLesson, 'ko'): {'lessonId': 3},
      });

      expect(target.newCardLessons, {'ko': at('l1', 9)});
    });
  });

  group('sentences seen on review cards (#584)', () {
    SeenSentence seen(int hour, int count) => SeenSentence(
      lastShown: DateTime.utc(2026, 12, 22, hour).toLocal(),
      count: count,
    );

    test('are one record per language and sentence', () {
      final data = _empty('device-a')
        ..seenSentences = {
          'zh-cn': {'s1': seen(9, 2)},
          'zh-tw': {'s1': seen(10, 1)},
        };

      final records = _snapshot(data);

      expect(records[const SyncRecordKey('seen_sentence', 'zh-cn:s1')], {
        'lastShown': '2026-12-22T09:00:00.000Z',
        'count': 2,
      });
      expect(
        records[const SyncRecordKey('seen_sentence', 'zh-tw:s1')]?['count'],
        1,
      );
    });

    test('a pulled one joins ours, and other languages are kept', () {
      final target = _empty('device-b')
        ..seenSentences = {
          'zh-cn': {'s1': seen(12, 1), 's2': seen(8, 1)},
          'zh-tw': {'s1': seen(7, 1)},
        };

      final changed = SyncApplier.apply(target, {
        const SyncRecordKey(SyncKinds.seenSentence, 'zh-cn:s1'): seen(
          10,
          4,
        ).toJson(),
        const SyncRecordKey(SyncKinds.seenSentence, 'zh-cn:s3'): {'count': 0},
      });

      expect(changed, {SyncAppPart.seenSentences});
      expect(target.seenSentences, {
        'zh-cn': {'s1': seen(12, 4), 's2': seen(8, 1)},
        'zh-tw': {'s1': seen(7, 1)},
      });
    });

    test('two devices end with every sentence either saw, and one dropped '
        'on a device is not deleted from the other', () async {
      var now = DateTime.utc(2026, 12, 22, 12).millisecondsSinceEpoch;
      int clock() => now += 1000;
      final worker = FakeWorker();
      final cipher = await SyncRecordCipher.create(List.filled(32, 7));
      final a = _AppDevice('device-a', worker, cipher, clock);
      final b = _AppDevice('device-b', worker, cipher, clock);
      a.data.seenSentences = {
        'zh-cn': {'both': seen(9, 5), 'a': seen(9, 1)},
      };
      b.data.seenSentences = {
        'zh-cn': {'both': seen(11, 2), 'b': seen(11, 1)},
        'ko': {'k': seen(11, 1)},
      };

      for (final device in [a, b, a, b]) {
        await device.sync();
      }
      final all = {
        'zh-cn': {'both': seen(11, 5), 'a': seen(9, 1), 'b': seen(11, 1)},
        'ko': {'k': seen(11, 1)},
      };
      expect(a.data.seenSentences, all);
      expect(b.data.seenSentences, all);

      // As a start does for a sentence that isn't in the pool.
      a.data.seenSentences = {
        for (final MapEntry(:key, :value) in all.entries)
          key: {...value}..remove('b'),
      };
      for (final device in [a, b, a]) {
        await device.sync();
      }
      expect(b.data.seenSentences, all);
      expect(a.data.seenSentences['zh-cn'], isNot(contains('b')));
    });
  });

  test('a word in two lessons shares one set of details and cards', () {
    final target = _empty('device-b');

    SyncApplier.apply(target, _snapshot(_filled()));

    final first = target.lessons[0].vocabularies[1];
    final second = target.lessons[1].vocabularies.single;
    expect(identical(first.shared, second.shared), isTrue);
    expect(second.shared.notes, 'shared note');
    expect(second.cardTargetToNative.interval, 4);
  });

  test('pulled progress changes the card in place', () {
    final data = _filled();
    final card = data.lessons.first.vocabularies.first.cardTargetToNative;
    final json = _snapshot(data)[SyncRecordKey('card', card.id)]!;

    final changed = SyncApplier.apply(data, {
      SyncRecordKey('card', card.id): {
        ...json,
        'interval': 9,
        'lapses': 1,
        'againHistory': '01',
      },
    });

    expect(changed, contains(SyncAppPart.lessons));
    expect(
      identical(data.lessons.first.vocabularies.first.cardTargetToNative, card),
      isTrue,
    );
    expect(card.interval, 9);
    expect(card.lapses, 1);
    expect(card.againHistory, '01');
    expect(card.recentAgains, 1);
    // Settings come from the vocab record, so they stay.
    expect(card.backNotes, 'back of w1');
  });

  test('pulled details keep the progress already here', () {
    final data = _filled();
    final records = _snapshot(data);
    final vocab = records[const SyncRecordKey('vocab', 'w1')]!;

    SyncApplier.apply(data, {
      const SyncRecordKey('vocab', 'w1'): {...vocab, 'notes': 'New note'},
    });

    final word = data.lessons.first.vocabularies.first;
    expect(word.shared.notes, 'New note');
    expect(word.cardTargetToNative.interval, 2);
  });

  test('a pulled suspension changes the card and keeps its progress', () {
    final data = _filled();
    final vocab = _snapshot(data)[const SyncRecordKey('vocab', 'w1')]!;
    final cards = Map<String, dynamic>.from(vocab['cards'] as Map);
    final tn = Map<String, dynamic>.from(cards['targetToNative'] as Map);
    expect(tn['isSuspended'], isFalse);

    SyncApplier.apply(data, {
      const SyncRecordKey('vocab', 'w1'): {
        ...vocab,
        'cards': {
          ...cards,
          'targetToNative': {...tn, 'isSuspended': true},
        },
      },
    });

    final card = data.lessons.first.vocabularies.first.cardTargetToNative;
    expect(card.isSuspended, isTrue);
    expect(card.isActive, isFalse);
    expect(card.interval, 2);
  });

  test('a pulled suspension brings when it was suspended', () {
    final data = _filled();
    final vocab = _snapshot(data)[const SyncRecordKey('vocab', 'w1')]!;
    final cards = Map<String, dynamic>.from(vocab['cards'] as Map);
    final tn = Map<String, dynamic>.from(cards['targetToNative'] as Map);

    SyncApplier.apply(data, {
      const SyncRecordKey('vocab', 'w1'): {
        ...vocab,
        'cards': {
          ...cards,
          'targetToNative': {
            ...tn,
            'isSuspended': true,
            'suspendedAt': '2026-12-01T09:00:00.000Z',
          },
        },
      },
    });

    final card = data.lessons.first.vocabularies.first.cardTargetToNative;
    expect(card.suspendedAt!.toUtc(), DateTime.utc(2026, 12, 1, 9));
  });

  test('a vocab record from before suspension leaves cards unsuspended', () {
    final data = _filled();
    final vocab = _snapshot(data)[const SyncRecordKey('vocab', 'w1')]!;
    final cards = Map<String, dynamic>.from(vocab['cards'] as Map);
    final tn = Map<String, dynamic>.from(cards['targetToNative'] as Map)
      ..remove('isSuspended');

    SyncApplier.apply(data, {
      const SyncRecordKey('vocab', 'w1'): {
        ...vocab,
        'cards': {...cards, 'targetToNative': tn},
      },
    });

    final card = data.lessons.first.vocabularies.first.cardTargetToNative;
    expect(card.isSuspended, isFalse);
  });

  test('a deleted lesson, sentence and discussion are removed', () {
    final data = _filled();

    final changed = SyncApplier.apply(data, {
      const SyncRecordKey('lesson', 'l2'): null,
      const SyncRecordKey('sentence', 's1'): null,
      const SyncRecordKey('discussion', 'w1:none'): null,
    });

    expect(data.lessons.map((lesson) => lesson.id), ['l1']);
    expect(data.sentences, isEmpty);
    expect(data.aiDiscussions, isEmpty);
    expect(
      changed,
      containsAll([
        SyncAppPart.lessons,
        SyncAppPart.sentences,
        SyncAppPart.aiDiscussions,
      ]),
    );
  });

  group('split records (#478)', () {
    VocabSplitRecord split(String id, DateTime at) => VocabSplitRecord(
      id: id,
      createdAt: at,
      source: VocabSplitRecord.sourceAi,
      originalId: 'xing',
      original: const SplitSense(word: '行', meaning: 'to walk'),
      newId: 'hang-$id',
      lessonId: 'l1',
      saved: const SplitSense(word: '行', meaning: 'row', reading: 'hang2'),
      suggested: const SplitSense(word: '行', meaning: 'row; firm'),
    );

    test('a split syncs as a record of its own, newest first', () {
      final source = _empty('device-a')
        ..splitHistory = [
          split('new', DateTime.utc(2026, 12, 2)),
          split('old', DateTime.utc(2026, 12, 1)),
        ];
      final records = _snapshot(source);
      expect(records.keys.where((key) => key.kind == SyncKinds.split), {
        const SyncRecordKey(SyncKinds.split, 'new'),
        const SyncRecordKey(SyncKinds.split, 'old'),
      });

      final target = _empty('device-b');
      final changed = SyncApplier.apply(target, {
        for (final entry in records.entries.toList().reversed)
          entry.key: entry.value,
      });

      expect(changed, contains(SyncAppPart.splitHistory));
      expect([for (final r in target.splitHistory) r.id], ['new', 'old']);
      expect(target.splitHistory.first.suggested?.meaning, 'row; firm');
      expect(target.splitHistory.first.saved.reading, 'hang2');
    });

    test('an undone split, deleted on another device, is removed', () {
      final data = _empty('device-b')
        ..splitHistory = [split('s', DateTime.utc(2026, 12, 1))];
      final changed = SyncApplier.apply(data, {
        const SyncRecordKey(SyncKinds.split, 's'): null,
      });
      expect(changed, contains(SyncAppPart.splitHistory));
      expect(data.splitHistory, isEmpty);
    });
  });

  test('removing Markdown keeps the lesson', () {
    final data = _filled();

    SyncApplier.apply(data, {const SyncRecordKey('lesson_md', 'l1'): null});

    expect(data.lessons.first.markdownContent, isEmpty);
  });

  test("keeps other devices' activity and ignores its own", () {
    final data = _filled();

    final changed = SyncApplier.apply(data, {
      const SyncRecordKey('activity', 'device-b:2026-11-05'): {
        'day': '2026-11-05',
        'count': 3,
        'reviews': [],
      },
      const SyncRecordKey('activity', 'device-a:2026-11-05'): {
        'day': '2026-11-05',
        'count': 99,
        'reviews': [],
      },
    });

    expect(changed, {SyncAppPart.remoteActivity});
    expect(data.remoteActivity.keys, ['device-b:2026-11-05']);
  });

  test('drops details and progress for a word no lesson here uses', () {
    final data = _filled();
    final records = _snapshot(_filled());

    SyncApplier.apply(data, {
      const SyncRecordKey('vocab', 'unknown'):
          records[const SyncRecordKey('vocab', 'w1')]!,
    });

    expect(
      data.lessons
          .expand((lesson) => lesson.vocabularies)
          .any((vocab) => vocab.id == 'unknown'),
      isFalse,
    );
  });

  group('a word studied on two devices', () {
    /// This device's copy of word `w1`, with its own card ids, last reviewed
    /// at [reviewed].
    SyncAppData local(DateTime? reviewed) {
      final data = _empty('device-b');
      data.lessons = [
        Lesson(
          targetLanguage: 'ko',
          id: 'l1',
          title: 'Food',
          vocabularies: [
            VocabItem(
              id: 'w1',
              targetWord: 'word-w1',
              translation: 'meaning-w1',
              pos: 'nouns',
              cardTargetToNative: SrsCard(
                id: 'local-tn',
                direction: CardDirection.targetToNative,
                interval: 7,
                lastReviewed: reviewed,
                status: SrsStatus.review,
              ),
            ),
          ],
        ),
      ];
      return data;
    }

    /// The other device's records for `w1`, last reviewed on 2026-11-04.
    Map<SyncRecordKey, Map<String, dynamic>> pulled() {
      final records = _snapshot(_filled());
      return {
        for (final entry in records.entries)
          if (entry.key == const SyncRecordKey('vocab', 'w1') ||
              entry.key.localId.startsWith('w1-'))
            entry.key: entry.value,
      };
    }

    test('keeps the progress reviewed here more recently', () {
      final data = local(DateTime.utc(2026, 11, 5));

      SyncApplier.apply(data, pulled());

      final card = data.lessons.single.vocabularies.single.cardTargetToNative;
      expect(card.id, 'w1-tn');
      expect(card.interval, 7);
      // The same instant, read back as local time since times are saved in
      // UTC (#146).
      expect(
        card.lastReviewed?.isAtSameMomentAs(DateTime.utc(2026, 11, 5)),
        isTrue,
      );
    });

    test('takes the progress reviewed there more recently', () {
      final data = local(DateTime.utc(2026, 11, 1));

      SyncApplier.apply(data, pulled());

      final card = data.lessons.single.vocabularies.single.cardTargetToNative;
      expect(card.id, 'w1-tn');
      expect(card.interval, 2);
    });

    test('takes pulled progress for a card never reviewed here', () {
      final data = local(null);

      SyncApplier.apply(data, pulled());

      final card = data.lessons.single.vocabularies.single.cardTargetToNative;
      expect(card.interval, 2);
    });
  });

  group('the first sync', () {
    SyncAppData withLocalFood() {
      final data = _empty('device-b');
      data.lessons = [
        Lesson(
          targetLanguage: 'ko',
          id: 'local-food',
          title: 'food',
          markdownContent: '# My notes',
          vocabularies: [_word('w1'), _word('only-here')],
        ),
      ];
      return data;
    }

    Map<SyncRecordKey, Map<String, dynamic>> pulledFood() {
      final records = _snapshot(_filled());
      return {
        const SyncRecordKey('lesson', 'l1'):
            records[const SyncRecordKey('lesson', 'l1')]!,
      };
    }

    test('merges a lesson of the same name into the pulled one', () {
      final data = withLocalFood();

      SyncApplier.apply(data, pulledFood(), firstSync: true);

      final lesson = data.lessons.single;
      expect(lesson.id, 'l1');
      expect(lesson.title, 'Food');
      expect(lesson.vocabularies.map((vocab) => vocab.id), [
        'w1',
        'w2',
        'only-here',
      ]);
      expect(lesson.markdownContent, '# My notes');
    });

    test('keeps its own Markdown when the pulled lesson has Markdown', () {
      final data = withLocalFood();
      final records = _snapshot(_filled());

      SyncApplier.apply(data, {
        ...pulledFood(),
        const SyncRecordKey('lesson_md', 'l1'):
            records[const SyncRecordKey('lesson_md', 'l1')]!,
      }, firstSync: true);

      expect(data.lessons.single.markdownContent, '# Food\n\n# My notes');
    });

    test('adds only the Markdown blocks the pulled lesson lacks', () {
      final data = withLocalFood();
      data.lessons.single.markdownContent = '# Food\n\nOnly here.\n';

      SyncApplier.apply(data, {
        ...pulledFood(),
        const SyncRecordKey('lesson_md', 'l1'): {'markdown': '# Food\n'},
      }, firstSync: true);

      expect(data.lessons.single.markdownContent, '# Food\n\nOnly here.\n');
    });

    test('keeps both lessons after the first sync', () {
      final data = withLocalFood();

      SyncApplier.apply(data, pulledFood());

      expect(data.lessons.map((lesson) => lesson.id), ['local-food', 'l1']);
    });

    test('does not merge lessons in different folders', () {
      final data = withLocalFood();
      data.lessons.single.unitTitle = 'Unit 2';

      SyncApplier.apply(data, pulledFood(), firstSync: true);

      expect(data.lessons, hasLength(2));
    });
  });

  group('Reading cards (#470)', () {
    VocabItem readingWord() {
      final word = VocabItem(
        id: 'taberu',
        targetWord: '食べる',
        reading: 'たべる',
        translation: 'to eat',
        pos: 'verbs',
      );
      word.shared.setCard(
        SrsCard(
          id: 'taberu-reading',
          direction: CardDirection.wordToReading,
          interval: 6,
          repetitions: 3,
          status: SrsStatus.review,
          backNotes: 'Not たへる',
        ),
      );
      return word;
    }

    test('sync with their settings and progress, as the other cards do', () {
      final source = _empty('device-a')
        ..lessons.add(
          Lesson(
            id: 'L',
            title: 'L',
            targetLanguage: 'ja',
            vocabularies: [readingWord()],
          ),
        );
      final records = _snapshot(source);
      final vocab = records[const SyncRecordKey(SyncKinds.vocab, 'taberu')]!;
      expect(vocab.containsKey('readingCards'), isFalse);
      expect((vocab['cards'] as Map).keys, contains('wordToReading'));
      expect(
        records[const SyncRecordKey(SyncKinds.card, 'taberu-reading')],
        containsPair('direction', 'wordToReading'),
      );

      final target = _empty('device-b');
      SyncApplier.apply(target, records);
      final card = target.lessons.single.vocabularies.single.cardOf(
        CardDirection.wordToReading,
      )!;
      expect(card.id, 'taberu-reading');
      expect(card.interval, 6);
      expect(card.isEnabled, isTrue);
      expect(card.backNotes, 'Not たへる');
      // The other cards are where they were.
      expect(
        target.lessons.single.vocabularies.single.cardNativeToTarget.direction,
        CardDirection.nativeToTarget,
      );
    });

    test('progress pulled alone goes to the reading card, not the cloze '
        'card', () {
      final word = readingWord();
      final target = _empty('device-b')
        ..lessons.add(
          Lesson(
            id: 'L',
            title: 'L',
            targetLanguage: 'ja',
            vocabularies: [word],
          ),
        );
      final cloze = word.cardNativeToTarget.toJson();
      SyncApplier.apply(target, {
        const SyncRecordKey(SyncKinds.card, 'taberu-reading'): {
          ...word.cardOf(CardDirection.wordToReading)!.toJson(),
          'interval': 20,
          'vocabId': 'taberu',
        },
      });
      expect(word.cardOf(CardDirection.wordToReading)!.interval, 20);
      expect(word.cardNativeToTarget.toJson(), cloze);
    });
  });
}

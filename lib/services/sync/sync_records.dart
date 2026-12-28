import 'dart:collection';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../study/language_activity.dart';
import '../study/new_card_lesson.dart';
import '../../languages/reading_style.dart';
import '../../models/ai_discussion_message.dart';
import '../../models/lesson.dart';
import '../../models/saved_time.dart';
import '../../models/seen_sentence.dart';
import '../../models/sentence.dart';
import '../../models/shared_vocab.dart';
import '../../models/srs_card.dart';
import '../../models/typed_question.dart';
import '../../models/vocab_merge_record.dart';
import '../../models/vocab_split_record.dart';

/// One record the app syncs: its kind and its id on this device. The id the
/// server sees is a keyed hash of these, made when the record is encrypted.
/// See `docs/sync/records.md`.
class SyncRecordKey {
  const SyncRecordKey(this.kind, this.localId);

  /// Parses [storageKey]. A kind never contains `/`, so the first one splits.
  factory SyncRecordKey.parse(String storageKey) {
    final slash = storageKey.indexOf('/');
    if (slash <= 0) {
      throw FormatException('Invalid sync record key "$storageKey".');
    }
    return SyncRecordKey(
      storageKey.substring(0, slash),
      storageKey.substring(slash + 1),
    );
  }

  final String kind;
  final String localId;

  String get storageKey => '$kind/$localId';

  @override
  bool operator ==(Object other) =>
      other is SyncRecordKey && other.kind == kind && other.localId == localId;

  @override
  int get hashCode => Object.hash(kind, localId);

  @override
  String toString() => storageKey;
}

/// The record kinds, as named in `docs/sync/records.md`.
abstract final class SyncKinds {
  static const lesson = 'lesson';
  static const lessonMarkdown = 'lesson_md';
  static const vocab = 'vocab';
  static const card = 'card';
  static const sentence = 'sentence';
  static const merge = 'merge';

  /// One per sense split off a word as a new word (#478).
  static const split = 'split';
  static const discussion = 'discussion';
  static const question = 'question';
  static const activity = 'activity';
  static const lessonOrder = 'lesson_order';
  static const settings = 'settings';

  /// One per language: the lesson its new cards go on from (#225).
  static const newCardLesson = 'new_card_lesson';

  /// One per language and sentence a review card has shown (#584), by
  /// [seenSentenceId].
  static const seenSentence = 'seen_sentence';

  /// The local id of a [seenSentence] record: `<Lesson.languageKey>:<id>`.
  static String seenSentenceId(String language, String sentenceId) =>
      '$language:$sentenceId';

  /// One per language that has its own size, by `Lesson.languageKey`: the
  /// 24-hour review limit (`size`, null for no limit). Apart from `settings`,
  /// so a change in one language never overwrites another's (#494).
  static const languageMaxReviews = 'language_max_reviews';

  /// The same for the new-card limit.
  static const languageMaxNewCards = 'language_max_new_cards';

  /// One per language with AI instructions of its own, by
  /// `Lesson.aiInstructionsKeyOf`: their `text` (#494).
  static const languageAiInstructions = 'language_ai_instructions';

  /// One per language whose readings aren't shown the default way, by
  /// `Lesson.languageKey`: its `style` (`ReadingStyle.toJson`).
  static const languageReadingStyle = 'language_reading_style';

  /// Many records in one server record, written for a large push such as a
  /// first sync (see "Packs" in `docs/sync/records.md`). Never a record of the
  /// app.
  static const pack = 'pack';

  /// Kept when nothing uses them any more: whether a word is still used
  /// depends on every device, so removing one could lose progress. A seen
  /// sentence's record is dropped here once its sentence is gone, which may
  /// only be because the sentence itself wasn't pulled yet.
  static const keptWhenUnused = {vocab, card, seenSentence};

  /// A change made on this device and not pushed yet is kept over a pulled
  /// deletion, however their times compare. Another device deletes a
  /// sentence when it merges duplicates, and an edit of the copy it removed
  /// must not be lost.
  static const editsBeatDeletion = {sentence};
}

/// Settings that sync. Device-only preferences are not in here.
class SyncSettings {
  const SyncSettings({
    required this.maxReviews24h,
    required this.maxNewCards24h,
    this.languageMaxReviews24h = const {},
    this.languageMaxNewCards24h = const {},
    required this.autoplayAudio,
    required this.pronunciationOptions,
    this.readingStyles = const {},
    this.showAi = true,
    this.aiInstructions = '',
    this.languageAiInstructions = const {},
  });

  /// The limits' default sizes, null for no limit. 0 is a size: an app
  /// from before #331 reads it as no limit.
  final int? maxReviews24h;
  final int? maxNewCards24h;

  /// The limits' sizes of languages that have their own, by
  /// `Lesson.languageKey`. Each syncs as a record of its own
  /// ([SyncKinds.languageMaxReviews]), not in [toJson].
  final Map<String, int?> languageMaxReviews24h;
  final Map<String, int?> languageMaxNewCards24h;
  final bool autoplayAudio;
  final Set<String> pronunciationOptions;

  /// How readings are shown in the languages where the learner chose, by
  /// `Lesson.languageKey`. Each syncs as a record of its own
  /// ([SyncKinds.languageReadingStyle]), not in [toJson].
  final Map<String, ReadingStyle> readingStyles;

  /// Whether AI features are shown, and the learner's own instructions added
  /// to every AI chat. The DeepSeek key is a secret and never syncs.
  final bool showAi;
  final String aiInstructions;

  /// The learner's instructions for one language each, by
  /// `Lesson.aiInstructionsKeyOf`, added only to that language's chats. Each
  /// syncs as a record of its own ([SyncKinds.languageAiInstructions]), not
  /// in [toJson].
  final Map<String, String> languageAiInstructions;

  Map<String, dynamic> toJson() => {
    'maxReviews24h': maxReviews24h,
    'maxNewCards24h': maxNewCards24h,
    'autoplayAudio': autoplayAudio,
    'pronunciationOptions': pronunciationOptions.toList()..sort(),
    'showAi': showAi,
    'aiInstructions': aiInstructions,
  };
}

/// Builds the contents of every record from the app's state.
abstract final class SyncSnapshot {
  /// Fields of a vocabulary entry that belong to its shared [SyncKinds.vocab]
  /// and [SyncKinds.card] records instead of the lesson.
  static const _sharedEntryFields = {
    'audioUrl',
    'useAudio',
    SharedVocab.ttsField,
    'notes',
    'disambiguation',
    'cardTargetToNative',
    'cardNativeToTarget',
    SharedVocab.readingCardsField,
  };

  /// Card fields that are settings, kept in [SyncKinds.vocab] so that editing
  /// them does not conflict with a review.
  static const _cardSettingFields = {
    'isEnabled',
    'isSuspended',
    'suspendedAt',
    'frontHint',
    'backNotes',
  };

  /// The contents of every record, as a read-only map whose keys are the
  /// records that exist now. Each record's contents are built the first time
  /// they are read, from the app's objects as they are then, and kept, so
  /// that a sync that reads a few records, or reads them in slices
  /// ([SyncChangeTracker.trackInSlices]), does not build the whole library at
  /// once on the UI isolate (#371).
  static Map<SyncRecordKey, Map<String, dynamic>> build({
    required List<Lesson> lessons,
    required List<Sentence> sentences,
    required List<VocabMergeRecord> mergeHistory,
    List<VocabSplitRecord> splitHistory = const [],
    required Map<String, List<AiDiscussionMessage>> aiDiscussions,
    Map<String, TypedQuestion> typedQuestions = const {},
    required Map<String, int> lessonOrder,
    required SyncSettings settings,
    required Map<DateTime, int> dailyReviewCounts,
    Map<DateTime, Map<SrsRating, int>> dailyRatingCounts = const {},
    Map<DateTime, int> dailyNewCardCounts = const {},
    required List<DateTime> reviewTimestamps,
    LanguageActivity? languageActivity,
    Map<String, NewCardLesson> newCardLessons = const {},
    Map<String, Map<String, SeenSentence>> seenSentences = const {},
    required String deviceId,
  }) {
    final records = <SyncRecordKey, Map<String, dynamic> Function()>{};
    void add(String kind, String id, Map<String, dynamic> Function() data) =>
        records[SyncRecordKey(kind, id)] = data;

    for (final lesson in lessons) {
      // Which words the lesson holds is taken now, with the keys; their
      // contents when read.
      final vocabularies = List.of(lesson.vocabularies);
      add(SyncKinds.lesson, lesson.id, () {
        // The lesson's fields, and its words as taken above, each encoded
        // once (#397).
        final json = lesson.toJsonWithWords(const []);
        json['vocabularies'] = [
          for (final vocab in vocabularies)
            Map<String, dynamic>.from(vocab.toJson())
              ..removeWhere((key, _) => _sharedEntryFields.contains(key)),
        ];
        return json;
      });
      if (lesson.markdownContent.isNotEmpty) {
        add(SyncKinds.lessonMarkdown, lesson.id, () {
          return {'markdown': lesson.markdownContent};
        });
      }

      for (final vocab in vocabularies) {
        final key = SyncRecordKey(SyncKinds.vocab, vocab.id);
        if (records.containsKey(key)) continue;
        // Reading cards (#470) sync as the other two do: their settings
        // under `cards` by direction, their progress as card records.
        final cards = vocab.cards.toList();
        records[key] = () {
          final shared = Map<String, dynamic>.from(vocab.shared.toJson())
            ..remove('cardTargetToNative')
            ..remove('cardNativeToTarget')
            ..remove(SharedVocab.readingCardsField);
          shared['cards'] = {
            for (final card in vocab.cards)
              card.direction.name: _cardSettings(card),
          };
          return shared;
        };
        for (final card in cards) {
          add(
            SyncKinds.card,
            card.id,
            () => {
              ...Map<String, dynamic>.from(card.toJson())
                ..removeWhere((key, _) => _cardSettingFields.contains(key)),
              'vocabId': vocab.id,
            },
          );
        }
      }
    }

    for (final sentence in sentences) {
      add(SyncKinds.sentence, sentence.id, sentence.toJson);
    }
    for (final record in mergeHistory) {
      add(SyncKinds.merge, record.id, record.toJson);
    }
    for (final record in splitHistory) {
      add(SyncKinds.split, record.id, record.toJson);
    }
    for (final entry in aiDiscussions.entries) {
      final messages = entry.value;
      add(SyncKinds.discussion, entry.key, () {
        return {
          'messages': [for (final message in messages) message.toJson()],
        };
      });
    }

    for (final entry in typedQuestions.entries) {
      add(SyncKinds.question, entry.key, entry.value.toJson);
    }
    for (final entry in newCardLessons.entries) {
      add(SyncKinds.newCardLesson, entry.key, entry.value.toJson);
    }
    for (final MapEntry(key: language, value: seen) in seenSentences.entries) {
      for (final MapEntry(key: id, value: record) in seen.entries) {
        add(
          SyncKinds.seenSentence,
          SyncKinds.seenSentenceId(language, id),
          record.toJson,
        );
      }
    }

    for (final entry in dailyReviewCounts.entries) {
      final day = _dayKey(entry.key);
      final count = entry.value;
      final ratingCounts = dailyRatingCounts[entry.key] ?? const {};
      final newCards = dailyNewCardCounts[entry.key] ?? 0;
      final date = DateTime(entry.key.year, entry.key.month, entry.key.day);
      add(SyncKinds.activity, '$deviceId:$day', () {
        final ratings = ratingCountsToJson(ratingCounts);
        final languages =
            languageActivity?.recordJson(date) ?? const <String, dynamic>{};
        return {
          'day': day,
          'count': count,
          // Left out when there are none, as on days counted before these
          // were, so those records do not change.
          if (ratings.isNotEmpty) 'ratings': ratings,
          if (newCards > 0) 'newCards': newCards,
          'reviews': [
            for (final time in reviewTimestamps)
              if (_dayKey(time) == day) time.toUtc().toIso8601String(),
          ]..sort(),
          // Each language's share of the above, for reviews made since
          // languages were recorded. Left out when there is none, so older
          // records do not change.
          if (languages.isNotEmpty) 'languages': languages,
        };
      });
    }

    add(SyncKinds.lessonOrder, SyncKinds.lessonOrder, () {
      return {'order': lessonOrder};
    });
    add(SyncKinds.settings, SyncKinds.settings, settings.toJson);
    for (final entry in settings.languageMaxReviews24h.entries) {
      final size = entry.value;
      add(SyncKinds.languageMaxReviews, entry.key, () => {'size': size});
    }
    for (final entry in settings.languageMaxNewCards24h.entries) {
      final size = entry.value;
      add(SyncKinds.languageMaxNewCards, entry.key, () => {'size': size});
    }
    for (final entry in settings.languageAiInstructions.entries) {
      final text = entry.value;
      add(SyncKinds.languageAiInstructions, entry.key, () => {'text': text});
    }
    for (final entry in settings.readingStyles.entries) {
      final style = entry.value.toJson();
      add(SyncKinds.languageReadingStyle, entry.key, () => {'style': style});
    }
    return _LazySnapshot(records);
  }

  /// When the record [key] with [data] last really changed, in milliseconds,
  /// as far as its contents tell: a card's last review, a discussion's last
  /// message, when a typed question was last used, when a language's new
  /// cards last started in a lesson, or when a sentence was last shown. 0 when they do not tell, so a copy already on the server
  /// wins over it.
  static int knownChangeTime(SyncRecordKey key, Map<String, dynamic> data) {
    int at(Object? value) => value is String
        ? DateTime.tryParse(value)?.millisecondsSinceEpoch ?? 0
        : 0;
    switch (key.kind) {
      case SyncKinds.card:
        return at(data['lastReviewed']);
      case SyncKinds.question:
        return at(data['lastUsed']);
      case SyncKinds.newCardLesson:
        return at(data['at']);
      case SyncKinds.seenSentence:
        return at(data['lastShown']);
      case SyncKinds.discussion:
        final messages = data['messages'];
        if (messages is! List) return 0;
        return messages
            .map((message) => message is Map ? at(message['createdAt']) : 0)
            .fold(0, (latest, time) => time > latest ? time : latest);
      default:
        return 0;
    }
  }

  /// A hash of [data] that does not depend on the order of map keys: the
  /// first 16 bytes (128 bits) of its SHA-256, as base64url without padding,
  /// 22 characters. It is only compared for equality on this device, in the
  /// sync state, and never sent, so 128 bits is plenty and keeps the sync
  /// state small.
  static String hash(Map<String, dynamic> data) => _shortHash(
    sha256.convert(utf8.encode(jsonEncode(_canonical(data)))).bytes,
  );

  /// The [hash] of the data whose full SHA-256 is [hex], 64 hexadecimal
  /// digits, as sync states saved before hashes were shortened hold. Anything
  /// else, such as the empty hash of a deletion, is returned as it is.
  static String shortenHexHash(String hex) {
    if (!_fullHexHash.hasMatch(hex)) return hex;
    return _shortHash([
      for (var i = 0; i < _shortHashBytes * 2; i += 2)
        int.parse(hex.substring(i, i + 2), radix: 16),
    ]);
  }

  static const _shortHashBytes = 16;
  static final _fullHexHash = RegExp(r'^[0-9a-f]{64}$');

  static String _shortHash(List<int> digest) =>
      base64Url.encode(digest.sublist(0, _shortHashBytes)).replaceAll('=', '');

  static Map<String, dynamic> _cardSettings(SrsCard card) => {
    'id': card.id,
    'isEnabled': card.isEnabled,
    'isSuspended': card.isSuspended,
    // Left out when unset, so records saved before it was kept keep their
    // hash.
    if (card.suspendedAt != null) 'suspendedAt': savedTime(card.suspendedAt!),
    'frontHint': card.frontHint,
    'backNotes': card.backNotes,
  };

  static String _dayKey(DateTime time) {
    final local = time.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.year.toString().padLeft(4, '0')}-'
        '${two(local.month)}-${two(local.day)}';
  }

  static Object? _canonical(Object? value) {
    if (value is Map) {
      final keys = value.keys.map((key) => key.toString()).toList()..sort();
      return {for (final key in keys) key: _canonical(value[key])};
    }
    if (value is List) return [for (final item in value) _canonical(item)];
    return value;
  }
}

/// The map [SyncSnapshot.build] returns: its keys are fixed when it is made,
/// and each record's contents are built when first read, then kept.
class _LazySnapshot
    extends UnmodifiableMapBase<SyncRecordKey, Map<String, dynamic>> {
  _LazySnapshot(this._builders);

  final Map<SyncRecordKey, Map<String, dynamic> Function()> _builders;
  final _built = <SyncRecordKey, Map<String, dynamic>>{};

  @override
  Iterable<SyncRecordKey> get keys => _builders.keys;

  @override
  int get length => _builders.length;

  @override
  bool containsKey(Object? key) => _builders.containsKey(key);

  @override
  Map<String, dynamic>? operator [](Object? key) {
    if (key is! SyncRecordKey) return null;
    final build = _builders[key];
    if (build == null) return null;
    return _built[key] ??= build();
  }
}

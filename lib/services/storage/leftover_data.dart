/// Saved data that deleting lessons or words leaves behind: sentences no
/// word uses any more, and AI chats about words or lessons that are gone.
/// Deleting keeps them; this finds them so the person can remove them, when
/// deleting (#353) or later from Settings → Storage, which also offers the
/// other sentences no word uses (#418).
library;

import 'dart:collection';
import 'dart:convert';

import '../../models/ai_discussion_message.dart';
import '../../models/lesson.dart';
import '../../models/sentence.dart';
import '../../models/vocab_item.dart';
import '../ai/ai_discussion_search.dart';
import '../ai/lesson_ai_prompt.dart';

/// Sentences and AI chats that could be removed, with their size.
class Leftovers {
  const Leftovers({
    this.sentenceIds = const {},
    this.discussionIds = const {},
    this.sentenceBytes = 0,
    this.discussionBytes = 0,
  });

  static const none = Leftovers();

  /// Ids of pool sentences no word uses.
  final Set<String> sentenceIds;

  /// Keys of saved AI chats whose word or lesson is gone.
  final Set<String> discussionIds;

  /// About how much saved data [sentenceIds] take, in bytes of JSON.
  final int sentenceBytes;

  /// About how much saved data [discussionIds] take, in bytes of JSON.
  final int discussionBytes;

  bool get isEmpty => sentenceIds.isEmpty && discussionIds.isEmpty;
}

/// Pool sentences no word uses that [LeftoverData.orphaned] does not offer:
/// those of lessons that are still there, and those added by hand (#418).
/// Unlike leftovers they can still show: a review of a word with no sentence
/// of its own picks any pool sentence that contains the word.
class UnlinkedSentences {
  const UnlinkedSentences({
    this.ofLessons = Leftovers.none,
    this.byHand = Leftovers.none,
  });

  static const none = UnlinkedSentences();

  /// Sentences that came with a lesson that is still there.
  final Leftovers ofLessons;

  /// Sentences added to the pool by hand ([Sentence.lessonId] null).
  final Leftovers byHand;

  bool get isEmpty => ofLessons.isEmpty && byHand.isEmpty;
}

/// Finds [Leftovers]. Only sentences that came with a lesson count: one
/// added to the pool by hand ([Sentence.lessonId] null) is kept for itself,
/// whether a word uses it or not.
class LeftoverData {
  /// What deleting [deletedLessonIds] and [deletedVocab] from [lessons]
  /// would leave behind, worked out before anything is deleted.
  /// [deletedVocab] is matched by identity: words in the deleted lessons
  /// need not be listed.
  ///
  /// A sentence is offered when, once deleted, no word uses it and it came
  /// with a deleted lesson, or with the lesson a deleted word was in (or a
  /// lesson already gone) while that word used it. A chat is offered when it
  /// is about a deleted lesson, or about a deleted word whose id no word
  /// that stays has.
  static Leftovers ofDeletion({
    required List<Lesson> lessons,
    required List<Sentence> sentences,
    required Map<String, List<AiDiscussionMessage>> aiDiscussions,
    Set<String> deletedLessonIds = const {},
    Iterable<VocabItem> deletedVocab = const [],
  }) {
    final deletedWords = HashSet<VocabItem>.identity()..addAll(deletedVocab);
    final remainingLessonIds = <String>{};
    final remainingVocabIds = <String>{};
    final linkedAfter = <String>{};
    final deletedVocabIds = <String>{};
    final linkedByDeleted = <String>{};
    // Lessons that lose words: the deleted ones, and those of deleted words.
    final ownerLessonIds = <String>{...deletedLessonIds};
    for (final lesson in lessons) {
      final lessonDeleted = deletedLessonIds.contains(lesson.id);
      if (!lessonDeleted) remainingLessonIds.add(lesson.id);
      for (final vocab in lesson.vocabularies) {
        if (lessonDeleted || deletedWords.contains(vocab)) {
          deletedVocabIds.add(vocab.id);
          linkedByDeleted.addAll(vocab.sentenceIds);
          ownerLessonIds.add(lesson.id);
        } else {
          remainingVocabIds.add(vocab.id);
          linkedAfter.addAll(vocab.sentenceIds);
        }
      }
    }

    bool offered(Sentence sentence) {
      final lessonId = sentence.lessonId;
      if (lessonId == null || linkedAfter.contains(sentence.id)) return false;
      if (deletedLessonIds.contains(lessonId)) return true;
      return linkedByDeleted.contains(sentence.id) &&
          (ownerLessonIds.contains(lessonId) ||
              !remainingLessonIds.contains(lessonId));
    }

    return _measure(
      sentences: [
        for (final sentence in sentences)
          if (offered(sentence)) sentence,
      ],
      aiDiscussions: aiDiscussions,
      discussionIds: {
        for (final id in aiDiscussions.keys)
          if (_discussionGone(
            id,
            lessonGone: deletedLessonIds.contains,
            vocabGone: (vocabId) =>
                deletedVocabIds.contains(vocabId) &&
                !remainingVocabIds.contains(vocabId),
          ))
            id,
      },
    );
  }

  /// Everything already left behind in [lessons]: sentences that came with
  /// a lesson that is gone and that no word uses, and chats about a word or
  /// lesson that is gone.
  ///
  /// A sentence of a lesson that is still there is kept even when no word
  /// uses it: it is one of the lesson's pool sentences.
  static Leftovers orphaned({
    required List<Lesson> lessons,
    required List<Sentence> sentences,
    required Map<String, List<AiDiscussionMessage>> aiDiscussions,
  }) {
    final lessonIds = <String>{};
    final vocabIds = <String>{};
    final linked = <String>{};
    for (final lesson in lessons) {
      lessonIds.add(lesson.id);
      for (final vocab in lesson.vocabularies) {
        vocabIds.add(vocab.id);
        linked.addAll(vocab.sentenceIds);
      }
    }
    return _measure(
      sentences: [
        for (final sentence in sentences)
          if (sentence.lessonId != null &&
              !lessonIds.contains(sentence.lessonId) &&
              !linked.contains(sentence.id))
            sentence,
      ],
      aiDiscussions: aiDiscussions,
      discussionIds: {
        for (final id in aiDiscussions.keys)
          if (_discussionGone(
            id,
            lessonGone: (lessonId) => !lessonIds.contains(lessonId),
            vocabGone: (vocabId) => !vocabIds.contains(vocabId),
          ))
            id,
      },
    );
  }

  /// The sentences no word in [lessons] uses, apart from those
  /// [orphaned] finds: of a lesson in [lessons], or added by hand.
  static UnlinkedSentences unlinked({
    required List<Lesson> lessons,
    required List<Sentence> sentences,
  }) {
    final lessonIds = <String>{};
    final linked = <String>{};
    for (final lesson in lessons) {
      lessonIds.add(lesson.id);
      for (final vocab in lesson.vocabularies) {
        linked.addAll(vocab.sentenceIds);
      }
    }
    final ofLessons = <Sentence>[];
    final byHand = <Sentence>[];
    for (final sentence in sentences) {
      if (linked.contains(sentence.id)) continue;
      final lessonId = sentence.lessonId;
      if (lessonId == null) {
        byHand.add(sentence);
      } else if (lessonIds.contains(lessonId)) {
        ofLessons.add(sentence);
      }
    }
    if (ofLessons.isEmpty && byHand.isEmpty) return UnlinkedSentences.none;
    return UnlinkedSentences(
      ofLessons: _measureSentences(ofLessons),
      byHand: _measureSentences(byHand),
    );
  }

  static Leftovers _measureSentences(List<Sentence> sentences) => _measure(
    sentences: sentences,
    aiDiscussions: const {},
    discussionIds: const {},
  );

  static bool _discussionGone(
    String id, {
    required bool Function(String lessonId) lessonGone,
    required bool Function(String vocabId) vocabGone,
  }) {
    if (LessonAiPrompt.isLessonDiscussion(id)) {
      return lessonGone(LessonAiPrompt.lessonIdFrom(id));
    }
    final vocabId = AiDiscussionIds.vocabIdFrom(id);
    return vocabId != null && vocabGone(vocabId);
  }

  static Leftovers _measure({
    required List<Sentence> sentences,
    required Map<String, List<AiDiscussionMessage>> aiDiscussions,
    required Set<String> discussionIds,
  }) {
    if (sentences.isEmpty && discussionIds.isEmpty) return Leftovers.none;
    var sentenceBytes = 0;
    for (final sentence in sentences) {
      sentenceBytes += _bytes(sentence.toJson());
    }
    var discussionBytes = 0;
    for (final id in discussionIds) {
      discussionBytes += _bytes([
        for (final message in aiDiscussions[id]!) message.toJson(),
      ]);
    }
    return Leftovers(
      sentenceIds: {for (final sentence in sentences) sentence.id},
      discussionIds: discussionIds,
      sentenceBytes: sentenceBytes,
      discussionBytes: discussionBytes,
    );
  }

  static int _bytes(Object json) => utf8.encode(jsonEncode(json)).length;
}

/// [bytes] as a short size for people: `820 B`, `12 KB`, `3.4 MB`.
String formatDataSize(int bytes) {
  if (bytes < 1000) return '$bytes B';
  if (bytes < 1000 * 1000) return '${(bytes / 1000).round()} KB';
  final mb = bytes / (1000 * 1000);
  return '${mb.toStringAsFixed(mb < 10 ? 1 : 0)} MB';
}

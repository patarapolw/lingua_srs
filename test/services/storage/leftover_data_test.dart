import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/ai_discussion_message.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/services/ai/ai_discussion_search.dart';
import 'package:lingua_srs/services/ai/lesson_ai_prompt.dart';
import 'package:lingua_srs/services/storage/leftover_data.dart';

VocabItem _word(String id, List<String> sentenceIds, {String section = ''}) =>
    VocabItem(
      id: id,
      targetWord: id,
      translation: id,
      pos: 'noun',
      sectionPath: section.isEmpty ? null : [section],
      sentenceIds: sentenceIds,
    );

Sentence _sentence(String id, String? lessonId) => Sentence(
  id: id,
  targetText: 'text $id',
  translationText: 'translation $id',
  lessonId: lessonId,
);

const _message = [AiDiscussionMessage(role: 'user', content: 'Why?')];

void main() {
  group('LeftoverData.ofDeletion', () {
    late Lesson first;
    late Lesson second;
    late List<Sentence> sentences;
    late Map<String, List<AiDiscussionMessage>> chats;

    setUp(() {
      first = Lesson(
        id: 'L1',
        title: 'First',
        targetLanguage: 'ko',
        vocabularies: [
          _word('only', ['s-only'], section: 'A'),
          _word('shared', ['s-shared'], section: 'B'),
        ],
      );
      second = Lesson(
        id: 'L2',
        title: 'Second',
        targetLanguage: 'ko',
        vocabularies: [
          _word('shared', ['s-shared']),
          _word('other', ['s-other']),
        ],
      );
      sentences = [
        _sentence('s-only', 'L1'),
        _sentence('s-shared', 'L1'),
        _sentence('s-other', 'L2'),
        // Of the lesson, but no word uses it.
        _sentence('s-unlinked', 'L1'),
        // Added by hand; a word of the deleted lesson used it.
        _sentence('s-hand', null),
      ];
      first.vocabularies.first.sentenceIds.add('s-hand');
      chats = {
        AiDiscussionIds.forVocab('only'): _message,
        'only:s-only': _message,
        AiDiscussionIds.forVocab('shared'): _message,
        AiDiscussionIds.forVocab('other'): _message,
        LessonAiPrompt.discussionId('L1'): _message,
        LessonAiPrompt.discussionId('L2'): _message,
      };
    });

    test('deleting a lesson offers what only it used', () {
      final leftovers = LeftoverData.ofDeletion(
        lessons: [first, second],
        sentences: sentences,
        aiDiscussions: chats,
        deletedLessonIds: {'L1'},
      );

      expect(leftovers.sentenceIds, {'s-only', 's-unlinked'});
      expect(leftovers.discussionIds, {
        AiDiscussionIds.forVocab('only'),
        'only:s-only',
        LessonAiPrompt.discussionId('L1'),
      });
      expect(leftovers.sentenceBytes, greaterThan(0));
      expect(leftovers.discussionBytes, greaterThan(0));
    });

    test('deleting a section offers what only its words used', () {
      final leftovers = LeftoverData.ofDeletion(
        lessons: [first, second],
        sentences: sentences,
        aiDiscussions: chats,
        deletedVocab: [first.vocabularies.first],
      );

      // Not s-unlinked: no deleted word used it, and its lesson stays.
      expect(leftovers.sentenceIds, {'s-only'});
      expect(leftovers.discussionIds, {
        AiDiscussionIds.forVocab('only'),
        'only:s-only',
      });
    });

    test('a word that another lesson has keeps its chats and sentences', () {
      final leftovers = LeftoverData.ofDeletion(
        lessons: [first, second],
        sentences: sentences,
        aiDiscussions: chats,
        deletedVocab: [first.vocabularies.last],
      );

      expect(leftovers.isEmpty, isTrue);
    });

    test('a word deleted from its last lesson takes the sentences that came '
        'with it in another lesson', () {
      // As after it was deleted from the first lesson, which stays.
      first.vocabularies.removeLast();
      final leftovers = LeftoverData.ofDeletion(
        lessons: [first, second],
        sentences: sentences,
        aiDiscussions: chats,
        deletedVocab: [second.vocabularies.first],
      );

      expect(leftovers.sentenceIds, {'s-shared'});
    });

    test('words are matched by identity, not id', () {
      final copy = _word('shared', ['s-shared']);
      final leftovers = LeftoverData.ofDeletion(
        lessons: [first, second],
        sentences: sentences,
        aiDiscussions: chats,
        deletedVocab: [copy],
      );

      expect(leftovers.isEmpty, isTrue);
    });
  });

  group('LeftoverData.orphaned', () {
    test('finds sentences and chats of lessons and words that are gone', () {
      final lesson = Lesson(
        id: 'L1',
        title: 'Kept',
        targetLanguage: 'ko',
        vocabularies: [
          // A word still uses s-used, whose lesson is gone.
          _word('kept', ['s-kept', 's-used']),
        ],
      );
      final leftovers = LeftoverData.orphaned(
        lessons: [lesson],
        sentences: [
          _sentence('s-kept', 'L1'),
          _sentence('s-pool', 'L1'),
          _sentence('s-hand', null),
          _sentence('s-gone', 'L-gone'),
          _sentence('s-used', 'L-gone'),
        ],
        aiDiscussions: {
          AiDiscussionIds.forVocab('kept'): _message,
          AiDiscussionIds.forVocab('gone'): _message,
          'gone:s-gone': _message,
          LessonAiPrompt.discussionId('L1'): _message,
          LessonAiPrompt.discussionId('L-gone'): _message,
        },
      );
      expect(leftovers.sentenceIds, {'s-gone'});
      expect(leftovers.discussionIds, {
        AiDiscussionIds.forVocab('gone'),
        'gone:s-gone',
        LessonAiPrompt.discussionId('L-gone'),
      });
    });

    test('nothing left behind is empty', () {
      expect(
        LeftoverData.orphaned(
          lessons: const [],
          sentences: const [],
          aiDiscussions: const {},
        ),
        same(Leftovers.none),
      );
    });
  });

  group('LeftoverData.unlinked', () {
    test('finds unused sentences of current lessons and added by hand', () {
      final lesson = Lesson(
        id: 'L1',
        title: 'First',
        targetLanguage: 'ko',
        vocabularies: [
          _word('kept', ['s-kept', 's-hand-used']),
        ],
      );
      final unlinked = LeftoverData.unlinked(
        lessons: [lesson],
        sentences: [
          _sentence('s-kept', 'L1'),
          _sentence('s-pool', 'L1'),
          _sentence('s-hand', null),
          _sentence('s-hand-used', null),
          // Of a deleted lesson: LeftoverData.orphaned offers it.
          _sentence('s-gone', 'L-gone'),
        ],
      );
      expect(unlinked.ofLessons.sentenceIds, {'s-pool'});
      expect(unlinked.byHand.sentenceIds, {'s-hand'});
      expect(unlinked.ofLessons.discussionIds, isEmpty);
      expect(unlinked.ofLessons.sentenceBytes, greaterThan(0));
      expect(unlinked.byHand.sentenceBytes, greaterThan(0));
      expect(unlinked.isEmpty, isFalse);
    });

    test('every sentence used is none', () {
      final lesson = Lesson(
        id: 'L1',
        title: 'First',
        targetLanguage: 'ko',
        vocabularies: [
          _word('kept', ['s-kept']),
        ],
      );
      expect(
        LeftoverData.unlinked(
          lessons: [lesson],
          sentences: [_sentence('s-kept', 'L1')],
        ),
        same(UnlinkedSentences.none),
      );
    });
  });

  test('formatDataSize', () {
    expect(formatDataSize(820), '820 B');
    expect(formatDataSize(12345), '12 KB');
    expect(formatDataSize(3400000), '3.4 MB');
    expect(formatDataSize(42000000), '42 MB');
  });
}

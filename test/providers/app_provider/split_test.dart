import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/models/vocab_split_record.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/ai/vocab_ai_service.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

import '../../support/shared_vocab_fixtures.dart';
import '../../support/unit_test_storage.dart';

const _lesson = '''
---
target: zh-CN
vocabulary:
  verbs:
    - zh: 行
      pinyin: xing2
      en: to walk; to go
      examples:
        - zh: 我们**行**走了很久。
          en: We walked for a long time.
        - zh: 我在银**行**工作。
          en: I work at a bank.
---
# Split senses
''';

const NewWordSuggestion _hang = (
  word: '行',
  meaning: 'row; firm',
  reading: 'hang2',
  kanji: null,
  notes: '',
  savedExamples: <int>[1],
  newExamples: <ExampleSentence>[],
);

void main() {
  setUpUnitTestStorage();

  late AppProvider provider;
  late Lesson lesson;
  late VocabItem xing;

  setUp(() async {
    provider = await newProvider();
    lesson = await provider.importYaml(_lesson);
    xing = lesson.vocabularies.single;
  });
  tearDown(() => provider.dispose());

  /// Saves 行 háng as a word split off 行 xíng, as the word editor does: it
  /// keeps xíng's second example, and gets a new one, added to the pool.
  Future<(VocabItem, VocabSplitRecord, Sentence)> splitHang({
    NewWordSuggestion? suggestion = _hang,
  }) async {
    final added = await provider.addSentenceToPool(
      Sentence(targetText: '这家银行很大。', translationText: 'This bank is big.'),
    );
    final hang = xing.copyAsNewWord()
      ..translation = 'row'
      ..reading = 'hang2'
      ..sentenceIds = [xing.sentenceIds[1], added.id];
    await provider.addVocabToLesson(lesson.id, hang);
    final record = await provider.recordSplit(
      original: xing,
      word: hang,
      lessonId: lesson.id,
      suggestion: suggestion,
      addedSentenceIds: [added.id],
    );
    return (hang, record, added);
  }

  test(
    'records the pair, the senses, and whether an AI suggested it',
    () async {
      final (hang, record, added) = await splitHang();
      expect(provider.splitHistory, [record]);
      expect(record.originalId, xing.id);
      expect(record.newId, hang.id);
      expect(record.lessonId, lesson.id);
      expect(record.isAi, isTrue);
      expect(
        record.original,
        const SplitSense(
          word: '行',
          meaning: 'to walk; to go',
          reading: 'xing2',
        ),
      );
      expect(
        record.suggested,
        const SplitSense(word: '行', meaning: 'row; firm', reading: 'hang2'),
      );
      expect(
        record.saved,
        const SplitSense(word: '行', meaning: 'row', reading: 'hang2'),
      );
      expect(record.addedSentenceIds, [added.id]);
    },
  );

  test('a copy typed in by hand is recorded as manual', () async {
    final (_, record, _) = await splitHang(suggestion: null);
    expect(record.isAi, isFalse);
    expect(record.suggested, isNull);
  });

  test('the history is kept after a restart, newest first', () async {
    final (_, first, _) = await splitHang();
    final (_, second, _) = await splitHang(suggestion: null);
    final again = await reload();
    addTearDown(again.dispose);
    expect([for (final r in again.splitHistory) r.id], [second.id, first.id]);
    expect(again.splitHistory.last.suggested, first.suggested);
  });

  test('knows which words were split apart, either way round', () async {
    final (hang, _, _) = await splitHang();
    expect(provider.isSplitPair(xing.id, hang.id), isTrue);
    expect(provider.isSplitPair(hang.id, xing.id), isTrue);
    expect(provider.isSplitPair(xing.id, 'other'), isFalse);
    expect(provider.isSplitPair(xing.id, xing.id), isFalse);
  });

  group('later AI suggestions', () {
    test('know the words split apart, from any of them', () async {
      expect(provider.splitSensesOf(xing.id), isEmpty);
      final (hang, _, _) = await splitHang();
      final able = xing.copyAsNewWord()..translation = 'capable';
      await provider.addVocabToLesson(lesson.id, able);
      await provider.recordSplit(
        original: xing,
        word: able,
        lessonId: lesson.id,
      );
      List<String> senses(VocabItem word) => [
        for (final sense in provider.splitSensesOf(word.id)) sense.meaning,
      ];
      expect(senses(xing), ['row', 'capable']);
      // Two words split off the same one.
      expect(senses(hang), ['to walk; to go', 'capable']);

      // As it is saved now, and gone once deleted.
      hang.translation = 'row; line';
      expect(senses(xing), ['row; line', 'capable']);
      lesson.vocabularies.remove(able);
      expect(senses(xing), ['row; line']);
    });

    test('a sense already split off is known by what the AI called it, or '
        'by what was saved', () async {
      NewWordSuggestion sense(String meaning) => (
        word: '行',
        meaning: meaning,
        reading: null,
        kanji: null,
        notes: '',
        savedExamples: const [],
        newExamples: const [],
      );
      expect(provider.isSplitOff(xing.id, _hang), isFalse);
      final (_, record, _) = await splitHang();
      expect(provider.isSplitOff(xing.id, _hang), isTrue);
      expect(provider.isSplitOff(xing.id, sense('Row')), isTrue);
      expect(provider.isSplitOff(xing.id, sense('capable')), isFalse);
      await provider.undoSplit(record.id);
      expect(provider.isSplitOff(xing.id, _hang), isFalse);
    });

    test('Split off another sense leaves them out', () async {
      await splitHang();
      await provider.setDeepSeekApiKey('k');
      late String asked;
      final client = MockClient((request) async {
        asked = utf8.decode(request.bodyBytes);
        final content = jsonEncode({
          'new_words': [
            {'target': '行', 'meaning': 'row; firm', 'reading': 'hang2'},
            {'target': '行', 'meaning': 'capable'},
          ],
        });
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': content},
                },
              ],
            }),
          ),
          200,
        );
      });
      final senses = await provider.suggestOtherSenses(
        xing,
        savedExamples: const [],
        client: client,
      );
      expect(asked, contains('already has these other senses'));
      expect([for (final sense in senses) sense.meaning], ['capable']);
    });
  });

  test(
    'either word lists the split to undo, until the new word is gone',
    () async {
      final (hang, record, _) = await splitHang();
      expect(provider.undoableSplitsOf(xing.id), [record]);
      expect(provider.undoableSplitsOf(hang.id), [record]);
      expect(provider.splitInto(hang.id), record);
      await provider.deleteVocab(lesson.id, hang);
      expect(provider.undoableSplitsOf(xing.id), isEmpty);
      expect(provider.undoableSplitsOf(hang.id), isEmpty);
    },
  );

  group('undo', () {
    test('says what goes, before undoing', () async {
      final (hang, record, _) = await splitHang();
      var preview = provider.splitUndoPreview(record);
      expect(preview.found, isTrue);
      expect(preview.reviews, 0);
      expect(preview.edited, isFalse);
      // The new example goes; the one copied from 行 xíng stays with it.
      expect(preview.examplesRemoved, 1);
      expect(preview.examplesKept, 0);

      hang.cardTargetToNative.repetitions = 3;
      hang.translation = 'row; line';
      final since = await provider.addSentenceToPool(
        Sentence(targetText: '一行字。', translationText: 'A line of text.'),
      );
      hang.sentenceIds.add(since.id);
      preview = provider.splitUndoPreview(record);
      expect(preview.reviews, 3);
      expect(preview.edited, isTrue);
      expect(preview.examplesKept, 1);
    });

    test('removes the new word and the examples only it had from the split, '
        'and leaves the original as it is', () async {
      final (hang, record, added) = await splitHang();
      final since = await provider.addSentenceToPool(
        Sentence(targetText: '一行字。', translationText: 'A line of text.'),
      );
      hang.sentenceIds.add(since.id);
      final originalExamples = List.of(xing.sentenceIds);

      final done = await provider.undoSplit(record.id);

      expect(done.found, isTrue);
      expect(lesson.vocabularies, [xing]);
      expect(xing.translation, 'to walk; to go');
      expect(xing.sentenceIds, originalExamples);
      for (final id in originalExamples) {
        expect(provider.getSentenceById(id), isNotNull);
      }
      expect(provider.getSentenceById(added.id), isNull);
      // Linked since the split: kept in the pool.
      expect(provider.getSentenceById(since.id), isNotNull);
      expect(provider.splitHistory, isEmpty);
      expect(provider.isSplitPair(xing.id, hang.id), isFalse);

      final again = await reload();
      addTearDown(again.dispose);
      expect(again.splitHistory, isEmpty);
      expect(again.lessons.single.vocabularies, hasLength(1));
      expect(again.getSentenceById(added.id), isNull);
    });

    test('keeps an added example another word uses since', () async {
      final (_, record, added) = await splitHang();
      xing.sentenceIds.add(added.id);
      expect(provider.splitUndoPreview(record).examplesRemoved, 0);
      await provider.undoSplit(record.id);
      expect(provider.getSentenceById(added.id), isNotNull);
    });

    test('a new word already gone: nothing to undo, the record goes', () async {
      final (hang, record, _) = await splitHang();
      await provider.deleteVocab(lesson.id, hang);
      expect(provider.splitUndoPreview(record).found, isFalse);
      final done = await provider.undoSplit(record.id);
      expect(done.found, isFalse);
      expect(provider.splitHistory, isEmpty);
      expect(lesson.vocabularies, [xing]);
    });
  });

  group('merge suggestions leave words split apart', () {
    test('a pair split apart is dropped', () async {
      final (hang, _, _) = await splitHang();
      expect(
        provider.withoutSplitPairs(
          VocabMergeSuggestion(keepId: xing.id, mergeIds: [hang.id]),
        ),
        isNull,
      );
    });

    test('others in the suggestion still merge', () async {
      final (hang, _, _) = await splitHang();
      final kept = provider.withoutSplitPairs(
        VocabMergeSuggestion(
          keepId: 'third',
          mergeIds: [xing.id, hang.id, 'fourth'],
          reason: 'same word',
        ),
      )!;
      expect(kept.keepId, 'third');
      // 行 háng would join 行 xíng through the survivor.
      expect(kept.mergeIds, [xing.id, 'fourth']);
      expect(kept.reason, 'same word');
    });

    test('a suggestion with no split pair is unchanged', () async {
      final suggestion = VocabMergeSuggestion(keepId: 'a', mergeIds: ['b']);
      expect(provider.withoutSplitPairs(suggestion), same(suggestion));
    });
  });

  group('updating the original after the split', () {
    test(
      'offers the examples both words have, and only on the original',
      () async {
        final (hang, record, added) = await splitHang();
        final shared = provider.examplesSharedBy(record);
        expect([for (final s in shared) s.id], [xing.sentenceIds[1]]);
        expect(provider.updatableSplitsOf(xing.id), [record]);
        expect(provider.updatableSplitsOf(hang.id), isEmpty);
      },
    );

    test('changes the meaning, reading and text-to-speech, and moves the '
        'examples ticked', () async {
      final (hang, record, _) = await splitHang();
      final moved = xing.sentenceIds[1];
      await provider.updateOriginalAfterSplit(
        record.id,
        meaning: 'to walk',
        reading: 'xing2',
        ttsText: '行走',
        move: [moved],
      );

      expect(xing.translation, 'to walk');
      expect(xing.ttsText, '行走');
      expect(xing.sentenceIds, hasLength(1));
      expect(xing.sentenceIds, isNot(contains(moved)));
      expect(hang.sentenceIds, contains(moved));
      expect(provider.getSentenceById(moved), isNotNull);
      final update = provider.splitHistory.single.originalUpdate!;
      expect(update.before.meaning, 'to walk; to go');
      expect(update.after.meaning, 'to walk');
      expect(update.ttsBefore, isNull);
      expect(update.ttsAfter, '行走');
      expect(update.movedSentenceIds, [moved]);

      final again = await reload();
      addTearDown(again.dispose);
      final reloaded = again.lessons.single.vocabularies.first;
      expect(reloaded.translation, 'to walk');
      expect(reloaded.sentenceIds, isNot(contains(moved)));
      expect(
        again.splitHistory.single.originalUpdate?.after.meaning,
        'to walk',
      );
    });

    test('a second update keeps the first one\'s before', () async {
      final (_, record, _) = await splitHang();
      final moved = xing.sentenceIds[1];
      await provider.updateOriginalAfterSplit(
        record.id,
        meaning: 'to walk',
        reading: 'xing2',
        move: [moved],
      );
      await provider.updateOriginalAfterSplit(
        record.id,
        meaning: 'to walk; to travel',
        reading: 'xing2',
      );
      final update = provider.splitHistory.single.originalUpdate!;
      expect(update.before.meaning, 'to walk; to go');
      expect(update.after.meaning, 'to walk; to travel');
      expect(update.movedSentenceIds, [moved]);
    });

    test('undo gives the moved examples back, and the fields not edited '
        'since', () async {
      final (_, record, _) = await splitHang();
      final examples = List.of(xing.sentenceIds);
      await provider.updateOriginalAfterSplit(
        record.id,
        meaning: 'to walk',
        reading: 'xing',
        ttsText: '行走',
        move: [examples[1]],
      );
      // Edited since: kept.
      xing.reading = 'xíng';

      final preview = provider.splitUndoPreview(provider.splitHistory.single);
      expect(preview.examplesReturned, 1);
      expect(preview.examplesKept, 0);

      await provider.undoSplit(record.id);
      expect(lesson.vocabularies, [xing]);
      expect(xing.sentenceIds, unorderedEquals(examples));
      expect(xing.translation, 'to walk; to go');
      expect(xing.reading, 'xíng');
      expect(xing.ttsText, isNull);
      expect(provider.getSentenceById(examples[1]), isNotNull);
    });

    test('changes the other forms, and undo puts back those not edited '
        'since', () async {
      xing.variants = '衎';
      final (_, record, _) = await splitHang();
      expect(record.original.forms, {'variants': '衎'});
      await provider.updateOriginalAfterSplit(
        record.id,
        meaning: 'to walk',
        reading: 'xing2',
        forms: {'traditional': '行', 'variants': ''},
      );
      expect(xing.traditional, '行');
      expect(xing.variants, isEmpty);
      final update = provider.splitHistory.single.originalUpdate!;
      expect(update.before.forms, {'variants': '衎'});
      expect(update.after.forms, {'traditional': '行'});

      final again = await reload();
      addTearDown(again.dispose);
      expect(again.splitHistory.single.originalUpdate?.after.forms, {
        'traditional': '行',
      });

      // Edited since: kept.
      xing.traditional = '行走';
      await provider.undoSplit(record.id);
      expect(xing.variants, '衎');
      expect(xing.traditional, '行走');
    });

    test('gives the new word its hint, kept after a restart', () async {
      final (hang, record, _) = await splitHang();
      await provider.updateOriginalAfterSplit(
        record.id,
        meaning: 'to walk',
        reading: 'xing2',
        details: {'targetToNativeHint': 'movement'},
        newWordDetails: {'targetToNativeHint': 'in a bank'},
      );
      expect(hang.cardTargetToNative.frontHint, 'in a bank');
      expect(xing.cardTargetToNative.frontHint, 'movement');
      final again = await reload();
      addTearDown(again.dispose);
      final words = again.lessons.single.vocabularies;
      expect(
        [for (final word in words) word.cardTargetToNative.frontHint],
        ['movement', 'in a bank'],
      );
    });

    test('changes its part of speech and hints, and undo puts back '
        'those not edited since', () async {
      final (_, record, _) = await splitHang();
      await provider.updateOriginalAfterSplit(
        record.id,
        meaning: 'to walk',
        reading: 'xing2',
        details: {
          'pos': 'motion verbs',
          'hint': 'to walk',
          'targetToNativeHint': 'xíng',
        },
      );
      expect(xing.pos, 'motion verbs');
      expect(xing.disambiguation, 'to walk');
      expect(xing.cardTargetToNative.frontHint, 'xíng');
      final update = provider.splitHistory.single.originalUpdate!;
      expect(update.detailsBefore, {'pos': 'verbs'});
      expect(update.detailsAfter, {
        'pos': 'motion verbs',
        'hint': 'to walk',
        'targetToNativeHint': 'xíng',
      });

      final again = await reload();
      addTearDown(again.dispose);
      expect(
        again.splitHistory.single.originalUpdate?.detailsAfter['hint'],
        'to walk',
      );

      // Edited since: kept.
      xing.disambiguation = 'to walk, on foot';
      await provider.undoSplit(record.id);
      expect(xing.pos, 'verbs');
      expect(xing.cardTargetToNative.frontHint, isEmpty);
      expect(xing.disambiguation, 'to walk, on foot');
    });
  });
}

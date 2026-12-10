import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

import '../../support/unit_test_storage.dart';
import '../../support/shared_vocab_fixtures.dart';

void main() {
  setUpUnitTestStorage();

  group('Shared vocabulary details across lessons', () {
    group('Vocabulary merging', () {
      late AppProvider provider;
      late Lesson l1;
      late Lesson l2;

      setUp(() async {
        provider = await newProvider();
        l1 = await provider.importYaml(
          adjYaml('Lesson 1', '아름답다', 'beautiful'),
        );
        l2 = await provider.importYaml(
          adjYaml(
            'Lesson 2',
            '아름답다',
            'to be beautiful',
            audio: 'https://a/2.mp3',
          ),
        );
      });
      tearDown(() => provider.dispose());

      test('different ids before the merge', () {
        expect(only(l1).id, isNot(only(l2).id));
      });

      test(
        'merge shares progress and details, survivor progress wins',
        () async {
          only(l1).cardTargetToNative.repetitions = 3;
          final absorbedId = only(l2).id;
          final record = await provider.mergeVocab(
            survivorId: only(l1).id,
            absorbedIds: [only(l2).id],
          );
          expect(record, isNotNull);
          expect(only(l2).id, only(l1).id);
          expect(only(l2).idIsExplicit, isTrue);
          // So that importing its file again finds it (#501).
          expect(only(l2).mergedFromIds, [absorbedId]);
          expect(only(l1).mergedFromIds, isEmpty);
          expect(identical(only(l1).shared, only(l2).shared), isTrue);
          expect(only(l2).cardTargetToNative.repetitions, 3);
          expect(only(l1).audioUrl, 'https://a/2.mp3'); // blank survivor filled
          expect(only(l2).translation, 'to be beautiful'); // wording kept
        },
      );

      test('merging nothing or an unknown survivor', () async {
        expect(
          await provider.mergeVocab(
            survivorId: only(l1).id,
            absorbedIds: [only(l1).id],
          ),
          isNull,
        );
        expect(
          await provider.mergeVocab(
            survivorId: only(l1).id,
            absorbedIds: ['zzz'],
          ),
          isNull,
        );
        expect(
          () => provider.mergeVocab(
            survivorId: 'zzz',
            absorbedIds: [only(l1).id],
          ),
          throwsArgumentError,
        );
      });

      test('merge survives reload and re-import', () async {
        await provider.mergeVocab(
          survivorId: only(l1).id,
          absorbedIds: [only(l2).id],
        );
        final reloaded = await reload();
        expect(
          identical(
            only(reloaded.lessons[0]).shared,
            only(reloaded.lessons[1]).shared,
          ),
          isTrue,
        );

        final again = await reloaded.importYaml(
          adjYaml('Lesson 2', '아름답다', 'to be beautiful'),
        );
        expect(only(again).id, only(reloaded.lessons[0]).id);
        reloaded.dispose();
      });

      test(
        'a new lesson with the merged-away wording joins the group',
        () async {
          await provider.mergeVocab(
            survivorId: only(l1).id,
            absorbedIds: [only(l2).id],
          );
          final l3 = await provider.importYaml(
            adjYaml('Lesson 3', '아름답다', 'to be beautiful'),
          );
          expect(only(l3).id, only(l1).id);
          expect(identical(only(l3).shared, only(l1).shared), isTrue);
        },
      );

      test(
        'undo restores ids, separate progress and survivor details',
        () async {
          final survivorId = only(l1).id;
          final absorbedId = only(l2).id;
          only(l2).cardTargetToNative.repetitions = 2;
          final record = (await provider.mergeVocab(
            survivorId: survivorId,
            absorbedIds: [absorbedId],
          ))!;
          final result = await provider.undoMerge(record.id);

          expect(result.restored, 1);
          expect(result.missing, 0);
          expect(only(l2).id, absorbedId);
          expect(only(l2).idIsExplicit, isFalse);
          expect(only(l2).mergedFromIds, isEmpty);
          expect(identical(only(l1).shared, only(l2).shared), isFalse);
          expect(only(l2).cardTargetToNative.repetitions, 2);
          expect(only(l1).audioUrl, isNull);
          expect(provider.mergeHistory, isEmpty);
        },
      );

      test('undo keeps details edited after the merge', () async {
        final record = (await provider.mergeVocab(
          survivorId: only(l1).id,
          absorbedIds: [only(l2).id],
        ))!;
        only(l1).audioUrl = 'https://a/manual.mp3';
        await provider.undoMerge(record.id);
        expect(only(l1).audioUrl, 'https://a/manual.mp3');
      });

      test('undo is last-in-first-out', () async {
        final l3 = await provider.importYaml(
          adjYaml('Lesson 3', '아름답다', 'lovely'),
        );
        final first = (await provider.mergeVocab(
          survivorId: only(l1).id,
          absorbedIds: [only(l2).id],
        ))!;
        await provider.mergeVocab(
          survivorId: only(l1).id,
          absorbedIds: [only(l3).id],
        );
        await expectLater(provider.undoMerge(first.id), throwsStateError);
      });

      test('undo reports entries that no longer exist', () async {
        final record = (await provider.mergeVocab(
          survivorId: only(l1).id,
          absorbedIds: [only(l2).id],
        ))!;
        await provider.deleteVocab(l2.id, only(l2));
        final result = await provider.undoMerge(record.id);
        expect(result.restored, 0);
        expect(result.missing, 1);
      });

      test('merge history survives reload and can be undone', () async {
        await provider.mergeVocab(
          survivorId: only(l1).id,
          absorbedIds: [only(l2).id],
        );
        final reloaded = await reload();
        expect(reloaded.mergeHistory, hasLength(1));
        expect(
          reloaded.lessons
              .expand((lesson) => lesson.vocabularies)
              .expand((word) => word.mergedFromIds),
          hasLength(1),
        );
        final result = await reloaded.undoMerge(
          reloaded.mergeHistory.single.id,
        );
        expect(result.restored, 1);
        reloaded.dispose();
      });

      test('conflicting audio is kept as an alternate', () async {
        only(l1).audioUrl = 'https://a/1.mp3';
        await provider.mergeVocab(
          survivorId: only(l1).id,
          absorbedIds: [only(l2).id],
        );
        expect(only(l1).audioUrl, 'https://a/1.mp3');
        expect(only(l1).shared.alternates['audioUrl'], ['https://a/2.mp3']);
      });

      test(
        'merges several vocabularies at once and undoes them together',
        () async {
          final l3 = await provider.importYaml(
            adjYaml('Lesson 3', '아름답다', 'lovely'),
          );
          final record = (await provider.mergeVocab(
            survivorId: only(l1).id,
            absorbedIds: [only(l2).id, only(l3).id],
          ))!;
          expect(record.entries, hasLength(2));
          expect(only(l3).id, only(l1).id);
          final result = await provider.undoMerge(record.id);
          expect(result.restored, 2);
          expect({only(l1).id, only(l2).id, only(l3).id}, hasLength(3));
        },
      );

      test('batch import joins a merged group too', () async {
        await provider.mergeVocab(
          survivorId: only(l1).id,
          absorbedIds: [only(l2).id],
        );
        final results = await provider.importParsedLessons([
          YamlParserService.parseLessonYaml(
            adjYaml('Lesson 3', '아름답다', 'to be beautiful'),
          ),
          YamlParserService.parseLessonYaml(
            adjYaml('Lesson 4', '아름답다', 'to be beautiful'),
          ),
        ]);
        expect(only(results[0]).id, only(l1).id);
        expect(only(results[1]).id, only(l1).id);
      });

      test(
        'rebindVocabId adopts the shared record of an existing id',
        () async {
          final big = await provider.importYaml(
            adjYaml('Lesson 5', '크다', 'big'),
          );
          final large = await provider.importYaml(
            adjYaml('Lesson 6', '큰', 'large'),
          );
          only(big).cardTargetToNative.repetitions = 4;
          final previousId = only(large).id;
          only(large)
            ..id = only(big).id
            ..idIsExplicit = true;
          provider.rebindVocabId(only(large), previousId);
          expect(identical(only(large).shared, only(big).shared), isTrue);
          expect(only(large).cardTargetToNative.repetitions, 4);
        },
      );
    });
  });
}

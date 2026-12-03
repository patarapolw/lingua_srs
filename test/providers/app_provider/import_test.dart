import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:lingua_srs/services/study/imported_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/unit_test_storage.dart';

void main() {
  setUpUnitTestStorage();

  group('applyImportedReviews', () {
    Future<AppProvider> loaded() async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_lessons': '[]',
        'lingua_srs_sentences': '[]',
      });
      final provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
      return provider;
    }

    final last = DateTime(2026, 11, 1, 9);
    ImportedReview review(String id) => ImportedReview(
      vocabId: id,
      firstReviewed: DateTime(2026, 10, 1),
      lastReviewed: last,
      dueDate: last.add(const Duration(days: 9)),
      interval: 9,
      easeFactor: 2.5,
      repetitions: 3,
      lapses: 0,
      lastRating: SrsRating.good,
    );

    test(
      'puts Pleco progress on the target-to-native card, and saves',
      () async {
        final provider = await loaded();
        final lesson = await provider.importYaml('''
---
target: zh-CN
vocabulary:
  nouns:
    - id: pleco-PACE-1
      zh: 学生
      en: student
    - id: pleco-PACE-2
      zh: 老师
      en: teacher
---
# Level 1
''');

        final changed = await provider.applyImportedReviews([
          review('pleco-PACE-1'),
          review('pleco-PACE-9'),
        ]);

        expect(changed, 1);
        final student = lesson.vocabularies.first;
        expect(student.cardTargetToNative.status, SrsStatus.review);
        expect(student.cardTargetToNative.lastReviewed, last);
        expect(student.cardTargetToNative.interval, 9);
        expect(student.cardNativeToTarget.status, SrsStatus.isNew);
        expect(
          lesson.vocabularies.last.cardTargetToNative.status,
          SrsStatus.isNew,
        );

        final saved = await StorageService.loadLessons();
        final card = saved.single.vocabularies.first.cardTargetToNative;
        expect(card.lastReviewed, last);

        // The same export again changes nothing.
        expect(
          await provider.applyImportedReviews([review('pleco-PACE-1')]),
          0,
        );
      },
    );
  });
}

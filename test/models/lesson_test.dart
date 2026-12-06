import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';

void main() {
  group('meaningLanguage (#352)', () {
    test('is saved as meaningLanguage', () {
      final lesson = Lesson(
        title: 'L',
        targetLanguage: 'nl',
        meaningLanguage: 'fr',
      );
      expect(lesson.toJson()['meaningLanguage'], 'fr');
      expect(Lesson.fromJson(lesson.toJson()).meaningLanguage, 'fr');
    });

    test('reads nativeLanguage, as saved before', () {
      final lesson = Lesson.fromJson({
        'title': 'L',
        'targetLanguage': 'ko',
        'nativeLanguage': 'en',
      });
      expect(lesson.meaningLanguage, 'en');
    });

    test('is none when not saved, and AI falls back to English', () {
      final lesson = Lesson.fromJson({'title': 'L', 'targetLanguage': 'ko'});
      expect(lesson.meaningLanguage, '');
      expect(lesson.hasMeaningLanguage, isFalse);
      expect(lesson.aiMeaningLanguage, 'en');
    });
  });
}

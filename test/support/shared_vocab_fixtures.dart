import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Helpers for the tests of vocabulary shared across lessons.

Future<AppProvider> newProvider() async {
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

String lessonYaml(
  String title, {
  String? audio,
  String? notes,
  String? disambiguation,
}) =>
    '''
---
vocabulary:
  nouns:
    - ko: 배
      en: pear
${audio != null ? '      audio: $audio\n' : ''}${notes != null ? '      notes: $notes\n' : ''}${disambiguation != null ? '      disambiguation: $disambiguation\n' : ''}---
# $title
''';

VocabItem pear(Lesson lesson) =>
    lesson.vocabularies.firstWhere((v) => v.translation == 'pear');

Future<AppProvider> reload() async {
  final p = AppProvider();
  while (p.isLoading) {
    await Future<void>.delayed(Duration.zero);
  }
  return p;
}

String adjYaml(String title, String ko, String en, {String? audio}) =>
    '''
---
vocabulary:
  adjectives:
    - ko: $ko
      en: $en
${audio != null ? '      audio: $audio\n' : ''}---
# $title
''';

String vocabYamlFor(String title, String ko, String en) =>
    '''
---
vocabulary:
  nouns:
    - ko: $ko
      en: $en
---
# $title
''';

VocabItem only(Lesson lesson) => lesson.vocabularies.single;

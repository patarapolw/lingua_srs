import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'lesson_yaml.dart';

export 'lesson_yaml.dart';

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

/// A Japanese lesson named [title] with one noun, 梨 *pear*, and the details
/// given.
String lessonYaml(
  String title, {
  String? audio,
  String? notes,
  String? disambiguation,
}) => lessonOfWords(
  title,
  'ja',
  {
    'nouns': [('梨', 'なし', 'pear')],
  },
  extra: {'audio': ?audio, 'notes': ?notes, 'disambiguation': ?disambiguation},
);

VocabItem pear(Lesson lesson) =>
    lesson.vocabularies.firstWhere((v) => v.translation == 'pear');

Future<AppProvider> reload() async {
  final p = AppProvider();
  while (p.isLoading) {
    await Future<void>.delayed(Duration.zero);
  }
  return p;
}

/// A lesson of [language] (Japanese unless the test is about another one)
/// named [title] with one adjective, [word] read [reading], meaning
/// [meaning].
String adjYaml(
  String title,
  String word,
  String meaning, {
  String? audio,
  String language = 'ja',
  String reading = '',
}) => lessonOfWords(
  title,
  language,
  {
    'adjectives': [(word, reading, meaning)],
  },
  extra: {'audio': ?audio},
);

/// As [adjYaml], with a noun.
String vocabYamlFor(
  String title,
  String word,
  String meaning, {
  String language = 'ja',
  String reading = '',
}) => lessonOfWords(title, language, {
  'nouns': [(word, reading, meaning)],
});

VocabItem only(Lesson lesson) => lesson.vocabularies.single;

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/unit_test_storage.dart';

void main() {
  setUpUnitTestStorage();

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

  // The words a lesson to import shares with saved ones, as the import
  // links them: the import screen marks the others as new.
  group('savedWordsAmong', () {
    test('finds words by word and meaning, or by id, and no others', () async {
      final provider = await loaded();
      addTearDown(provider.dispose);
      await provider.importYaml('''
---
target: ja
vocabulary:
  nouns:
    - target: 水
      reading: みず
      meaning: water
    - id: sushi-1
      target: すし
      kanji: 寿司
      meaning: sushi
  verbs:
    - target: 行く
      reading: いく
      meaning: to go
---
# Saved
''');
      final saved = {
        for (final vocab in provider.lessons.single.vocabularies)
          vocab.targetWord: vocab,
      };

      final incoming = YamlParserService.parseLessonYaml('''
---
target: ja
vocabulary:
  nouns:
    - target: 水
      reading: みず
      meaning: water
    - id: sushi-1
      target: すし
      meaning: raw fish on rice
    - target: 食べ物
      reading: たべもの
      meaning: food
  verbs:
    - target: 行く
      reading: いく
      meaning: to head for
---
# Incoming
''').lesson.vocabularies;
      final byWord = {for (final vocab in incoming) vocab.targetWord: vocab};

      final found = provider.savedWordsAmong(incoming);

      expect(found.keys, unorderedEquals([byWord['水']!.id, 'sushi-1']));
      // The same word and meaning, without an id.
      expect(found[byWord['水']!.id], same(saved['水']));
      // The same id, whatever its meaning now.
      expect(found['sushi-1'], same(saved['すし']));
      // 行く with another meaning, and 食べ物, are new.
      expect(found.containsKey(byWord['行く']!.id), isFalse);
      expect(found.containsKey(byWord['食べ物']!.id), isFalse);
    });

    test('finds nothing in an empty library', () async {
      final provider = await loaded();
      addTearDown(provider.dispose);
      final incoming = YamlParserService.parseLessonYaml(
        'target: ja\nvocabulary:\n  nouns:\n'
        '    - target: 水\n      reading: みず\n      meaning: water\n',
      ).lesson.vocabularies;

      expect(provider.savedWordsAmong(incoming), isEmpty);
    });
  });
}

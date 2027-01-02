import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

import '../../support/shared_vocab_fixtures.dart';
import '../../support/unit_test_storage.dart';

/// Character entries saved before #211 are brought up to date when the app
/// opens: marked as characters, in the `character` section, with ids and
/// progress of their own.
void main() {
  setUpUnitTestStorage();

  /// The app opened again on the saved data.
  Future<AppProvider> reopened() async {
    final provider = AppProvider();
    addTearDown(provider.dispose);
    while (provider.isLoading) {
      await Future<void>.delayed(Duration.zero);
    }
    return provider;
  }

  /// An entry as a version before #211 saved it: in [section], with the id
  /// of a word of the same word and meaning, and not marked.
  VocabItem old(
    String language,
    String word,
    String meaning, {
    String section = 'nouns',
    String? id,
    bool explicit = false,
  }) => VocabItem(
    id: id ?? YamlParserService.generatedVocabId(language, word, meaning),
    idIsExplicit: explicit,
    targetWord: word,
    translation: meaning,
    pos: section,
  );

  Lesson lessonOf(String title, String language, List<VocabItem> words) =>
      Lesson(
        title: title,
        targetLanguage: language,
        meaningLanguage: 'en',
        vocabularies: words,
      );

  VocabItem find(AppProvider provider, String title, String word) => provider
      .lessons
      .firstWhere((lesson) => lesson.title == title)
      .vocabularies
      .firstWhere((vocab) => vocab.targetWord == word);

  /// Saves [lessons] as the old version left them, and opens the app on them.
  Future<AppProvider> openOn(List<Lesson> lessons) async {
    final before = await newProvider();
    addTearDown(before.dispose);
    before.lessons.addAll(lessons);
    await before.saveState();
    return reopened();
  }

  test('a kanji gets the character section, id and its own progress', () async {
    final kanji = old('ja', '食', 'eat, food', section: 'kanji')
      ..cardTargetToNative.repetitions = 3;
    final provider = await openOn([
      lessonOf('Kanji', 'ja', [kanji]),
    ]);

    final moved = find(provider, 'Kanji', '食');
    expect(moved.isCharacter, isTrue);
    expect(moved.sectionPath, ['character']);
    expect(moved.pos, 'character');
    expect(
      moved.id,
      YamlParserService.generatedVocabId(
        'ja',
        '食',
        'eat, food',
        isCharacter: true,
      ),
    );
    expect(moved.id, isNot(kanji.id));
    expect(moved.cardTargetToNative.repetitions, 3);
    // Its card keeps its id: only the word it belongs to moved.
    expect(moved.cardTargetToNative.id, kanji.cardTargetToNative.id);

    // Saved: opened again, nothing changes.
    final again = await reopened();
    final kept = find(again, 'Kanji', '食');
    expect(kept.id, moved.id);
    expect(kept.isCharacter, isTrue);
    expect(kept.cardTargetToNative.repetitions, 3);
  });

  test('a Hanzi that shared a word\'s cards keeps a copy of them', () async {
    final hanzi = old('zh-CN', '学', 'study', section: 'hanzi');
    final word = old('zh-CN', '学', 'study', section: 'verbs');
    hanzi.cardTargetToNative.repetitions = 5;
    // As the old version linked them: one set of cards.
    word.shared = hanzi.shared;
    final provider = await openOn([
      lessonOf('Characters', 'zh-CN', [hanzi]),
      lessonOf('Verbs', 'zh-CN', [word]),
    ]);

    final character = find(provider, 'Characters', '学');
    final verb = find(provider, 'Verbs', '学');
    expect(verb.id, word.id);
    expect(verb.isCharacter, isFalse);
    expect(character.isCharacter, isTrue);
    expect(character.id, isNot(verb.id));
    expect(identical(character.shared, verb.shared), isFalse);
    // Both keep the progress they shared, on cards of their own.
    expect(verb.cardTargetToNative.repetitions, 5);
    expect(character.cardTargetToNative.repetitions, 5);
    expect(verb.cardTargetToNative.id, hanzi.cardTargetToNative.id);
    expect(character.cardTargetToNative.id, isNot(verb.cardTargetToNative.id));

    // A review of one isn't the other's.
    character.cardTargetToNative.repetitions = 6;
    expect(verb.cardTargetToNative.repetitions, 5);

    // Every device splits them alike: the copy's card ids come from the
    // word's, and opening again changes nothing.
    final again = await reopened();
    expect(find(again, 'Characters', '学').id, character.id);
    expect(
      find(again, 'Characters', '学').cardTargetToNative.id,
      character.cardTargetToNative.id,
    );
  });

  test('entries of one character in two lessons still share cards', () async {
    final first = old('ko', '學', 'learn', section: 'hanja');
    final second = old('ko', '學', 'learn', section: '한자')
      ..shared = first.shared;
    final provider = await openOn([
      lessonOf('One', 'ko', [first]),
      lessonOf('Two', 'ko', [second]),
    ]);
    final a = find(provider, 'One', '學');
    final b = find(provider, 'Two', '學');
    expect(a.id, b.id);
    expect(identical(a.shared, b.shared), isTrue);
    expect(b.sectionPath, ['character']);
  });

  test('an id written in the file, or given in the app, stays', () async {
    final written = old(
      'ja',
      '水',
      'water',
      section: 'kanji',
      id: 'mizu',
      explicit: true,
    );
    // Added with Add kanji card…, before #211.
    final added = old('ja', '火', 'fire', section: 'kanji', id: 'uuid-of-fire');
    final provider = await openOn([
      lessonOf('Kanji', 'ja', [written, added]),
    ]);
    expect(find(provider, 'Kanji', '水').id, 'mizu');
    expect(find(provider, 'Kanji', '水').isCharacter, isTrue);
    expect(find(provider, 'Kanji', '火').id, 'uuid-of-fire');
    expect(find(provider, 'Kanji', '火').isCharacter, isTrue);
  });

  test('sections of other languages stay as they are', () async {
    // A `kanji:` section of a Chinese lesson, and a `character:` section of
    // a Spanish one, hold words.
    final chinese = old('zh-CN', '学', 'study', section: 'kanji');
    final spanish = old('es', 'héroe', 'hero', section: 'character');
    final provider = await openOn([
      lessonOf('Chinese', 'zh-CN', [chinese]),
      lessonOf('Spanish', 'es', [spanish]),
    ]);
    for (final (title, word, before) in [
      ('Chinese', '学', chinese),
      ('Spanish', 'héroe', spanish),
    ]) {
      final vocab = find(provider, title, word);
      expect(vocab.isCharacter, isFalse, reason: title);
      expect(vocab.id, before.id, reason: title);
      expect(vocab.sectionPath, before.sectionPath, reason: title);
    }
  });

  test('importing a character and a word of one meaning makes two', () async {
    final provider = await newProvider();
    addTearDown(provider.dispose);
    final lesson = await provider.importYaml(
      '---\ntarget: zh-CN\nmeaning: en\nvocabulary:\n'
      '  character:\n    - target: 学\n      meaning: study\n'
      '  verbs:\n    - target: 学\n      meaning: study\n---\n# Study\n',
    );
    final [character, word] = lesson.vocabularies;
    expect(character.isCharacter, isTrue);
    expect(word.isCharacter, isFalse);
    expect(character.id, isNot(word.id));
    expect(identical(character.shared, word.shared), isFalse);
  });

  test('an old file imported again finds its migrated kanji', () async {
    const file =
        '---\ntitle: Kanji\ntarget: ja\nmeaning: en\nvocabulary:\n'
        '  kanji:\n    - target: 食\n      meaning: eat, food\n---\n# Kanji\n';
    final provider = await openOn([
      lessonOf('Kanji', 'ja', [
        old('ja', '食', 'eat, food', section: 'kanji')
          ..cardTargetToNative.repetitions = 2,
      ]),
    ]);
    final lesson = await provider.importYaml(file);
    final kanji = lesson.vocabularies.single;
    expect(lesson.title, 'Kanji');
    expect(kanji.isCharacter, isTrue);
    expect(kanji.sectionPath, ['character']);
    expect(kanji.cardTargetToNative.repetitions, 2);
    expect(provider.lessons.where((l) => l.title == 'Kanji'), hasLength(1));
  });
}

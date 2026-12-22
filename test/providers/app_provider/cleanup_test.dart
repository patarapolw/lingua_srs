import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/ai_discussion_message.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/ai/ai_discussion_search.dart';
import 'package:lingua_srs/services/ai/lesson_ai_prompt.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/unit_test_storage.dart';

const _korean = '''
---
vocabulary:
  nouns:
    - ko: 학생
      en: student
      examples:
        - ko: 저는 **학생**이에요.
          en: I am a **student**.
---
# Korean 1
''';

const _taiwan = '''
---
target: zh-TW
vocabulary:
  nouns:
    - zh: 老師
      en: teacher
      examples:
        - zh: 他是**老師**。
          en: He is a **teacher**.
  verbs:
    - zh: 學
      en: to study
      section: Verbs
      examples:
        - zh: 我**學**中文。
          en: I **study** Chinese.
---
# Taiwan 1
''';

// Shares 老師 with Taiwan 1.
const _taiwanTwo = '''
---
target: zh-TW
vocabulary:
  nouns:
    - zh: 老師
      en: teacher
---
# Taiwan 2
''';

void main() {
  setUpUnitTestStorage();

  late AppProvider provider;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'lingua_srs_windows_legacy_migration_complete': true,
      'lingua_srs_lessons': '[]',
      'lingua_srs_sentences': '[]',
    });
    provider = AppProvider();
    for (var i = 0; i < 100 && provider.isLoading; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(provider.isLoading, isFalse);
  });

  tearDown(() => provider.dispose());

  String wordId(Lesson lesson, String word) =>
      lesson.vocabularies.firstWhere((v) => v.targetWord == word).id;

  Future<void> chat(String discussionId) => provider.addAiDiscussionMessage(
    discussionId,
    const AiDiscussionMessage(role: 'user', content: 'Why?'),
  );

  Set<String> sentenceTexts() => {
    for (final sentence in provider.sentences) sentence.targetText,
  };

  test('deleting a lesson keeps its sentences and chats by default, and '
      'saves the language of the sentences', () async {
    await provider.importYaml(_korean);
    final taiwan = await provider.importYaml(_taiwan);
    final study = wordId(taiwan, '學');
    await chat(AiDiscussionIds.forVocab(study));
    await chat(LessonAiPrompt.discussionId(taiwan.id));
    final before = provider.sentences.length;

    await provider.deleteLesson(taiwan.id);

    expect(provider.sentences, hasLength(before));
    final kept = provider.sentences.firstWhere(
      (sentence) => sentence.targetText == '我學中文。',
    );
    expect(kept.lessonId, taiwan.id);
    expect(kept.language, 'zh');
    // A sentence of a lesson that stays keeps no language of its own.
    expect(
      provider.sentences
          .firstWhere((sentence) => sentence.targetText == '저는 학생이에요.')
          .language,
      isNull,
    );
    expect(provider.aiDiscussions.keys, {
      AiDiscussionIds.forVocab(study),
      LessonAiPrompt.discussionId(taiwan.id),
    });
    expect(provider.orphanedData.sentenceIds, hasLength(2));
    expect(provider.orphanedData.discussionIds, hasLength(2));
  });

  test('re-importing a deleted lesson takes its kept sentences back', () async {
    await provider.importYaml(_korean);
    final taiwan = await provider.importYaml(_taiwan);
    final before = sentenceTexts();
    final count = provider.sentences.length;

    await provider.deleteLesson(taiwan.id);
    await provider.importYaml(_taiwan);

    // Matched by their text, so there are no copies and nothing is left over.
    expect(provider.sentences, hasLength(count));
    expect(sentenceTexts(), before);
    expect(provider.orphanedData.isEmpty, isTrue);
  });

  test('deleting a lesson can remove what only it used', () async {
    await provider.importYaml(_korean);
    final taiwan = await provider.importYaml(_taiwan);
    final taiwanTwo = await provider.importYaml(_taiwanTwo);
    final teacher = wordId(taiwan, '老師');
    final study = wordId(taiwan, '學');
    expect(wordId(taiwanTwo, '老師'), teacher);
    await chat(AiDiscussionIds.forVocab(teacher));
    await chat(AiDiscussionIds.forVocab(study));

    final offered = provider.leftoversOfLessons({taiwan.id});
    expect(offered.discussionIds, {AiDiscussionIds.forVocab(study)});

    await provider.deleteLesson(
      taiwan.id,
      removeSentences: true,
      removeChats: true,
    );

    expect(sentenceTexts(), {'저는 학생이에요.'});
    // 老師 is still in Taiwan 2, so its chat stays.
    expect(provider.aiDiscussions.keys, {AiDiscussionIds.forVocab(teacher)});
    expect(provider.orphanedData.isEmpty, isTrue);
  });

  test('deleting a folder can remove only the sentences', () async {
    await provider.importYaml(_korean);
    final taiwan = await provider.importYaml(_taiwan);
    await provider.moveLessonToFolder(taiwan.id, ['Unit']);
    await provider.setActiveLanguage(taiwan.languageKey);
    final study = wordId(taiwan, '學');
    await chat(AiDiscussionIds.forVocab(study));

    expect(provider.leftoversOfLessonGroup(['Unit']).sentenceIds, hasLength(2));
    await provider.deleteLessonGroup(['Unit'], removeSentences: true);

    expect(sentenceTexts(), {'저는 학생이에요.'});
    expect(provider.aiDiscussions.keys, {AiDiscussionIds.forVocab(study)});
  });

  test('deleting a section can remove what only its words used', () async {
    final taiwan = await provider.importYaml(_taiwan);
    final study = wordId(taiwan, '學');
    final teacher = wordId(taiwan, '老師');
    await chat(AiDiscussionIds.forVocab(study));
    await chat(AiDiscussionIds.forVocab(teacher));

    final offered = provider.leftoversOfSection(taiwan.id, ['Verbs']);
    expect(offered.sentenceIds, hasLength(1));
    expect(offered.discussionIds, {AiDiscussionIds.forVocab(study)});

    await provider.deleteSection(
      taiwan.id,
      ['Verbs'],
      removeSentences: true,
      removeChats: true,
    );

    expect(taiwan.vocabularies.map((v) => v.targetWord), ['老師']);
    expect(sentenceTexts(), {'他是老師。'});
    expect(provider.aiDiscussions.keys, {AiDiscussionIds.forVocab(teacher)});
  });

  test('a section deleted without removal keeps its sentences', () async {
    final taiwan = await provider.importYaml(_taiwan);

    await provider.deleteSection(taiwan.id, ['Verbs']);

    expect(sentenceTexts(), {'他是老師。', '我學中文。'});
  });

  test('deleting a word can remove the sentences only it used and its '
      'chats, and keeps those added by hand', () async {
    final taiwan = await provider.importYaml(_taiwan);
    final study = taiwan.vocabularies.firstWhere((v) => v.targetWord == '學');
    final byHand = await provider.addSentenceToPool(
      Sentence(targetText: '他學日文。', translationText: 'He studies Japanese.'),
    );
    study.sentenceIds.add(byHand.id);
    await chat(AiDiscussionIds.forVocab(study.id));

    final offered = provider.leftoversOfVocab(study);
    expect(offered.sentenceIds, hasLength(1));
    expect(offered.discussionIds, {AiDiscussionIds.forVocab(study.id)});

    await provider.deleteVocab(
      taiwan.id,
      study,
      removeSentences: true,
      removeChats: true,
    );

    expect(sentenceTexts(), {'他是老師。', '他學日文。'});
    expect(provider.aiDiscussions, isEmpty);
  });

  test('a word deleted without removal keeps its sentences', () async {
    final taiwan = await provider.importYaml(_taiwan);

    await provider.deleteVocab(taiwan.id, taiwan.vocabularies.last);
    await provider.deleteVocabEverywhere(taiwan.vocabularies.single);

    expect(sentenceTexts(), {'他是老師。', '我學中文。'});
  });

  test('a word in two lessons takes its sentences only with its last '
      'copy', () async {
    final taiwan = await provider.importYaml(_taiwan);
    final taiwanTwo = await provider.importYaml(_taiwanTwo);
    final teacher = taiwan.vocabularies.first;
    final copy = taiwanTwo.vocabularies.single;
    copy.sentenceIds
      ..clear()
      ..addAll(teacher.sentenceIds);

    expect(
      provider.leftoversOfVocabEverywhere(teacher).sentenceIds,
      teacher.sentenceIds.toSet(),
    );

    await provider.deleteVocab(taiwan.id, teacher, removeSentences: true);
    expect(sentenceTexts(), contains('他是老師。'));

    await provider.deleteVocab(taiwanTwo.id, copy, removeSentences: true);
    expect(sentenceTexts(), {'我學中文。'});
  });

  test(
    'deleting a word everywhere can remove its sentences and chats',
    () async {
      final taiwan = await provider.importYaml(_taiwan);
      await provider.importYaml(_taiwanTwo);
      final teacher = taiwan.vocabularies.first;
      await chat(AiDiscussionIds.forVocab(teacher.id));
      // Another lesson has the word, so deleting one copy offers no chat.
      expect(provider.leftoversOfVocab(teacher).discussionIds, isEmpty);

      final removed = await provider.deleteVocabEverywhere(
        teacher,
        removeSentences: true,
        removeChats: true,
      );

      expect(removed, 2);
      expect(provider.aiDiscussions, isEmpty);
      expect(sentenceTexts(), {'我學中文。'});
    },
  );

  test('removeOrphanedData removes sentences and chats separately', () async {
    await provider.importYaml(_korean);
    final taiwan = await provider.importYaml(_taiwan);
    final study = wordId(taiwan, '學');
    await chat(AiDiscussionIds.forVocab(study));
    await provider.deleteLesson(taiwan.id);

    await provider.removeOrphanedData(chats: false);

    expect(sentenceTexts(), {'저는 학생이에요.'});
    expect(provider.aiDiscussions.keys, {AiDiscussionIds.forVocab(study)});

    await provider.removeOrphanedData(sentences: false);

    expect(provider.aiDiscussions, isEmpty);
    expect(provider.orphanedData.isEmpty, isTrue);
  });

  test('removeOrphanedData removes unlinked sentences only when asked, '
      'of lessons and by hand separately', () async {
    final korean = await provider.importYaml(_korean);
    final student = korean.vocabularies.single;
    final ofLesson = student.sentenceIds.single;
    await provider.unlinkSentenceFromVocab(student, ofLesson);
    await provider.addSentenceToPool(
      Sentence(targetText: '안녕하세요.', translationText: 'Hello.'),
    );

    expect(provider.orphanedData.isEmpty, isTrue);
    expect(provider.unlinkedSentences.ofLessons.sentenceIds, {ofLesson});
    expect(provider.unlinkedSentences.byHand.sentenceIds, hasLength(1));

    await provider.removeOrphanedData();
    expect(sentenceTexts(), {'저는 학생이에요.', '안녕하세요.'});

    await provider.removeOrphanedData(unlinkedOfLessons: true);
    expect(sentenceTexts(), {'안녕하세요.'});

    await provider.removeOrphanedData(unlinkedByHand: true);
    expect(provider.sentences, isEmpty);
    expect(provider.unlinkedSentences.isEmpty, isTrue);
  });
}

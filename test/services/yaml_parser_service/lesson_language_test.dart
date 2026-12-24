import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/services/lesson/vocabulary_section_move.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';
import 'package:lingua_srs/views/yaml_import_view.dart';
import 'package:lingua_srs/widgets/lesson/lesson_language_dialog.dart';

/// A lesson's language is the one it states, or one its script shows;
/// nothing falls back to Korean (#296).
void main() {
  String languageOf(String text, {String? language}) =>
      YamlParserService.parseLessonYaml(
        text,
        language: language,
      ).lesson.targetLanguage;

  group('Cantonese and Mandarin by their own codes', () {
    for (final code in ['yue', 'cmn']) {
      test('a `$code:` entry is the word of a `target: $code` lesson', () {
        final lesson = YamlParserService.parseLessonYaml(
          '---\ntarget: $code\nvocabulary:\n  nouns:\n'
          '    - $code: 巴士\n      en: bus\n---\n# L\n',
        ).lesson;
        expect(lesson.targetLanguage, code);
        expect(lesson.vocabularies.single.targetWord, '巴士');
        expect(lesson.vocabularies.single.translation, 'bus');
      });
    }
  });

  group('a lesson without target:', () {
    test('takes the language its entries are keyed by', () {
      expect(languageOf('vocabulary:\n  words:\n    - es: hola\n'), 'es');
    });

    test('is Japanese when its words are in kana', () {
      expect(
        languageOf('vocabulary:\n  words:\n    - word: すし\n      en: sushi\n'),
        'ja',
      );
    });

    test('is Chinese when its words are Han characters alone', () {
      expect(
        languageOf(
          'vocabulary:\n  words:\n    - word: 学生\n      en: student\n',
        ),
        'zh',
      );
    });

    test('is Japanese when its kanji words come with kana text', () {
      expect(
        languageOf(
          '---\nvocabulary:\n  words:\n    - word: 学生\n      en: student\n'
          '---\n\n# 学生\n\n学生です。\n',
        ),
        'ja',
      );
    });

    test('is Korean when its words are Hangul', () {
      expect(languageOf('vocabulary:\n  words:\n    - word: 학교\n'), 'ko');
    });

    test('without words takes the language of its text (#272)', () {
      expect(languageOf('---\nvocabulary:\n---\n\n# 인사\n\n안녕하세요.\n'), 'ko');
    });

    test('with Latin words alone does not say its language', () {
      expect(
        () => languageOf('vocabulary:\n  words:\n    - word: hola\n'),
        throwsA(isA<LessonLanguageUnknownException>()),
      );
      expect(
        () => languageOf('---\nvocabulary:\n---\n\n# Saludos\n\nHola.\n'),
        throwsA(isA<LessonLanguageUnknownException>()),
      );
    });

    test('with Hangul and kana words does not say its language', () {
      expect(
        () => languageOf(
          'vocabulary:\n  words:\n    - word: 학교\n    - word: がっこう\n',
        ),
        throwsA(isA<LessonLanguageUnknownException>()),
      );
    });

    test('takes the language passed when nothing in it decides', () {
      expect(
        languageOf('vocabulary:\n  words:\n    - word: hola\n', language: 'es'),
        'es',
      );
      expect(
        languageOf(
          'vocabulary:\n  words:\n    - word: olá\n',
          language: 'pt-BR',
        ),
        'pt-BR',
      );
    });

    test('keeps its own language over the one passed', () {
      expect(
        languageOf(
          'target: fr\nvocabulary:\n  words:\n    - word: bonjour\n',
          language: 'es',
        ),
        'fr',
      );
      expect(
        languageOf('vocabulary:\n  words:\n    - word: 학교\n', language: 'es'),
        'ko',
      );
    });
  });

  group('a script several languages share', () {
    const han = 'vocabulary:\n  words:\n    - word: 水\n';
    const section = '# 学校\n\n## Vocabulary\n\n- 学校 — school\n';

    test('is read as the language passed when it is one of them', () {
      for (final language in ['ja', 'zh-TW', 'yue']) {
        expect(languageOf(han, language: language), language);
        expect(languageOf(section, language: language), language);
      }
      // The same language in the switch: words keep the ids they had.
      expect(languageOf(han, language: 'zh-CN'), 'zh');
      for (final language in ['ko', 'es', null]) {
        expect(languageOf(han, language: language), 'zh');
      }
      // Kana is Japanese alone.
      expect(
        languageOf(
          'vocabulary:\n  words:\n    - word: みず\n',
          language: 'zh-TW',
        ),
        'ja',
      );
    });

    test('a language only shown is not taken for text without its script', () {
      const latin = 'vocabulary:\n  words:\n    - word: hola\n';
      String shown(String language) => YamlParserService.parseLessonYaml(
        latin,
        language: language,
        languagePicked: false,
      ).lesson.targetLanguage;
      expect(() => shown('ja'), throwsA(isA<LessonLanguageUnknownException>()));
      expect(shown('es'), 'es');
      expect(languageOf(latin, language: 'ja'), 'ja');
    });

    test('is reported, for files to be read again', () {
      bool fromScript(String text) =>
          YamlParserService.parseLessonYaml(text).languageFromScript;
      expect(fromScript(han), isTrue);
      expect(fromScript(section), isTrue);
      expect(fromScript('target: zh-CN\n$han'), isFalse);
    });
  });

  group('a ## Vocabulary section without frontmatter', () {
    const latin = '# Saludos\n\n## Vocabulary\n\n- hola — hello\n';

    test('takes the language of its script', () {
      expect(languageOf('# 인사\n\n## Vocabulary\n\n- 학교 — school\n'), 'ko');
      expect(languageOf('# 学校\n\n## Vocabulary\n\n- 学校 — school\n'), 'zh');
    });

    test('in Latin script is asked about, not read as Korean', () {
      expect(
        () => languageOf(latin),
        throwsA(isA<LessonLanguageUnknownException>()),
      );
      final lesson = YamlParserService.parseLessonYaml(
        latin,
        language: 'es',
      ).lesson;
      expect(lesson.targetLanguage, 'es');
      expect(lesson.vocabularies.single.targetWord, 'hola');
    });

    test('guessSectionLanguage gives no language for Latin text', () {
      expect(YamlParserService.guessSectionLanguage('- hola — hello'), isNull);
    });
  });

  group('Lesson', () {
    test('fromJson needs targetLanguage instead of assuming Korean', () {
      final json = Lesson(title: 'L', targetLanguage: 'es').toJson();
      expect(Lesson.fromJson(json).targetLanguage, 'es');
      expect(
        () => Lesson.fromJson(json..remove('targetLanguage')),
        throwsFormatException,
      );
    });
  });

  group('Continue without words (#272)', () {
    const latin = '# Saludos\n\nHola.\n';

    test('needs a language when the text does not show one', () {
      expect(
        () => VocabularySectionMove.addVocabularyKey(latin),
        throwsA(isA<LessonLanguageUnknownException>()),
      );
      expect(
        VocabularySectionMove.addVocabularyKey(latin, language: 'es'),
        startsWith('---\ntarget: es\nvocabulary:\n---\n'),
      );
    });

    test('uses the language the text shows over the one passed', () {
      expect(
        VocabularySectionMove.addVocabularyKey(
          '# 인사\n\n안녕하세요.\n',
          language: 'es',
        ),
        startsWith('---\ntarget: ko\n'),
      );
    });
  });

  group('picked files and ZIPs', () {
    PickedMarkdownSource file(String name, String text) => PickedMarkdownSource(
      name: name,
      sourceKey: 'file:///$name',
      bytes: utf8.encode(text),
    );

    final sources = [
      file(
        'es.md',
        '---\nvocabulary:\n  words:\n    - word: hola\n---\n# Hola\n',
      ),
      file(
        'fr.md',
        '---\nvocabulary:\n  words:\n    - word: oui\n---\n# Oui\n',
      ),
      file('ko.md', '---\nvocabulary:\n  words:\n    - ko: 학교\n---\n# 학교\n'),
    ];

    test('lists the files that do not show their language apart', () {
      final result = parsePickedMarkdownSources(sources, const {});
      expect(result.errors, isEmpty);
      expect(result.imports.map((file) => file.path), ['ko.md']);
      expect(result.unknownLanguage.map((file) => file.path), [
        'es.md',
        'fr.md',
      ]);
      expect(result.unknownLanguage.first.file?.title, 'Hola');
    });

    test('reads them with the language given for each', () {
      final result = parsePickedMarkdownSources(
        sources,
        const {},
        languages: {
          markdownSourceKey('file:///es.md'): 'es',
          markdownSourceKey('file:///fr.md'): 'fr',
        },
      );
      expect(result.unknownLanguage, isEmpty);
      expect(
        {
          for (final file in result.imports)
            file.path: file.preview.lesson.targetLanguage,
        },
        {'es.md': 'es', 'fr.md': 'fr', 'ko.md': 'ko'},
      );
    });
  });

  test('card directions are named in the lesson languages (#309)', () {
    final lesson = Lesson(
      title: 'L',
      targetLanguage: 'zh-CN',
      meaningLanguage: 'en',
    );
    expect(lesson.directionLabel(toNative: true), 'ZH-CN ➔ EN');
    expect(lesson.directionLabel(toNative: false), 'EN ➔ ZH-CN');
    expect(Lesson.directionLabelOf(null, toNative: true), 'Word');
    expect(Lesson.directionLabelOf(null, toNative: false), 'Meaning');
  });

  test('without a meaning language, directions are the code and Meaning '
      '(#352)', () {
    final lesson = Lesson(title: 'L', targetLanguage: 'ko');
    expect(lesson.directionLabel(toNative: true), 'KO');
    expect(lesson.directionLabel(toNative: false), 'Meaning');
    expect(Lesson.directionLabelOf(lesson, toNative: false), 'Meaning');
  });

  test('the language dialog accepts language codes it knows', () {
    expect(LessonLanguageDialog.languageTag('pt-br'), 'pt-BR');
    expect(LessonLanguageDialog.languageTag(' zh_hant_tw '), 'zh-Hant-TW');
    expect(LessonLanguageDialog.languageTag('nl'), 'nl');
    expect(LessonLanguageDialog.languageTag('xx'), isNull);
    expect(LessonLanguageDialog.languageTag(''), isNull);
  });
}

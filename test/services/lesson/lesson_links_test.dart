import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/services/lesson/lesson_export_service.dart';
import 'package:lingua_srs/services/lesson/lesson_links.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

void main() {
  group('LessonLink.prepareWikiLinks', () {
    test('turns a lesson link into a Markdown link named by its target', () {
      final text = LessonLink.prepareWikiLinks('See [[Lesson 1]].');

      expect(text, startsWith('See [Lesson 1](<lingua-lesson:'));
      final href = RegExp(r'\(<([^>]+)>\)').firstMatch(text)![1]!;
      final link = LessonLink.fromHref(href)!;
      expect(link.lesson, 'Lesson 1');
      expect(link.heading, isNull);
    });

    test('names a lesson heading link with › between the parts', () {
      final text = LessonLink.prepareWikiLinks(
        '[[ Unit 2 :: Lesson 1 #Past tense ]]',
      );

      expect(text, startsWith('[Unit 2 › Lesson 1 › Past tense]'));
      final href = RegExp(r'\(<([^>]+)>\)').firstMatch(text)![1]!;
      final link = LessonLink.fromHref(href)!;
      expect(link.lesson, 'Unit 2::Lesson 1');
      expect(link.heading, 'Past tense');
    });

    test('links a heading in the same lesson', () {
      final text = LessonLink.prepareWikiLinks('[[#Greetings]]');

      expect(text, startsWith('[Greetings]'));
      final href = RegExp(r'\(<([^>]+)>\)').firstMatch(text)![1]!;
      final link = LessonLink.fromHref(href)!;
      expect(link.lesson, isNull);
      expect(link.heading, 'Greetings');
    });

    test('uses the label after |', () {
      final text = LessonLink.prepareWikiLinks('[[Lesson 1#Past tense|table]]');

      expect(text, startsWith('[table](<lingua-lesson:'));
    });

    test('escapes brackets in the label', () {
      final text = LessonLink.prepareWikiLinks('[[Lesson 1|see \\ ]]');

      expect(text, startsWith(r'[see \\](<'));
    });

    test('leaves code and empty links alone', () {
      const markdown =
          '`[[Lesson 1]]` and ``a [[b]]``\n\n```\n[[Lesson 1]]\n```\n\n'
          '[[ ]] [[#]]';

      expect(LessonLink.prepareWikiLinks(markdown), markdown);
    });
  });

  group('LessonLink.fromHref', () {
    test('reads #anchor links, decoding them', () {
      expect(LessonLink.fromHref('#Past%20tense')!.heading, 'Past tense');
      expect(LessonLink.fromHref('#')?.heading, isNull);
    });

    test('ignores other links', () {
      expect(LessonLink.fromHref('https://example.com'), isNull);
      expect(LessonLink.fromHref('lingua-lesson:?'), isNull);
    });

    test('reads back what href writes', () {
      const link = LessonLink(lesson: 'A::B & C', heading: '1 + 1 = 2?');
      final read = LessonLink.fromHref(link.href)!;

      expect(read.lesson, link.lesson);
      expect(read.heading, link.heading);
    });
  });

  group('LessonLink.headingMatches', () {
    test('matches by text or by anchor, ignoring case and punctuation', () {
      expect(LessonLink.headingMatches('Hello, World!', 'hello world'), isTrue);
      expect(LessonLink.headingMatches('Hello, World!', 'hello-world'), isTrue);
      expect(LessonLink.headingMatches('두 번째', '두 번째'), isTrue);
      expect(LessonLink.headingMatches('Hello', 'Help'), isFalse);
      expect(LessonLink.headingMatches('Hello', '!!'), isFalse);
    });
  });

  group('LessonLink.resolveLesson', () {
    final unit1 = Lesson(
      targetLanguage: 'ko',
      title: 'Lesson 1',
      unitTitle: 'Unit 1',
    );
    final unit2 = Lesson(
      targetLanguage: 'ko',
      title: 'Lesson 1',
      unitTitle: 'Unit 2',
    );
    final other = Lesson(
      targetLanguage: 'ko',
      title: 'Other',
      unitTitle: 'Unit 2',
    );
    final top = Lesson(targetLanguage: 'ko', title: 'Greetings');
    final lessons = [unit1, unit2, other, top];

    test('finds a lesson by title, ignoring case', () {
      expect(LessonLink.resolveLesson(lessons, 'greetings'), same(top));
      expect(LessonLink.resolveLesson(lessons, 'Missing'), isNull);
      expect(LessonLink.resolveLesson(lessons, ' :: '), isNull);
    });

    test('tells lessons with the same title apart by folder', () {
      expect(
        LessonLink.resolveLesson(lessons, 'Unit 2::Lesson 1'),
        same(unit2),
      );
      expect(
        LessonLink.resolveLesson(lessons, 'unit 1 :: lesson 1'),
        same(unit1),
      );
    });

    test('prefers the lesson nearest to the one with the link', () {
      expect(
        LessonLink.resolveLesson(lessons, 'Lesson 1', from: other),
        same(unit2),
      );
      expect(LessonLink.resolveLesson(lessons, 'Lesson 1'), same(unit1));
    });
  });

  group('.md links', () {
    test('reads a relative .md link and its heading', () {
      final link = LessonLink.fromHref(
        '../unit-2/lesson%201.md?x=1#Past%20tense',
      )!;

      expect(link.file, '../unit-2/lesson 1.md');
      expect(link.heading, 'Past tense');
      expect(link.isOtherLesson, isTrue);
    });

    test('leaves web links and other files alone', () {
      expect(LessonLink.fromHref('https://example.com/a.md'), isNull);
      expect(LessonLink.fromHref('mailto:a.md'), isNull);
      expect(LessonLink.fromHref('notes.txt'), isNull);
    });

    final unit2 = Lesson(
      targetLanguage: 'ko',
      title: 'Lesson 1',
      unitTitle: 'Unit 2',
      fileName: 'lesson-1.md',
    );
    final unit1 = Lesson(
      targetLanguage: 'ko',
      title: 'Lesson 1',
      unitTitle: 'Unit 1',
      fileName: 'lesson-1.md',
    );
    final three = Lesson(
      targetLanguage: 'ko',
      title: 'Lesson 3',
      unitTitle: 'Unit 1',
    );
    final intro = Lesson(targetLanguage: 'ko', title: 'Intro');
    final lessons = [unit1, unit2, three, intro];

    test('finds the lesson at a relative virtual path', () {
      expect(
        LessonLink.resolveFile(lessons, '../unit-2/lesson-1.md', from: three),
        same(unit2),
      );
      expect(
        LessonLink.resolveFile(lessons, 'lesson-1.md', from: three),
        same(unit1),
      );
      expect(
        LessonLink.resolveFile(lessons, '../intro.md', from: unit2),
        same(intro),
      );
    });

    test('starts at the top folder for a leading /', () {
      expect(
        LessonLink.resolveFile(lessons, '/Unit_2/Lesson 1.md', from: intro),
        same(unit2),
      );
    });

    test('matches a lesson made in the app by its title', () {
      expect(
        LessonLink.resolveFile(lessons, './lesson-3.md', from: unit1),
        same(three),
      );
    });

    test('falls back to the nearest lesson with that name', () {
      expect(
        LessonLink.resolveFile(lessons, 'lesson-3.md', from: unit2),
        same(three),
      );
      expect(
        LessonLink.resolveFile(lessons, 'missing.md', from: intro),
        isNull,
      );
    });
  });

  group('virtual file names', () {
    test('folder import keeps the Markdown file name', () {
      final parsed = YamlParserService.parseLessonYaml(
        '---\ntarget: ko\nvocabulary:\n---\n# Lesson 1 {#l1}\n',
        sourcePath: 'unit-2/lesson-1.md',
      );

      expect(parsed.lesson.fileName, 'lesson-1.md');
      expect(parsed.lesson.title, 'Lesson 1');
      expect(parsed.lesson.virtualPath, ['lesson-1.md']);
    });

    test('other files and typed lessons fall back to the title', () {
      final parsed = YamlParserService.parseLessonYaml(
        'title: Greetings\nvocabulary:\n  nouns:\n    - ko: 단어\n      en: word\n',
        sourcePath: 'greetings.yaml',
      );

      expect(parsed.lesson.fileName, isNull);
      expect(parsed.lesson.virtualFileName, 'Greetings.md');
    });

    test('is saved and exported', () {
      final lesson = Lesson(
        targetLanguage: 'ko',
        title: 'Lesson 1',
        unitTitle: 'Unit 2',
        fileName: 'lesson-1.md',
      );

      expect(Lesson.fromJson(lesson.toJson()).fileName, 'lesson-1.md');
      expect(
        Lesson.fromJson(Lesson(targetLanguage: 'ko', title: 'A').toJson())
            .fileName,
        isNull,
      );
      final zip = ZipDecoder().decodeBytes(
        LessonExportService.createZip([lesson], const []),
      );
      expect(zip.files.single.name, 'Unit 2/lesson-1.md');
    });
  });

  group('LessonLink.splitHeadingAttributes', () {
    test('splits off markdown-it-attrs and returns the id', () {
      expect(
        LessonLink.splitHeadingAttributes('Polite {#past-polite .note k=v}'),
        ('Polite', 'past-polite'),
      );
      expect(LessonLink.splitHeadingAttributes('Polite {.note}'), (
        'Polite',
        null,
      ));
    });

    test('keeps braces that are not attributes', () {
      expect(LessonLink.splitHeadingAttributes('Set {a b}'), (
        'Set {a b}',
        null,
      ));
      expect(LessonLink.splitHeadingAttributes('x {#a} y'), ('x {#a} y', null));
    });
  });

  group('virtual path text and copied links', () {
    test('names a path from the top folder, safe as file names', () {
      expect(
        LessonLink.virtualPathText(
          Lesson(
            targetLanguage: 'ko',
            title: 'Lesson 1',
            unitTitle: 'Unit 2',
            fileName: 'l1.md',
          ),
        ),
        '/Unit 2/l1.md',
      );
      expect(
        LessonLink.virtualPathText(
          Lesson(targetLanguage: 'ko', title: 'Lesson / 1'),
        ),
        '/Lesson _ 1.md',
      );
    });

    test('a copied link finds its lesson again', () {
      final odd = Lesson(
        targetLanguage: 'ko',
        title: 'Q&A #1? 100%',
        unitTitle: 'Unit 2::Sub/part',
      );
      final plain = Lesson(targetLanguage: 'ko', title: 'Lesson / 1');
      final lessons = [odd, plain];

      for (final lesson in lessons) {
        final markdown = LessonLink.markdownLinkTo(lesson);
        expect(markdown, startsWith('[${lesson.displayTitle}](<'));
        final href = RegExp(r'\(<(.*)>\)$')
            .firstMatch(markdown)![1]!
            .replaceAll(' ', '%20');
        final link = LessonLink.fromHref(href)!;
        expect(
          LessonLink.resolveFile(lessons, link.file!, from: plain),
          same(lesson),
        );
      }
    });
  });

  group('links that also work on a site built from the folder', () {
    test('read page links, links without an extension and folders', () {
      expect(
        LessonLink.fromHref('../unit-2/lesson-1#past')!.file,
        '../unit-2/lesson-1',
      );
      expect(LessonLink.fromHref('./lesson-1.html')!.file, './lesson-1.html');
      expect(LessonLink.fromHref('/unit-2/')!.file, '/unit-2/index.md');
      expect(LessonLink.fromHref('worksheet.pdf'), isNull);
      expect(LessonLink.fromHref('photo.png'), isNull);
      expect(LessonLink.fromHref('//cdn.example.com/a'), isNull);
    });

    final lesson = Lesson(
      targetLanguage: 'ko',
      title: 'Lesson 1',
      unitTitle: 'Unit 2::Past Tense',
      fileName: 'lesson-1.md',
      fileFolder: 'unit-2/past_tense',
    );
    final index = Lesson(
      targetLanguage: 'ko',
      title: 'Unit 1',
      unitTitle: 'Unit 1',
      fileName: 'index.md',
      fileFolder: 'unit-1',
    );
    final top = Lesson(targetLanguage: 'ko', title: 'Intro');
    final lessons = [lesson, index, top];

    test('find the lesson by its page or extensionless path', () {
      for (final href in [
        '../../unit-2/past_tense/lesson-1',
        '/unit-2/past_tense/lesson-1.html',
        '../../unit-2/past_tense/lesson-1.md',
      ]) {
        final link = LessonLink.fromHref(href)!;
        expect(
          LessonLink.resolveFile(lessons, link.file!, from: index),
          same(lesson),
          reason: href,
        );
      }
      final folder = LessonLink.fromHref('../../unit-1/')!;
      expect(
        LessonLink.resolveFile(lessons, folder.file!, from: lesson),
        same(index),
      );
    });
  });

  group('original folder names', () {
    test('are kept in the virtual path while the lesson stays put', () {
      final lesson = Lesson(
        targetLanguage: 'ko',
        title: 'Lesson 1',
        unitTitle: 'Unit 2::Past Tense',
        fileName: 'lesson-1.md',
        fileFolder: 'unit-2/past_tense',
      );

      expect(lesson.folderPath, ['Unit 2', 'Past Tense']);
      expect(
        LessonLink.virtualPathText(lesson),
        '/unit-2/past_tense/lesson-1.md',
      );
      expect(Lesson.fromJson(lesson.toJson()).fileFolder, 'unit-2/past_tense');
      final zip = ZipDecoder().decodeBytes(
        LessonExportService.createZip([lesson], const []),
      );
      expect(zip.files.single.name, 'unit-2/past_tense/lesson-1.md');
    });

    test('give way to the app folders after a move', () {
      final lesson = Lesson(
        targetLanguage: 'ko',
        title: 'Lesson 1',
        unitTitle: 'Unit 2',
        fileName: 'lesson-1.md',
        fileFolder: 'unit-2',
      )..moveToFolder(['Review']);

      expect(lesson.virtualFolder, ['Review']);
      expect(LessonLink.virtualPathText(lesson), '/Review/lesson-1.md');
    });

    test('come from the imported path', () {
      final parsed = YamlParserService.parseLessonYaml(
        '---\ntarget: ko\nvocabulary:\n---\n# Lesson 1\n',
        defaultUnitTitle: 'Unit 2::Past Tense',
        sourcePath: 'unit-2/past_tense/lesson-1.md',
      );

      expect(parsed.lesson.fileFolder, 'unit-2/past_tense');
      expect(parsed.lesson.virtualPath, [
        'unit-2',
        'past_tense',
        'lesson-1.md',
      ]);
      expect(
        YamlParserService.parseLessonYaml(
          '---\ntarget: ko\nvocabulary:\n---\n# A\n',
          sourcePath: 'a.md',
        ).lesson.fileFolder,
        isNull,
      );
    });
  });
}

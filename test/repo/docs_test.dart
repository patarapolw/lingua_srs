import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/services/docs_site.dart';
import 'package:lingua_srs/services/study/srs_service.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

/// Returns the first fenced code block tagged [lang] in [markdown].
String _fencedBlock(String markdown, String lang) {
  final match = RegExp(
    '```$lang\\n(.*?)```',
    dotAll: true,
  ).firstMatch(markdown);
  if (match == null) fail('No ```$lang block found');
  return match.group(1)!;
}

String _readDoc(String path) =>
    File(path).readAsStringSync().replaceAll('\r\n', '\n');

/// [markdown] without its fenced code and inline code.
String _withoutCode(String markdown) => markdown
    .replaceAll(RegExp(r'```.*?```', dotAll: true), '')
    .replaceAll(RegExp(r'`[^`\n]*`'), '');

/// The pages of the documentation website (docs/website.md), as paths from
/// the repository root with `/`.
List<File> _pages() => [
  for (final folder in [
    'docs',
    'docs/features',
    'docs/lesson-format',
    'docs/sync',
  ])
    for (final entity in Directory(folder).listSync())
      if (entity is File && entity.path.endsWith('.md'))
        File('$folder/${entity.uri.pathSegments.last}'),
];

void main() {
  group('the documentation website', () {
    final config = _readDoc('docs/_config.yml');

    test('has every page in its sidebar, and no page that is gone', () {
      final listed = {
        for (final m in RegExp(
          r'path: (\S+\.md) \}, values: \{ title: ',
        ).allMatches(config))
          'docs/${m[1]}',
      };
      expect(listed, {for (final page in _pages()) page.path});
    });

    test('has no text that Jekyll reads as template code', () {
      final template = RegExp(r'\{\{|\{%');
      expect([
        for (final page in _pages())
          if (template.hasMatch(_readDoc(page.path))) page.path,
      ], isEmpty);
    });

    test('names the language of every code block', () {
      // The theme gives a block without one no background, no colors and no
      // scrolling of its own, so a long line widens the page on a phone.
      final unnamed = <String>[];
      for (final page in _pages()) {
        String? fence;
        final lines = _readDoc(page.path).split('\n');
        for (final (i, line) in lines.indexed) {
          final m = RegExp(r'^\s*(`{3,})\s*(\S*)').firstMatch(line);
          if (m == null) continue;
          if (fence == null) {
            fence = m[1];
            if (m[2]!.isEmpty) unnamed.add('${page.path}:${i + 1}');
          } else if (m[2]!.isEmpty && m[1]!.length >= fence.length) {
            fence = null;
          }
        }
      }
      expect(unnamed, isEmpty);
    });

    test('has every page the app links to', () {
      expect(config, contains('url: ${DocsSite.home.origin}\n'));
      expect(config, contains('baseurl: /lingua_srs\n'));
      expect(DocsSite.home.path, '/lingua_srs/');
      for (final page in DocsSite.pages) {
        final file = page.pathSegments.last.replaceAll('.html', '.md');
        expect(File('docs/$file').existsSync(), isTrue, reason: '$page');
      }
    });

    test('keeps the privacy policy at the address it gives', () {
      final policy = _readDoc('docs/privacy-policy.md');
      expect(
        policy,
        contains('https://patarapolw.github.io/lingua_srs/privacy-policy.html'),
      );
    });

    test('describes sync only in its own section of the privacy policy', () {
      // The released apps have no sync, so what it collects must not read as
      // if they did.
      final policy = _readDoc('docs/privacy-policy.md');
      final start = policy.indexOf('\n## Sync (not released)\n');
      expect(start, isNot(-1));
      final end = policy.indexOf('\n## ', start + 1);
      final section = policy.substring(start, end);
      final rest = policy.replaceRange(start, end, '');

      for (final term in [
        'Resend',
        'Have I Been Pwned',
        'confirmation code',
        'recovery code',
        'pairing',
        'your password',
        'sign-in',
        'Settings → Sync',
      ]) {
        expect(section.toLowerCase(), contains(term.toLowerCase()));
        expect(
          rest.toLowerCase(),
          isNot(contains(term.toLowerCase())),
          reason: '"$term" is about sync',
        );
      }
    });

    test('links to no file outside docs/, which it does not have', () {
      expect([
        for (final page in _pages())
          for (final m in RegExp(
            r'\]\(((?:\.\./)+[^)\s]*)\)',
          ).allMatches(_withoutCode(_readDoc(page.path))))
            if (!File(page.path).absolute.uri
                .resolve(m[1]!)
                .path
                .startsWith(Directory('docs').absolute.uri.path))
              '${page.path}: ${m[1]}',
      ], isEmpty);
    });
  });

  group('docs/lesson-format/ examples', () {
    String page(String name) => _readDoc('docs/lesson-format/$name.md');

    test('vocabulary YAML example parses', () {
      final parsed = YamlParserService.parseLessonYaml(
        _fencedBlock(page('vocabulary'), 'yaml'),
        defaultTitle: 'Docs example',
      );

      expect(parsed.lesson.title, 'Docs example');
      expect(parsed.lesson.targetLanguage, 'nl');
      expect(parsed.lesson.meaningLanguage, 'fr');
      expect(parsed.lesson.vocabularies.length, 3);

      final noun = parsed.lesson.vocabularies[0];
      expect(noun.pos, 'nouns');
      expect(noun.targetWord, 'brood');
      expect(noun.translation, 'pain');
      expect(noun.sentenceIds.length, 2);

      final verb = parsed.lesson.vocabularies[1];
      expect(verb.pos, 'verbs');
      expect(verb.targetWord, 'maken');
      expect(
        verb.notes,
        'First paragraph of **Markdown** notes.\n\nSecond paragraph.',
      );

      final number = parsed.lesson.vocabularies[2];
      expect(number.targetWord, '3 broden');
      expect(number.ttsText, 'drie broden');
      expect(number.speechText, 'drie broden');

      expect(parsed.sentences.length, 2);
    });

    test('Markdown frontmatter example parses', () {
      final markdown = _fencedBlock(page('markdown'), 'markdown');

      expect(YamlParserService.hasVocabularyFrontmatter(markdown), isTrue);

      final parsed = YamlParserService.parseLessonYaml(markdown);
      expect(parsed.lesson.title, 'Lesson 1: Example title');
      expect(parsed.lesson.vocabularies, isEmpty);
      expect(parsed.lesson.markdownContent, contains('Lesson notes go here.'));
    });

    test('reading cards example turns on the cards it names', () {
      final block = RegExp('```yaml\\n(.*?)```', dotAll: true)
          .allMatches(page('reading-cards'))
          .map((match) => match.group(1)!)
          .firstWhere((yaml) => yaml.contains('cards: reading'));

      final words = YamlParserService.parseLessonYaml(
        block,
        defaultTitle: 'Reading cards',
      ).lesson.vocabularies;
      Set<CardDirection> on(String target) => {
        for (final card
            in words
                .firstWhere((word) => word.targetWord == target)
                .shared
                .readingCards
                .values)
          if (card.isEnabled) card.direction,
      };

      // The file's `cards: reading`: both of a kanji's readings.
      expect(on('食'), {
        CardDirection.wordToOnyomi,
        CardDirection.wordToKunyomi,
      });
      // A word's own list, instead of the file's.
      expect(on('食べる'), {
        CardDirection.wordToReading,
        CardDirection.meaningToReading,
      });
      expect(on('すし'), isEmpty);
    });

    test('adding-to-an-existing-lesson example parses', () {
      final block = RegExp(
        '```yaml\\n(.*?)```',
        dotAll: true,
      ).allMatches(page('importing')).last.group(1)!;

      final parsed = YamlParserService.parseLessonYaml(
        block,
        defaultTitle: 'Existing lesson',
      );

      expect(parsed.lesson.title, 'Existing lesson');
      expect(parsed.lesson.vocabularies, hasLength(1));
      expect(parsed.lesson.vocabularies.single.targetWord, '새 단어');
    });
  });

  for (final name in ['features', 'lesson-format', 'sync']) {
    test('docs/$name.md lists every page in docs/$name/', () {
      final doc = _readDoc('docs/$name.md');
      final pages = [
        for (final file in _pages())
          if (file.path.startsWith('docs/$name/')) file.path.substring(5),
      ];

      expect(pages, isNotEmpty);
      expect(pages.where((page) => !doc.contains(']($page')), isEmpty);
    });
  }

  // Pages that were split (#273). Their index has the old headings' anchors,
  // each beside a link to where the section is now.
  for (final MapEntry(key: name, value: anchors) in {
    'lesson-format': [
      'vocabulary-yaml',
      'readings-and-character-forms',
      'kanji',
      'reading-cards',
      'markdown-frontmatter',
      'links-between-lessons-and-to-sections',
      'links-to-md-files',
      'heading-ids-and-repeated-headings',
      'vocabulary-sections',
      'lessons-without-frontmatter',
      'markdown-with-no-words-yet',
      'moving-a-vocabulary-section-into-the-frontmatter',
      'words-without-a-meaning',
      'reading-a-vocabulary-section',
      'editing-lessons-outside-the-app',
      'importing',
      'importing-a-file-again',
      'writing-the-apps-words-back-to-the-files',
      'importing-pleco-flashcards',
      'pleco-cantonese',
      'adding-vocabulary-to-an-existing-lesson',
    ],
    'sync': [
      'accounts',
      'keys',
      'recovery-code',
      'where-credentials-are-kept',
      'password-rules',
      'other-sign-in-methods',
      'creating-an-account',
      'other-devices-after-a-deletion-a-password-change-or-a-recovery',
      'records',
      'what-syncs',
      'kinds',
      'record-ids',
      'encrypted-envelope',
      'the-data-key-on-the-device',
      'large-records',
      'packs',
      'deleting',
      'change-tracking',
      'sync-engine',
      'applying-pulled-records',
      'when-the-app-syncs',
      'joining-an-account-with-data',
      'write-budget',
      'worker-api',
      'conflicts',
      'dictionary-inbox',
      'd1-schema',
      'server-address',
      'running-your-own',
      'staying-inside-the-free-plans',
    ],
  }.entries) {
    test('old links to a section of docs/$name.md still find it', () {
      final doc = _readDoc('docs/$name.md');
      expect([
        for (final anchor in anchors)
          if (!doc.contains('<a id="$anchor"></a>[')) anchor,
      ], isEmpty);
    });
  }

  group('docs/architecture.md', () {
    final architecture = _readDoc('docs/architecture.md');

    /// The folders the layout describes, as their names.
    final listed = {
      for (final m in RegExp(r'([A-Za-z0-9_.-]+)/').allMatches(architecture))
        m[1]!,
    };

    test('lists every source folder', () {
      final missing = [
        for (final root in ['lib', 'test', 'worker', 'tool', 'web_test'])
          for (final entity in Directory(root).listSync(recursive: true))
            if (entity is Directory &&
                !entity.path.contains('node_modules') &&
                !entity.uri.pathSegments.any((s) => s.startsWith('.')))
              entity.uri.pathSegments.where((s) => s.isNotEmpty).last,
      ].where((name) => !listed.contains(name)).toSet();
      expect(missing, isEmpty, reason: 'Not in architecture.md: $missing');
    });

    test('lists no folder that no longer exists', () {
      final names = <String>{};
      void walk(Directory dir) {
        for (final entity in dir.listSync()) {
          if (entity is! Directory) continue;
          final name = entity.uri.pathSegments.where((s) => s.isNotEmpty).last;
          if (const {
            '.git',
            '.dart_tool',
            'build',
            'node_modules',
          }.contains(name)) {
            continue;
          }
          names.add(name);
          walk(entity);
        }
      }

      walk(Directory('.'));
      final stale = listed.difference(names)
        ..remove('lingua_srs')
        ..remove('..');
      expect(stale, isEmpty, reason: 'Not in the repo: $stale');
    });
  });

  group('README.md', () {
    final readme = _readDoc('README.md');

    test('links every document in docs/, or a document that does', () {
      // Pages left where another page was, which only link to it.
      final moved = {
        for (final m in RegExp(
          r'path: (\S+\.md) \}, values: \{ [^}]*nav_exclude: true',
        ).allMatches(_readDoc('docs/_config.yml')))
          m[1]!,
      };
      final names = <String>[];
      for (final entity in Directory('docs').listSync()) {
        // index.md is the website's home page; on GitHub, the README is.
        if (entity is File &&
            entity.path.endsWith('.md') &&
            !entity.path.endsWith('index.md') &&
            !moved.contains(entity.uri.pathSegments.last)) {
          names.add(entity.uri.pathSegments.last);
        }
      }
      expect(names, isNotEmpty);

      // A detail page, such as how sync works, can be linked from the page
      // the README links (sync-guide.md) instead of from the README.
      final linked = {
        for (final name in names)
          if (readme.contains('](docs/$name)')) name,
      };
      final linkedDocs = [for (final name in linked) _readDoc('docs/$name')];
      final missing = [
        for (final name in names)
          if (!linked.contains(name) &&
              !linkedDocs.any((doc) => doc.contains(']($name')))
            name,
      ];
      expect(missing, isEmpty, reason: 'Nothing links: $missing');
    });

    test('gives every screenshot alt text', () {
      final pages = [
        readme,
        for (final entity in Directory('docs').listSync(recursive: true))
          if (entity is File && entity.path.endsWith('.md'))
            _readDoc(entity.path),
      ];
      final tags = [
        for (final page in pages)
          ...RegExp(r'<img\b[^>]*\ssrc=[^>]*>').allMatches(page),
      ];
      expect(tags, isNotEmpty);

      for (final tag in tags) {
        expect(
          RegExp(r'\salt="[^"]+"').hasMatch(tag[0]!),
          isTrue,
          reason: 'Missing alt text: ${tag[0]}',
        );
      }
    });

    test('names Android, and links the other platforms in docs/', () {
      final intro = readme.substring(0, readme.indexOf('\n## '));
      expect(intro, contains('**Android**'));
      expect(intro, contains('(docs/features.md#platforms)'));
    });

    test('docs/features.md names every platform that has a project '
        'folder', () {
      const platforms = {
        'android': 'Android',
        'ios': 'iOS',
        'linux': 'Linux',
        'macos': 'macOS',
        'windows': 'Windows',
      };
      final features = _readDoc('docs/features.md');
      final start = features.indexOf('## Platforms');
      expect(start, isNot(-1), reason: 'docs/features.md has no Platforms');
      final section = features.substring(
        start,
        features.indexOf('\n## ', start + 1),
      );

      for (final entry in platforms.entries) {
        if (!Directory(entry.key).existsSync()) continue;
        expect(
          section,
          contains(entry.value),
          reason: '${entry.key}/ exists but Platforms omits ${entry.value}',
        );
      }
    });

    test('states the Again and Hard delays used by SrsService', () {
      final again = SrsService.againDelay.inHours;
      final hard = SrsService.hardDelay.inHours;

      // Only the hours are checked, whatever the wording: the first number
      // of hours after each rating's name, within its clause.
      int? hoursAfter(String rating) {
        final match = RegExp('\\*$rating\\*[^.;]*?\\b(\\d+) hours?\\b')
            .firstMatch(readme);
        return match == null ? null : int.parse(match[1]!);
      }

      expect(hoursAfter('Again'), again);
      expect(hoursAfter('Hard'), hard);
    });

    test('stays a short overview', () {
      // AGENTS.md: keep README.md short and put detail in docs/. Only lines
      // with text count, so splitting a long paragraph costs nothing.
      final lines = readme
          .split('\n')
          .where((line) => line.trim().isNotEmpty)
          .toList();
      expect(lines.length, lessThanOrEqualTo(70), reason: 'Use docs/ instead');

      final start = readme.indexOf('## Highlights');
      final end = readme.indexOf('\n## ', start);
      final section = readme.substring(start, end).split('\n');
      final bullets = section.where((l) => l.startsWith('- ')).toList();
      expect(bullets, isNotEmpty);

      for (final bullet in bullets) {
        expect(
          bullet.length,
          lessThanOrEqualTo(200),
          reason: 'Move detail to docs/features.md: $bullet',
        );
      }
    });
  });

  group('documentation links', () {
    final files = <File>[
      File('README.md'),
      File('AGENTS.md'),
      File('CLAUDE.md'),
      // File('TODO.md'),
      ..._pages(),
    ];

    /// Relative link targets in [source], ignoring HTML comments, fenced
    /// code and inline code.
    List<String> relativeTargets(String source) {
      final text = _withoutCode(
        source.replaceAll(RegExp(r'<!--.*?-->', dotAll: true), ''),
      );
      final targets = <String>[
        for (final m in RegExp(r'\]\(([^)\s]+)\)').allMatches(text)) m[1]!,
        for (final m in RegExp(r'<img[^>]*\ssrc="([^"]+)"').allMatches(text))
          m[1]!,
      ];
      return targets
          .where((t) => !RegExp(r'^([a-z][a-z0-9+.-]*:|#)').hasMatch(t))
          .map((t) => t.split('#').first)
          .where((t) => t.isNotEmpty)
          .toList();
    }

    for (final file in files) {
      test('${file.path} has no broken relative links', () {
        expect(file.existsSync(), isTrue, reason: '${file.path} is missing');

        final missing = <String>[];
        for (final target in relativeTargets(
          file.readAsStringSync().replaceAll('\r\n', '\n'),
        )) {
          final resolved = file.absolute.parent.uri.resolve(
            Uri.decodeFull(target),
          );
          final path = resolved.toFilePath();
          if (!File(path).existsSync() && !Directory(path).existsSync()) {
            missing.add(target);
          }
        }
        expect(missing, isEmpty, reason: 'Broken links: $missing');
      });
    }
  });
}

part of '../yaml_parser_service.dart';

// What a Markdown file is: a lesson or not, its frontmatter, its language, the lesson it describes.

bool _isSectionOnlyMarkdown(String markdown) {
  final source = markdown.trim();
  if (source.startsWith('---') ||
      !YamlParserService.vocabularySectionPattern.hasMatch(source)) {
    return false;
  }
  try {
    return loadYaml(source) is! Map;
  } on YamlException {
    return true;
  }
}

bool _needsVocabulary(String text) {
  final source = text.trim();
  if (source.isEmpty) return false;
  final span = _frontmatterSpan(source);
  if (span != null) {
    Object? doc;
    try {
      doc = loadYaml(source.substring(span.$1, span.$2));
    } on YamlException {
      doc = null;
    }
    if (doc is Map) return !doc.containsKey('vocabulary');
    // Not YAML: the `---` lines are horizontal rules of plain Markdown.
  }
  if (_isSectionOnlyMarkdown(source)) return false;
  try {
    return loadYaml(source) is! Map;
  } on YamlException {
    return true;
  }
}

bool _isLessonMarkdown(String markdown) {
  final source = markdown.trim();
  if (source.startsWith('---')) {
    try {
      return _hasVocabularyFrontmatter(source);
    } on Exception {
      return false;
    }
  }
  return _isSectionOnlyMarkdown(source);
}

String _withVocabularyNotes(String body, String notes) {
  var replaced = false;
  final kept = notes.trim();
  return body.replaceAllMapped(YamlParserService.vocabularySectionPattern, (_) {
    // Every section's notes are in [notes]: keep them once.
    if (replaced || kept.isEmpty) return '';
    replaced = true;
    return '\n${YamlParserService.vocabularyNotesHeading}\n\n$kept\n';
  });
}

String? _guessSectionLanguage(String section, {String? context}) =>
    _scriptLanguage([section], context: context ?? section);

String? _scriptLanguage(Iterable<String> texts, {String context = ''}) =>
    LanguageSupport.detect(texts, context: context);

(int, int)? _frontmatterSpan(String markdown) {
  final lead = markdown.length - markdown.trimLeft().length;
  if (!markdown.startsWith('---', lead)) return null;
  final lineEnd = markdown.indexOf('\n', lead);
  if (lineEnd == -1 || markdown.substring(lead + 3, lineEnd).trim() != '') {
    return null;
  }
  final closing = RegExp(r'\r?\n---\s*(?:\r?\n|$)')
      .firstMatch(markdown.substring(lead + 3));
  if (closing == null) return null;
  final start = lineEnd + 1;
  // Keep the line break that ends the last line of YAML.
  final end = lead + 3 + closing.start + closing[0]!.indexOf('---');
  return end < start ? null : (start, end);
}

String _withoutFrontmatter(String markdown) {
  final span = _frontmatterSpan(markdown);
  if (span == null) return markdown;
  final rest = markdown.indexOf('\n', span.$2);
  return rest == -1 ? '' : markdown.substring(rest + 1);
}

/// The file name of a Markdown [path] (`unit-2/lesson-1.md` gives
/// `lesson-1.md`), or null for other files.
String? _markdownFileName(String? path) {
  if (path == null) return null;
  final name = path.split(RegExp(r'[/\\]')).last.trim();
  return name.toLowerCase().endsWith('.md') && name.length > 3 ? name : null;
}

/// The folders of [path], `/`-separated (`unit-2/lesson-1.md` gives
/// `unit-2`), or null for a file at the top.
String? _folderOf(String path) {
  final parts = path
      .split(RegExp(r'[/\\]'))
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty && part != '.')
      .toList();
  return parts.length < 2 ? null : parts.take(parts.length - 1).join('/');
}

Lesson? _lessonFileInfo(
  String markdown, {
  required String sourcePath,
  String? defaultUnitTitle,
}) {
  final fileName = _markdownFileName(sourcePath);
  if (fileName == null || !_isLessonMarkdown(markdown)) return null;
  final source = markdown.trim();
  final body = source.startsWith('---')
      ? _splitMarkdownFrontmatter(source).$2
      : source;
  final heading = RegExp(
    r'^#\s+(.+)$',
    multiLine: true,
  ).firstMatch(body)?.group(1)?.trim();
  if (heading == null) {
    // No heading: the title is in the frontmatter, so read it all.
    try {
      return _parseLessonYaml(
        markdown,
        defaultUnitTitle: defaultUnitTitle,
        sourcePath: sourcePath,
        // Only the title and file are wanted, not the language.
        language: YamlParserService.unknownLanguage,
      ).lesson;
    } on FormatException {
      return null;
    }
  }
  return Lesson(
    title: LessonLink.splitHeadingAttributes(heading).$1.replaceAll(r'\~', '~'),
    unitTitle: defaultUnitTitle,
    targetLanguage: YamlParserService.unknownLanguage,
    fileName: fileName,
    fileFolder: _folderOf(sourcePath),
  );
}

bool _hasVocabularyFrontmatter(String markdown) {
  final source = markdown.trim();
  if (!source.startsWith('---')) return false;
  final frontMatter = _splitMarkdownFrontmatter(source).$1;
  final doc = loadYaml(frontMatter);
  return doc is Map &&
      doc.containsKey('vocabulary') &&
      (doc['vocabulary'] == null || doc['vocabulary'] is Map);
}

(String, String) _splitMarkdownFrontmatter(String markdown) {
  final closingDelimiter = RegExp(r'\r?\n---\s*(?:\r?\n|$)')
      .firstMatch(markdown.substring(3));
  if (closingDelimiter == null) {
    throw const FormatException(
      'Markdown frontmatter is missing its closing --- delimiter.',
    );
  }
  final delimiterStart = closingDelimiter.start + 3;
  final bodyStart = closingDelimiter.end + 3;
  return (
    markdown.substring(3, delimiterStart).trim(),
    markdown.substring(bodyStart),
  );
}

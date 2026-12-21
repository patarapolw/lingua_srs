/// Exports lessons and units as a ZIP of Markdown files.
library;

import 'dart:convert';

import 'package:archive/archive.dart';

import '../../languages/language_support.dart';
import '../../models/lesson.dart';
import '../../models/sentence.dart';
import '../../models/vocab_item.dart';
import '../yaml_parser_service.dart';

class LessonExportService {
  static List<int> createZip(List<Lesson> lessons, List<Sentence> sentences) {
    final sentenceById = {
      for (final sentence in sentences) sentence.id: sentence,
    };
    final archive = Archive();
    final usedPaths = <String>{};

    for (final lesson in lessons) {
      final path = _uniquePath(_lessonPath(lesson), lesson.id, usedPaths);
      archive.add(
        ArchiveFile.string(path, _lessonMarkdown(lesson, sentenceById)),
      );
    }

    return ZipEncoder().encode(archive);
  }

  static String fileName(String name) => '${_safeSegment(name)}.zip';

  static String _lessonPath(Lesson lesson) => lesson.virtualPath.join('/');

  static String _uniquePath(
    String path,
    String lessonId,
    Set<String> usedPaths,
  ) {
    if (usedPaths.add(path.toLowerCase())) return path;
    final separator = path.lastIndexOf('/');
    final directory = separator == -1 ? '' : path.substring(0, separator + 1);
    final filename = path.substring(separator + 1);
    final extension = filename.toLowerCase().endsWith('.md') ? '.md' : '';
    final title = extension.isEmpty
        ? filename
        : filename.substring(0, filename.length - extension.length);
    var candidate = '$directory$title (${_safeSegment(lessonId)})$extension';
    var suffix = 2;
    while (!usedPaths.add(candidate.toLowerCase())) {
      candidate =
          '$directory$title (${_safeSegment(lessonId)} $suffix)$extension';
      suffix++;
    }
    return candidate;
  }

  static String _safeSegment(String value) => safePathSegment(value);

  static String _lessonMarkdown(
    Lesson lesson,
    Map<String, Sentence> sentenceById,
  ) {
    final sections = _vocabulary(lesson, sentenceById);
    final frontMatter = jsonEncode({
      'title': lesson.displayTitle,
      'target': lesson.targetLanguage,
      if (lesson.hasMeaningLanguage) 'meaning': lesson.meaningLanguage,
      'vocabulary': sections,
    });
    final body = lesson.markdownContent.trim();
    final heading = '# ${lesson.displayTitle}';
    final markdownBody = body.isEmpty
        ? heading
        : RegExp(r'^#\s+.*$', multiLine: true).hasMatch(body)
        ? body.replaceFirst(RegExp(r'^#\s+.*$', multiLine: true), heading)
        : '$heading\n\n$body';
    return '---\n$frontMatter\n---\n$markdownBody\n';
  }

  static Map<String, dynamic> _vocabulary(
    Lesson lesson,
    Map<String, Sentence> sentenceById,
  ) {
    final root = <String, dynamic>{};
    for (final vocab in lesson.vocabularies) {
      final path = vocab.effectiveSectionPath
          .map((part) => part.trim())
          .where((part) => part.isNotEmpty)
          .toList();
      if (path.isEmpty) path.add('general');

      var section = root;
      for (final part in path.take(path.length - 1)) {
        final child = section.putIfAbsent(part, () => <String, dynamic>{});
        if (child is! Map<String, dynamic>) {
          throw FormatException(
            'Cannot export conflicting vocabulary section "$part".',
          );
        }
        section = child;
      }

      final entries = section.putIfAbsent(path.last, () => <dynamic>[]);
      if (entries is! List) {
        throw FormatException(
          'Cannot export conflicting vocabulary section "${path.last}".',
        );
      }
      entries.add(_vocabEntry(lesson, vocab, sentenceById));
    }
    return root;
  }

  /// [sentence] as an example of [vocab] in a lesson file: with the word's
  /// `**` marking, which import requires, suggested when the word has none.
  static String exampleTarget(
    Lesson lesson,
    VocabItem vocab,
    Sentence sentence,
  ) {
    var target = vocab.targetTextFor(sentence);
    if (!Sentence.hasEmphasis(target)) {
      target = Sentence.suggestEmphasis(
        sentence.targetText,
        vocab.targetWord,
        target: LanguageSupport.of(lesson.targetLanguage),
      );
      if (!Sentence.hasEmphasis(target) && target.isNotEmpty) {
        target = '**$target**';
      }
    }
    return target;
  }

  /// The key a word's reading is written under in [lesson]'s YAML: `pinyin`
  /// in a Mandarin lesson, `jyutping` in a Cantonese one, `reading` in any
  /// other.
  static String readingKey(Lesson lesson) =>
      LanguageSupport.of(lesson.targetLanguage).readingKey;

  /// Whether a word's [field] (a [VocabSource.formFields] name) is written
  /// to [lesson]'s file. Pinyin and Jyutping are, apart from the reading,
  /// only where the lesson keeps them apart
  /// ([LanguageSupport.otherReadingKey]): in a Mandarin lesson, `pinyin:`
  /// would read back as the word's reading (#566).
  static bool writesForm(Lesson lesson, String field) => switch (field) {
    VocabSource.pinyinField || VocabSource.jyutpingField =>
      LanguageSupport.of(lesson.targetLanguage).otherReadingKey == field,
    _ => true,
  };

  static Map<String, dynamic> _vocabEntry(
    Lesson lesson,
    VocabItem vocab,
    Map<String, Sentence> sentenceById,
  ) {
    final entry = <String, dynamic>{
      'id': vocab.id,
      'target': vocab.targetWord,
      'meaning': vocab.translation,
    };
    // A reading or form with alternatives is written as a list: the
    // reading under the lesson's own key, the rest under their names.
    for (final field in VocabSource.formFields) {
      final value = vocab.formOf(field);
      if (value.isEmpty || !writesForm(lesson, field)) continue;
      final key = field == VocabSource.readingField
          ? readingKey(lesson)
          : field;
      entry[key] = YamlParserService.formYaml(value);
    }
    if (vocab.audioUrl != null) entry['audio'] = vocab.audioUrl;
    if (vocab.ttsText != null) entry['tts'] = vocab.ttsText;
    if (vocab.notes.isNotEmpty) entry['notes'] = vocab.notes;
    if (vocab.disambiguation.isNotEmpty) {
      entry['disambiguation'] = vocab.disambiguation;
    }
    final cards = YamlParserService.cardNamesOf(vocab);
    if (cards.isNotEmpty) entry[YamlParserService.cardsKey] = cards;

    final examples = <Map<String, String>>[];
    for (final id in vocab.sentenceIds) {
      final sentence = sentenceById[id];
      if (sentence == null) continue;
      final target = exampleTarget(lesson, vocab, sentence);

      final example = <String, String>{'target': target};
      final translation = vocab.translationTextFor(sentence);
      if (translation.isNotEmpty) example['meaning'] = translation;
      if (sentence.audioUrl != null) example['audio'] = sentence.audioUrl!;
      if (sentence.ttsText != null) example['tts'] = sentence.ttsText!;
      if (sentence.notes.isNotEmpty) example['notes'] = sentence.notes;
      examples.add(example);
    }
    if (examples.isNotEmpty) entry['examples'] = examples;
    return entry;
  }
}

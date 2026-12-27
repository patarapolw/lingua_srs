import 'dart:convert';

import 'package:yaml/yaml.dart';
import 'package:yaml_edit/yaml_edit.dart';

import '../../languages/language_support.dart';
import '../../models/ai_discussion_message.dart';
import '../../models/lesson.dart';
import '../../models/vocab_item.dart';
import '../yaml_parser_service.dart';

/// Moves the words of a lesson's `## Vocabulary` section into its
/// frontmatter, which import reads words from, and removes the section,
/// which import leaves out (docs/lesson-format/vocabulary-sections.md).
///
/// The words come from [YamlParserService.parseVocabularySection], or from
/// an AI ([prompt] and [parseReply]) when the section is not a plain list.
class VocabularySectionMove {
  /// The lesson's new text.
  final String text;

  /// Words added to the frontmatter, and words left out because the
  /// frontmatter (or the section, further up) already has them.
  final int added;
  final int skipped;

  const VocabularySectionMove({
    required this.text,
    required this.added,
    required this.skipped,
  });

  /// [words] that the lesson parsed as [preview] does not have yet, each
  /// word once.
  static List<SectionWord> newWords(
    YamlParseResult preview,
    List<SectionWord> words,
  ) => _unseen(preview.lesson.vocabularies, words);

  /// [words] whose word none of [have] is, each word once.
  static List<SectionWord> _unseen(
    Iterable<VocabItem> have,
    List<SectionWord> words,
  ) {
    final seen = {
      for (final word in have) YamlParserService.vocabularyKey(word.targetWord),
    };
    return [
      for (final word in words)
        if (seen.add(YamlParserService.vocabularyKey(word.word))) word,
    ];
  }

  /// [markdown] with the words of [reading] added to its frontmatter's
  /// `vocabulary:`, under their part-of-speech sections, and its
  /// `## Vocabulary` section replaced by [VocabularySectionReading.notes]
  /// under a `## Vocabulary notes` heading, or removed when it has none. The
  /// rest of the file stays as it is.
  ///
  /// An example whose sentence does not mark the word in `**`, and in which
  /// the word cannot be found to mark it, becomes a note of the word.
  ///
  /// Throws a [FormatException] when [markdown] is not a Markdown lesson, or
  /// when the words cannot be added safely.
  static VocabularySectionMove apply(
    String markdown,
    VocabularySectionReading reading, {
    String? language,
  }) {
    if (YamlParserService.frontmatterSpan(markdown) == null) {
      // Markdown without frontmatter: give it one, naming the language its
      // words were read in, so they can be written there.
      final guessed = YamlParserService.parseLessonYaml(
        markdown,
        language: language,
      );
      if (!guessed.wordsFromSection) {
        throw const FormatException('The lesson has no frontmatter.');
      }
      markdown =
          '---\ntarget: ${guessed.lesson.targetLanguage}\nvocabulary:\n---\n\n'
          '${markdown.trimLeft()}';
    }
    final span = YamlParserService.frontmatterSpan(markdown)!;
    final before = YamlParserService.parseLessonYaml(
      markdown,
      language: language,
    );
    final lesson = before.lesson;
    final toAdd = newWords(before, reading.words);
    final keys = before.writingKeys;

    final editor = YamlEditor(markdown.substring(span.$1, span.$2));
    if (toAdd.isNotEmpty) {
      final bySection = <String, List<Map<String, Object>>>{};
      for (final word in toAdd) {
        bySection
            .putIfAbsent(word.section, () => [])
            .add(entryYaml(word, lesson, keys: keys));
      }
      final vocabulary = (loadYaml(editor.toString()) as Map)['vocabulary'];
      if (vocabulary is! Map || vocabulary.isEmpty) {
        editor.update(['vocabulary'], bySection);
      } else {
        for (final MapEntry(key: section, value: entries)
            in bySection.entries) {
          final existing = vocabulary[section];
          if (existing == null) {
            editor.update(['vocabulary', section], entries);
          } else if (existing is List) {
            for (final entry in entries) {
              editor.appendToList(['vocabulary', section], entry);
            }
          } else {
            throw FormatException(
              'The frontmatter\'s "$section" is not a list of words, so '
              'words cannot be added to it.',
            );
          }
        }
      }
    }

    var yaml = editor.toString();
    if (!yaml.endsWith('\n')) yaml = '$yaml\n';
    var rest = YamlParserService.withVocabularyNotes(
      markdown.substring(span.$2),
      reading.notes,
    );
    if (markdown.endsWith('\n') && !rest.endsWith('\n')) rest = '$rest\n';
    final text = markdown.substring(0, span.$1) + yaml + rest;

    final after = YamlParserService.parseLessonYaml(text, language: language);
    if (after.lesson.vocabularies.length !=
            lesson.vocabularies.length + toAdd.length ||
        after.vocabularySection != null) {
      throw const FormatException(
        'The words could not be moved into the frontmatter safely.',
      );
    }
    return VocabularySectionMove(
      text: text,
      added: toAdd.length,
      skipped: reading.words.length - toAdd.length,
    );
  }

  /// The heading the text of a `## Vocabulary` section that is not about one
  /// word is kept under.
  static const notesHeading = YamlParserService.vocabularyNotesHeading;

  /// The frontmatter entry for [word] in [lesson]
  /// ([YamlParserService.sectionWordYaml]), with the word, the meaning and
  /// the examples' keys renamed to [keys], those of the file's other words.
  static Map<String, Object> entryYaml(
    SectionWord word,
    Lesson lesson, {
    WritingKeys? keys,
  }) {
    final entry = YamlParserService.sectionWordYaml(
      word,
      targetLanguage: lesson.targetLanguage,
    );
    if (keys == null) return entry;
    Map<String, Object> renamed(
      Map<String, Object> map,
      String word,
      String meaning,
    ) => {
      for (final MapEntry(:key, :value) in map.entries)
        switch (key) {
          'target' => word,
          'meaning' => meaning,
          _ => key,
        }: value,
    };
    return {
      for (final MapEntry(:key, :value) in renamed(
        entry,
        keys.word,
        keys.meaning,
      ).entries)
        key: key == 'examples' && value is List
            ? [
                for (final example in value)
                  renamed(
                    example as Map<String, Object>,
                    keys.exampleWord,
                    keys.exampleMeaning,
                  ),
              ]
            : value,
    };
  }

  /// [markdown], Markdown with no source of words
  /// ([YamlParserService.needsVocabulary]), with an empty `vocabulary:` so it
  /// imports as a lesson, and a `target:` naming the language guessed from
  /// its text ([YamlParserService.guessSectionLanguage]) or [language]
  /// ([LanguageSupport.settle]) when it has none. Frontmatter it already has is kept as written;
  /// Markdown without any gets one. Throws a [LessonLanguageUnknownException]
  /// when it needs a `target:` that neither its text nor [language] gives,
  /// and a [FormatException] when the result still can't be read as a
  /// lesson.
  static String addVocabularyKey(
    String markdown, {
    String? language,
    bool languagePicked = true,
  }) {
    final guessed = LanguageSupport.settle(
      YamlParserService.guessSectionLanguage(markdown),
      language,
      picked: languagePicked,
    );
    final span = YamlParserService.frontmatterSpan(markdown);
    Object? doc;
    if (span != null) {
      try {
        doc = loadYaml(markdown.substring(span.$1, span.$2));
      } on YamlException {
        doc = null;
      }
    }
    final String text;
    if (span != null && doc is Map) {
      var yaml = markdown.substring(span.$1, span.$2);
      if (yaml.isNotEmpty && !yaml.endsWith('\n')) yaml = '$yaml\n';
      final hasTarget = doc.keys.any(
        (key) => const [
          'target',
          'target_lang',
          'language',
        ].contains(key.toString().trim().toLowerCase()),
      );
      if (!hasTarget && guessed == null) {
        throw const LessonLanguageUnknownException();
      }
      text =
          markdown.substring(0, span.$1) +
          (hasTarget ? '' : 'target: $guessed\n') +
          yaml +
          (doc.containsKey('vocabulary') ? '' : 'vocabulary:\n') +
          markdown.substring(span.$2);
    } else {
      if (guessed == null) throw const LessonLanguageUnknownException();
      text =
          '---\ntarget: $guessed\nvocabulary:\n---\n\n'
          '${markdown.trimLeft()}';
    }
    YamlParserService.parseLessonYaml(text);
    return text;
  }

  /// Asks an AI for the words that [markdown], a lesson's text with no list
  /// of words, teaches; [parseReply] reads its answer. The examples are to be
  /// the lesson's own sentences, so only the words are the AI's suggestion.
  static List<AiDiscussionMessage> lessonPrompt(
    String markdown,
    Lesson lesson,
  ) {
    final target = lesson.targetLanguage;
    final native = lesson.aiMeaningLanguage;
    final language = LanguageSupport.of(target);
    final forms = language.aiLessonWordFields;
    // Asked for one, the AI romanizes a word that has none (#586).
    final reading = language.formFields.contains(WordForm.reading)
        ? '"reading": "…", '
        : '';
    return [
      AiDiscussionMessage(
        role: 'system',
        content:
            'You list the vocabulary a language lesson teaches, for a '
            'learner to study as flashcards. The lesson teaches the '
            'language "$target" to speakers of "$native"; if its text is '
            'clearly about another language, use that one. Reply with only '
            'a JSON object: {"words": [{"section": "nouns", "word": "…", '
            '"meaning": "…", $reading"simplified": "…", '
            '"traditional": "…", "hanja": "…", "kanji": "…", '
            '"notes": ["…"], '
            '"examples": [{"sentence": "…", "translation": "…"}]}], '
            '"notes": ""}.\n'
            '- "word": a word or phrase the lesson teaches or uses that a '
            'learner of this lesson should study, in its dictionary form, '
            'without Markdown.\n'
            '- "meaning": its meaning in "$native", short.\n'
            '- "section": the part of speech, as a lowercase plural English '
            'word (nouns, verbs, adjectives, adverbs, particles, '
            'expressions…).\n'
            '$forms'
            '- "notes": optional, a short note on usage when the lesson '
            'explains one.\n'
            '- "examples": sentences of the lesson itself that use the word, '
            'copied as written, with the word as it appears there wrapped '
            'in **double asterisks**, and their "$native" translation when '
            'the lesson gives one. Do not write new sentences.\n'
            'Leave out fields you cannot fill. List each word once, in the '
            'order it first appears, and leave out names and words a '
            'beginner of this lesson would already know. The top-level '
            '"notes" is always an empty string.',
      ),
      AiDiscussionMessage(role: 'user', content: markdown),
    ];
  }

  /// Asks an AI for the words of [section], a lesson's `## Vocabulary`
  /// section; [parseReply] reads its answer.
  static List<AiDiscussionMessage> prompt(String section, Lesson lesson) {
    final target = lesson.targetLanguage;
    final native = lesson.aiMeaningLanguage;
    final forms = LanguageSupport.of(target).aiSectionWordFields;
    return [
      AiDiscussionMessage(
        role: 'system',
        content:
            'You turn the "## Vocabulary" section of a language lesson into '
            'a list of words. The lesson teaches the language "$target" to '
            'speakers of "$native". Reply with only a JSON object: '
            '{"words": [{"section": "nouns", "word": "…", "meaning": "…", '
            '"reading": "…", "simplified": "…", "traditional": "…", '
            '"hanja": "…", "kanji": "…", "notes": ["…"], '
            '"examples": [{"sentence": "…", '
            '"translation": "…", "notes": ["…"]}]}], "notes": "…"}.\n'
            '- "word": the word or phrase being taught, in "$target", as '
            'written in the section, without Markdown.\n'
            '- "meaning": its meaning in "$native", as the section gives '
            'it. Only when the section gives none, write a short one.\n'
            '- "section": the part of speech, as a lowercase plural English '
            'word (nouns, verbs, adjectives, adverbs, particles, '
            'expressions…), from the section\'s headings when it has them, '
            'otherwise from the word.\n'
            '$forms'
            '- "notes": paragraphs the section has about the word (usage, '
            'grammar), as Markdown.\n'
            '- "examples": the example sentences the section gives for the '
            'word, in "$target", with the word as it appears in the sentence '
            'wrapped in **double asterisks**, their "$native" translation '
            'when given, and notes about the sentence.\n'
            'Leave out any field the section does not give. List every word '
            'of the section once, in its order, and do not add words, '
            'examples or notes that are not in it.\n'
            '- The top-level "notes": the section\'s Markdown that is not '
            'about one word, such as an introduction or a note under a '
            'heading, with the "###" headings it is under; an empty string '
            'when there is none.',
      ),
      AiDiscussionMessage(role: 'user', content: section),
    ];
  }

  /// The words of an AI's answer to [prompt] or [lessonPrompt]. Throws a
  /// [FormatException] when it is not the JSON asked for. With
  /// [suggestedLanguage], the lesson's language when the words are the AI's
  /// own suggestion ([lessonPrompt]), a word that has no reading gets none
  /// ([LanguageSupport.hasReading]), nor does any word a romanization; without it, readings are the section's
  /// and are kept.
  static VocabularySectionReading parseReply(
    String reply, {
    String? suggestedLanguage,
  }) {
    final Object? decoded;
    try {
      decoded = jsonDecode(reply);
    } on FormatException {
      throw const FormatException('The AI did not answer with JSON.');
    }
    final list = decoded is Map ? decoded['words'] : null;
    if (list is! List) {
      throw const FormatException('The AI\'s answer has no "words" list.');
    }
    String field(Map entry, String key) => entry[key]?.toString().trim() ?? '';
    List<String> notes(Object? value) {
      final values = value is List ? value : [value];
      return [
        for (final note in values)
          if (note != null && note.toString().trim().isNotEmpty)
            note.toString().trim(),
      ];
    }

    final support = suggestedLanguage == null
        ? null
        : LanguageSupport.of(suggestedLanguage);
    String reading(Map entry) {
      final given = field(entry, 'reading');
      if (support == null) return given;
      return support.hasReading(field(entry, 'word')) &&
              !support.isRomanized(given)
          ? given
          : '';
    }

    final words = [
      for (final entry in list)
        if (entry is Map &&
            field(entry, 'word').isNotEmpty &&
            field(entry, 'meaning').isNotEmpty)
          SectionWord(
            section: _sectionName(field(entry, 'section')),
            word: field(entry, 'word'),
            meaning: field(entry, 'meaning'),
            reading: reading(entry),
            forms: {
              for (final key in YamlParserService.sectionFormKeys)
                if (field(entry, key).isNotEmpty) key: field(entry, key),
            },
            notes: notes(entry['notes']),
            examples: [
              if (entry['examples'] case final List examples)
                for (final example in examples)
                  if (example is Map && field(example, 'sentence').isNotEmpty)
                    SectionExample(
                      sentence: field(example, 'sentence'),
                      translation: field(example, 'translation'),
                      notes: notes(example['notes']),
                    ),
            ],
          ),
    ];
    return VocabularySectionReading(
      words: words,
      notes: decoded is Map ? notes(decoded['notes']).join('\n\n') : '',
    );
  }

  static String _sectionName(String value) {
    final name = value
        .toLowerCase()
        .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return name.isEmpty ? 'words' : name;
  }
}

part of '../yaml_parser_service.dart';

// Reading a lesson file: its frontmatter vocabulary, examples and notes.

/// What a key of a word or an example holds (#352).
enum _KeyRole { word, meaning }

/// Which keys of a lesson's words and examples hold the word (or sentence)
/// and which its meaning (or translation): `target:` and `meaning:` (and
/// their other names, [YamlParserService.wordKeys] and
/// [YamlParserService.meaningKeys]) in any lesson, and language-code keys
/// (`ko:`, `en:`) by the lesson's languages.
class _LessonKeys {
  _LessonKeys({String? targetLanguage, String? meaningLanguage})
    : _target = _codeOf(targetLanguage),
      _meaning = _codeOf(meaningLanguage);

  /// The code of the lesson's language; null when not known, as for an AI
  /// chat's YAML read without its lesson.
  final String? _target;

  /// The code of the language of the meanings: as the lesson names it, or
  /// as the first language-code meaning key showed it ([meaningLanguage]).
  String? _meaning;

  /// The language of the meanings as the keys read so far show it, when
  /// the lesson didn't name one: the first language-code key read as a
  /// meaning (`en` for `en:`). Null when none was.
  String? get meaningLanguage => _meaning;

  static String? _codeOf(String? language) {
    final trimmed = language?.trim() ?? '';
    return trimmed.isEmpty ? null : Lesson.languageCodeOf(trimmed);
  }

  /// Keys of the other fields of a word or an example, never a language,
  /// even for a lesson that names one by the same code (`id` is Indonesian).
  static final _fieldKeys = {
    'id',
    'vocab_id',
    'vocabid',
    'audio',
    'notes',
    'examples',
    'examples_of_this_word',
    'disambiguation',
    'tts',
    YamlParserService.cardsKey,
    ...YamlParserService.readingKeys,
    ...YamlParserService.simplifiedKeys,
    ...YamlParserService.traditionalKeys,
    ...YamlParserService.hanjaKeys,
    ...YamlParserService.kanjiKeys,
    ...YamlParserService.variantsKeys,
    ...YamlParserService.onyomiKeys,
    ...YamlParserService.kunyomiKeys,
    ...YamlParserService.zhuyinKeys,
  };

  /// Chinese by any of its codes: a `zh:` word in a `target: yue` lesson.
  static const _chinese = {'zh', 'cmn', 'yue'};

  static bool _sameLanguage(String a, String b) =>
      a == b || (_chinese.contains(a) && _chinese.contains(b));

  /// Whether [key] is a language code rather than another field's name.
  static bool isLanguageCode(String key) =>
      !_fieldKeys.contains(key) && RegExp(r'^[a-z]{2,3}$').hasMatch(key);

  /// What [key], lowercased, holds; null for neither the word nor the
  /// meaning. A language-code key is the word when it is the lesson's
  /// language, and the meaning when it is the language of the meanings, or,
  /// while that is not known, any other code in
  /// [YamlParserService.languageKeys], which then becomes it. Without the
  /// lesson's language, any of those codes but `en` is the word.
  _KeyRole? roleOf(String key) {
    if (YamlParserService.wordKeys.contains(key)) return _KeyRole.word;
    if (YamlParserService.meaningKeys.contains(key)) return _KeyRole.meaning;
    final code = key == 'eng' ? 'en' : key;
    if (!isLanguageCode(code)) return null;
    final target = _target;
    if (target == null
        ? code != 'en' && YamlParserService.languageKeys.contains(code)
        : _sameLanguage(code, target)) {
      return _KeyRole.word;
    }
    final meaning = _meaning;
    if (meaning != null) return code == meaning ? _KeyRole.meaning : null;
    if (!YamlParserService.languageKeys.contains(code)) return null;
    _meaning = code;
    return _KeyRole.meaning;
  }
}

/// The fields of one example of a word: its sentence and translation as
/// written (with any `**`), the keys they are under, and its recording,
/// text-to-speech text and notes.
({
  String target,
  String translation,
  Object? targetKey,
  Object? translationKey,
  String? audio,
  String? tts,
  String notes,
})
_exampleFields(Map example, _LessonKeys keys) {
  var target = '';
  var translation = '';
  Object? targetKey;
  Object? translationKey;
  String? tts;
  for (final field in example.entries) {
    final key = field.key.toString().trim().toLowerCase();
    final value = field.value?.toString().trim() ?? '';
    final role = keys.roleOf(key);
    if (role == _KeyRole.word && target.isEmpty) {
      target = value;
      if (value.isNotEmpty) targetKey = field.key;
    } else if (role == _KeyRole.meaning && translation.isEmpty) {
      translation = value;
      if (value.isNotEmpty) translationKey = field.key;
    } else if (_isTtsKey(key) && value.isNotEmpty) {
      tts = value;
    }
  }
  return (
    target: target,
    translation: translation,
    targetKey: targetKey,
    translationKey: translationKey,
    audio: example['audio']?.toString().trim(),
    tts: tts,
    notes: example['notes'] == null ? '' : _notesText(example['notes']),
  );
}

List<ExampleSentence> _parseExampleSentences(String yaml) {
  final doc = loadYaml(yaml);
  final examples = doc is Map ? doc['examples'] : null;
  if (examples is! List) {
    throw const FormatException('Expected an "examples:" list.');
  }
  return _exampleSentences(examples);
}

/// The examples in [examples], a YAML list written as in a word's `examples`
/// in a lesson, skipping those without a sentence. Read without the lesson,
/// as an AI chat gives them: `target:` and `meaning:`, or the keys of
/// older answers (`ko:` and `en:`).
List<ExampleSentence> _exampleSentences(List examples) {
  return [
    for (final example in examples)
      if (example is Map)
        if (_exampleFields(example, _LessonKeys()) case final fields
            when fields.target.isNotEmpty)
          (
            sentence: Sentence(
              targetText: Sentence.stripEmphasis(fields.target),
              translationText: Sentence.stripEmphasis(fields.translation),
              audioUrl: fields.audio,
              ttsText: fields.tts,
              notes: fields.notes,
            ),
            emphasis: SentenceEmphasis(
              target: fields.target,
              translation: fields.translation,
            ),
          ),
  ];
}

NewWordSuggestion _parseNewWordSuggestion(String yaml) {
  final doc = loadYaml(yaml);
  final entry = doc is Map ? doc['new_word'] : null;
  if (entry is! Map) {
    throw const FormatException('Expected a "new_word:" map.');
  }
  return _newWordSuggestionOf(entry);
}

NewWordSuggestion _newWordSuggestionOf(Map entry) {
  var word = '';
  var meaning = '';
  String? reading;
  String? kanji;
  // Read without the lesson, as [_exampleSentences] reads examples.
  final keys = _LessonKeys();
  for (final field in entry.entries) {
    final value = field.value;
    if (value is Map || value is List) continue;
    final key = field.key.toString().trim().toLowerCase();
    final text = value?.toString().trim() ?? '';
    final role = keys.roleOf(key);
    if (role == _KeyRole.word && word.isEmpty) {
      word = text;
    } else if (role == _KeyRole.meaning && meaning.isEmpty) {
      meaning = text;
    } else if (YamlParserService.readingKeys.contains(key) && text.isNotEmpty) {
      reading = text;
    } else if (YamlParserService.kanjiKeys.contains(key) && text.isNotEmpty) {
      kanji = text;
    }
  }
  if (word.isEmpty || meaning.isEmpty) {
    throw const FormatException('A new word needs a word and a meaning.');
  }
  final saved = entry['examples_of_this_word'];
  final added = entry['examples'];
  return (
    word: word,
    meaning: meaning,
    reading: reading,
    kanji: kanji,
    notes: entry['notes'] == null ? '' : _notesText(entry['notes']),
    savedExamples: <int>{
      if (saved is List)
        for (final number in saved)
          if (number is int && number >= 1) number - 1,
    }.toList(),
    newExamples: added is List ? _exampleSentences(added) : const [],
  );
}

Map<String, String> _parseEntryChanges(
  String yaml, {
  required String language,
}) {
  final doc = loadYaml(yaml);
  final entry = doc is Map ? doc['entry_changes'] : null;
  if (entry is! Map) {
    throw const FormatException('Expected an "entry_changes:" map.');
  }
  final keys = _LessonKeys(targetLanguage: language);
  final changes = <String, String>{};
  for (final field in entry.entries) {
    if (field.value is Map) continue;
    final key = field.key.toString().trim().toLowerCase();
    final text = _formText(field.value);
    if (text.isEmpty) continue;
    final name = keys.roleOf(key) == _KeyRole.meaning
        ? 'meaning'
        : _formFieldOf(key, LanguageSupport.of(language));
    if (name != null) changes.putIfAbsent(name, () => text);
  }
  return changes;
}

/// The [VocabSource.formFields] name of what [key], lowercased, holds in a
/// lesson whose language is [support]'s; null when it is no reading or form.
String? _formFieldOf(String key, LanguageSupport support) {
  for (final (field, keys) in const [
    (VocabSource.pinyinField, YamlParserService.pinyinKeys),
    (VocabSource.jyutpingField, YamlParserService.jyutpingKeys),
  ]) {
    // A reading in the system the language keeps apart from its own.
    if (support.otherReadingKey == field && keys.contains(key)) return field;
  }
  for (final (field, keys) in const [
    (VocabSource.readingField, YamlParserService.readingKeys),
    (VocabSource.simplifiedField, YamlParserService.simplifiedKeys),
    (VocabSource.traditionalField, YamlParserService.traditionalKeys),
    (VocabSource.hanjaField, YamlParserService.hanjaKeys),
    (VocabSource.kanjiField, YamlParserService.kanjiKeys),
    (VocabSource.variantsField, YamlParserService.variantsKeys),
    (VocabSource.onyomiField, YamlParserService.onyomiKeys),
    (VocabSource.kunyomiField, YamlParserService.kunyomiKeys),
    (VocabSource.zhuyinField, YamlParserService.zhuyinKeys),
  ]) {
    if (keys.contains(key)) return field;
  }
  return null;
}

YamlParseResult _parseLessonYaml(
  String yamlString, {
  String? defaultTitle,
  String? defaultUnitTitle,
  bool allowMarkdown = true,
  String? sourcePath,
  String? language,
  bool languagePicked = true,
  Map<String, WordFill>? fills,
}) {
  final wordsToFill = <String, WordToFill>{};
  // Whether nothing in the lesson but its script says its language.
  var languageFromScript = false;
  String settle(String? detected) {
    languageFromScript = detected != null;
    return LanguageSupport.settle(detected, language, picked: languagePicked) ??
        (throw const LessonLanguageUnknownException());
  }

  final source = yamlString.trim();
  // Markdown without frontmatter is a lesson when it has a `## Vocabulary`
  // section: its words are read from the section.
  final wordsFromSection =
      !source.startsWith('---') && _isSectionOnlyMarkdown(source);
  var frontMatter = wordsFromSection ? '---\n---\n$source' : source;
  String? markdownTitle;
  String markdownContent = '';
  String? removedVocabularySection;
  VocabularySectionReading? sectionReading;
  String? sectionLanguage;
  final isMarkdown = frontMatter.startsWith('---');
  if (isMarkdown && !allowMarkdown) {
    throw const FormatException(YamlParserService.markdownNotAllowed);
  }
  if (isMarkdown) {
    final frontMatterParts = _splitMarkdownFrontmatter(frontMatter);
    final markdownBody = frontMatterParts.$2;
    final vocabularySection = YamlParserService.vocabularySectionPattern;
    removedVocabularySection = _vocabularySectionOf(markdownBody);
    if (wordsFromSection) {
      sectionLanguage = settle(
        _guessSectionLanguage(removedVocabularySection ?? '', context: source),
      );
      sectionReading = _parseVocabularySection(
        removedVocabularySection ?? '',
        targetLanguage: sectionLanguage,
        takeBare: fills == null ? null : (word) => fills.containsKey(word.key),
      );
      for (final word in sectionReading.withoutMeaning) {
        wordsToFill[word.key] = word;
      }
    }
    markdownContent = _withVocabularyNotes(
      markdownBody,
      sectionReading?.notes ?? '',
    ).trim();
    final bodyLines = markdownContent
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (vocabularySection.hasMatch(markdownBody) &&
        bodyLines.length == 1 &&
        RegExp(r'^#\s+.+$').hasMatch(bodyLines.single)) {
      markdownContent = '';
    }
    final headingTitle = RegExp(
      r'^#\s+(.+)$',
      multiLine: true,
    ).firstMatch(markdownBody)?.group(1)?.trim();
    markdownTitle = headingTitle == null
        ? null
        : LessonLink.splitHeadingAttributes(headingTitle).$1
              .replaceAll(r'\~', '~');
    frontMatter = frontMatterParts.$1;
  }

  final doc = sectionReading == null
      ? loadYaml(frontMatter)
      : {
          'target': sectionLanguage,
          'vocabulary': {
            for (final word in sectionReading.words) word.section: <Object>[],
          },
        };
  if (sectionReading != null) {
    final vocabulary = (doc as Map)['vocabulary'] as Map;
    for (final word in sectionReading.words) {
      (vocabulary[word.section] as List).add(
        _sectionWordYaml(word, targetLanguage: sectionLanguage!),
      );
    }
  }
  if (doc is! Map) {
    throw const FormatException('YAML root must be a map/dictionary.');
  }
  if (isMarkdown &&
      (!doc.containsKey('vocabulary') ||
          (doc['vocabulary'] != null && doc['vocabulary'] is! Map))) {
    throw const FormatException(
      'Markdown frontmatter must contain a vocabulary map.',
    );
  }

  String title = defaultTitle ?? markdownTitle ?? 'Imported Lesson';
  String? unitTitle = defaultUnitTitle;
  // Set from `target:`, else decided below, before the entries are read.
  String targetLang = '';
  // The `meaning:` of the file, if it has one, else decided by its keys
  // ([_LessonKeys]), else none.
  String? statedMeaningLang;
  // The `target:` of the file, if it has one.
  String? statedTargetLang;
  // The file's `cards:`, the reading cards each word turns on unless it
  // lists its own (#470); null when it has none.
  Set<CardDirection>? fileCards;

  // 1. Detect lesson title & languages if present at root
  for (final key in doc.keys) {
    final keyStr = key.toString().trim();
    final lowerKey = keyStr.toLowerCase();
    if (lowerKey == 'lesson' || lowerKey == 'title' || lowerKey == 'name') {
      if (defaultTitle == null && markdownTitle == null) {
        title = doc[key].toString().trim();
      }
    } else if (lowerKey == 'target' ||
        lowerKey == 'target_lang' ||
        lowerKey == 'language') {
      targetLang = doc[key].toString().trim();
      statedTargetLang = targetLang;
    } else if ((lowerKey == 'meaning' ||
            lowerKey == 'native' ||
            lowerKey == 'native_lang') &&
        doc[key] is! Map &&
        doc[key] is! List) {
      // `native:` and `native_lang:` are the names before #352.
      final value = doc[key]?.toString().trim() ?? '';
      if (value.isNotEmpty) statedMeaningLang ??= value;
    } else if (lowerKey == 'unit' || lowerKey == 'unit_title') {
      unitTitle ??= doc[key].toString().trim();
    } else if (lowerKey == YamlParserService.cardsKey) {
      fileCards = _cardsOf(doc[key]);
    }
  }

  final vocabulary = doc['vocabulary'];
  final vocabularyDoc = isMarkdown
      ? (vocabulary as Map? ?? const <dynamic, dynamic>{})
      : vocabulary is Map
      ? vocabulary
      : doc;
  if (statedTargetLang == null) {
    final hint = _entryLanguageHint(vocabularyDoc);
    targetLang =
        hint.key ??
        settle(
          _scriptLanguage(hint.words, context: source) ??
              // Words still in a `## Vocabulary` section, which import leaves
              // out of the lesson text.
              (removedVocabularySection == null
                  ? null
                  : _guessSectionLanguage(
                      removedVocabularySection,
                      context: source,
                    )) ??
              _scriptLanguage([markdownContent], context: source),
        );
  }
  final keys = _LessonKeys(
    targetLanguage: targetLang,
    meaningLanguage: statedMeaningLang,
  );
  final List<VocabItem> vocabList = [];
  final List<Sentence> allSentences = [];
  final List<MissingEmphasis> missingEmphasis = [];
  final locations = <VocabEntryLocation>[];
  final sentenceById = <String, Sentence>{};
  final filledWords = <String, String>{};
  var writtenMeanings = false;
  final sections = <String, VocabSectionLocation>{};
  final vocabularyPath = <Object?>[
    if (isMarkdown || vocabulary is Map) 'vocabulary',
  ];

  void parseSection(
    String sectionName,
    dynamic value,
    List<String> parent,
    List<Object?> yamlPath,
  ) {
    final sectionPath = [...parent, sectionName];
    if (value is Map) {
      sections.putIfAbsent(
        YamlParseResult.sectionKey(sectionPath),
        () => VocabSectionLocation(yamlPath, isList: false),
      );
      for (final child in value.entries) {
        parseSection(child.key.toString().trim(), child.value, sectionPath, [
          ...yamlPath,
          child.key,
        ]);
      }
      return;
    }
    if (value is! List) return;
    sections.putIfAbsent(
      YamlParseResult.sectionKey(sectionPath),
      () => VocabSectionLocation(yamlPath, isList: true),
    );

    for (var itemIndex = 0; itemIndex < value.length; itemIndex++) {
      // By the file's `target:` when it has one: a `zh:` entry key in a
      // `target: zh-HK` lesson is Cantonese.
      final wordSupport = LanguageSupport.of(statedTargetLang ?? targetLang);
      var item = value[itemIndex];
      var entrySection = sectionPath;
      // `- 食べる` alone, under `vocabulary:`; elsewhere in plain YAML, a list
      // of text may be anything.
      final bare = item is String && vocabulary is Map
          ? _bareWord(item, sectionName, statedTargetLang ?? targetLang)
          : null;
      if (bare != null) {
        item = _sectionWordYaml(
          bare,
          targetLanguage: statedTargetLang ?? targetLang,
        );
      }
      if (item is! Map) continue;
      final asked = _wordToFillOf(
        item,
        keys,
        wordSupport,
        isKanji: _isKanjiSection(sectionPath, wordSupport),
      );
      if (asked != null) {
        wordsToFill[asked.key] = asked;
        if (fills != null) {
          final fill = fills[asked.key];
          if (fill == null) continue;
          filledWords[fill.id] = asked.key;
          item = _filledEntry(item, fill);
          // Listed under no part of speech: the dictionary's.
          if (sectionPath.length == 1 && sectionName.toLowerCase() == 'words') {
            entrySection = [fill.section];
          }
        }
      }
      if (bare != null && fills == null) continue;
      Object? targetKey;
      Object? translationKey;
      Object? ttsKey;
      final formKeys = <String, Object?>{};
      final exampleLocations = <ExampleLocation>[];
      String targetWord = '';
      String translation = '';
      String reading = '';
      String simplified = '';
      String traditional = '';
      String hanja = '';
      String kanji = '';
      String variants = '';
      String onyomi = '';
      String kunyomi = '';
      String pinyin = '';
      String jyutping = '';
      String zhuyin = '';
      // Reading keys in the order the entry has them, sorted out once the
      // lesson's language is known (#566).
      final readingFields = <(String, Object?, String)>[];
      String? vocabId;
      String? vocabAudio;
      String? ttsText;
      String notes = '';
      String disambiguation = '';
      Set<CardDirection>? itemCards;
      final List<String> itemSentenceIds = [];
      final Map<String, SentenceEmphasis> itemEmphasis = {};

      for (final field in item.entries) {
        final key = field.key.toString().trim().toLowerCase();
        if (['id', 'vocab_id', 'vocabid'].contains(key)) {
          final value = field.value?.toString().trim();
          if (value != null && value.isNotEmpty) vocabId = value;
        }
      }

      if (item['audio'] != null) {
        vocabAudio = item['audio'].toString().trim();
      }
      if (item['notes'] != null) {
        notes = _notesText(item['notes']);
      }
      if (item['disambiguation'] != null) {
        disambiguation = item['disambiguation'].toString().trim();
      }
      if (item.containsKey(YamlParserService.cardsKey)) {
        itemCards = _cardsOf(item[YamlParserService.cardsKey]);
      }

      for (final field in item.entries) {
        final fKey = field.key.toString().trim().toLowerCase();
        final fVal = field.value?.toString().trim() ?? '';

        final role = keys.roleOf(fKey);
        if (role == _KeyRole.word && targetWord.isEmpty) {
          targetWord = fVal;
          if (fVal.isNotEmpty) targetKey = field.key;
          if (!YamlParserService.wordKeys.contains(fKey)) {
            // Infer target lang from key
            targetLang = fKey == 'eng' ? 'en' : fKey;
          }
        } else if (role == _KeyRole.meaning && translation.isEmpty) {
          translation = fVal;
          if (fVal.isNotEmpty) translationKey = field.key;
        } else if (_isTtsKey(fKey) && fVal.isNotEmpty) {
          ttsText = fVal; // tts: alternate text for TTS
          ttsKey = field.key;
        } else if (YamlParserService.readingKeys.contains(fKey)) {
          readingFields.add((fKey, field.key, _formText(field.value)));
        } else if (YamlParserService.zhuyinKeys.contains(fKey) &&
            zhuyin.isEmpty) {
          zhuyin = _formText(field.value);
          if (zhuyin.isNotEmpty) {
            formKeys[VocabSource.zhuyinField] = field.key;
          }
        } else if (YamlParserService.simplifiedKeys.contains(fKey) &&
            simplified.isEmpty) {
          simplified = _formText(field.value);
          if (simplified.isNotEmpty) {
            formKeys[VocabSource.simplifiedField] = field.key;
          }
        } else if (YamlParserService.traditionalKeys.contains(fKey) &&
            traditional.isEmpty) {
          traditional = _formText(field.value);
          if (traditional.isNotEmpty) {
            formKeys[VocabSource.traditionalField] = field.key;
          }
        } else if (YamlParserService.hanjaKeys.contains(fKey) &&
            hanja.isEmpty) {
          hanja = _formText(field.value);
          if (hanja.isNotEmpty) {
            formKeys[VocabSource.hanjaField] = field.key;
          }
        } else if (YamlParserService.kanjiKeys.contains(fKey) &&
            kanji.isEmpty) {
          kanji = _formText(field.value);
          if (kanji.isNotEmpty) {
            formKeys[VocabSource.kanjiField] = field.key;
          }
        } else if (YamlParserService.variantsKeys.contains(fKey) &&
            variants.isEmpty) {
          variants = _formText(field.value);
          if (variants.isNotEmpty) {
            formKeys[VocabSource.variantsField] = field.key;
          }
        } else if (YamlParserService.onyomiKeys.contains(fKey) &&
            onyomi.isEmpty) {
          onyomi = _formText(field.value);
          if (onyomi.isNotEmpty) {
            formKeys[VocabSource.onyomiField] = field.key;
          }
        } else if (YamlParserService.kunyomiKeys.contains(fKey) &&
            kunyomi.isEmpty) {
          kunyomi = _formText(field.value);
          if (kunyomi.isNotEmpty) {
            formKeys[VocabSource.kunyomiField] = field.key;
          }
        }
      }

      // A reading in the system the lesson keeps apart is that field, not
      // the reading: `jyutping:` in a Mandarin lesson, `pinyin:` in a
      // Cantonese one. The first of each with text wins.
      final otherField = wordSupport.otherReadingKey;
      for (final (key, yamlKey, text) in readingFields) {
        if (text.isEmpty) continue;
        final field = switch (otherField) {
          VocabSource.pinyinField
              when YamlParserService.pinyinKeys.contains(key) =>
            VocabSource.pinyinField,
          VocabSource.jyutpingField
              when YamlParserService.jyutpingKeys.contains(key) =>
            VocabSource.jyutpingField,
          _ => VocabSource.readingField,
        };
        if (formKeys.containsKey(field)) continue;
        formKeys[field] = yamlKey;
        switch (field) {
          case VocabSource.pinyinField:
            pinyin = text;
          case VocabSource.jyutpingField:
            jyutping = text;
          default:
            reading = text;
        }
      }

      if (item['examples'] is List) {
        final examples = item['examples'] as List;
        for (var exIndex = 0; exIndex < examples.length; exIndex++) {
          final ex = examples[exIndex];
          if (ex is! Map) continue;
          final (
            target: exTarget,
            translation: exTrans,
            targetKey: exTargetKey,
            translationKey: exTransKey,
            audio: exAudio,
            tts: exTts,
            notes: exNotes,
          ) = _exampleFields(
            ex,
            keys,
          );

          if (exTarget.isNotEmpty || exTrans.isNotEmpty) {
            // The sentence is shared and kept plain; the `**` marking is
            // this word's own.
            if (exTarget.isNotEmpty && !Sentence.hasEmphasis(exTarget)) {
              // Keep going: the whole file is reported at once.
              missingEmphasis.add((word: targetWord, sentence: exTarget));
              continue;
            }
            final sentence = Sentence(
              targetText: Sentence.stripEmphasis(exTarget),
              translationText: Sentence.stripEmphasis(exTrans),
              audioUrl: exAudio,
              ttsText: exTts,
              notes: exNotes,
            );
            allSentences.add(sentence);
            sentenceById[sentence.id] = sentence;
            itemSentenceIds.add(sentence.id);
            exampleLocations.add(
              ExampleLocation(
                index: exIndex,
                sentenceId: sentence.id,
                targetKey: exTargetKey,
                translationKey: exTransKey,
              ),
            );
            itemEmphasis[sentence.id] = SentenceEmphasis(
              target: exTarget,
              translation: exTrans,
            );
          }
        }
      }

      if (targetWord.isNotEmpty || translation.isNotEmpty) {
        if (asked == null && translation.isNotEmpty) writtenMeanings = true;
        // A single character, in the section of the lesson's language that
        // holds them (#211).
        final isCharacter = entrySection.any(
          LanguageSupport.of(targetLang).isCharacterSection,
        );
        // By the language's code, whatever the key: `zh:` and `target:`
        // in a `target: zh-TW` lesson give one id.
        final id =
            vocabId ??
            _generatedVocabId(
              Lesson.languageCodeOf(targetLang),
              targetWord,
              translation,
              isCharacter: isCharacter,
            );
        // The section is `character`, whatever an old file named it; what
        // the file said stays in [VocabSource.sectionPath].
        final section = isCharacter
            ? YamlParserService.withCharacterSection(
                entrySection,
                LanguageSupport.of(targetLang),
              )
            : entrySection;
        final vocab = VocabItem(
          id: id,
          idIsExplicit: vocabId != null,
          isCharacter: isCharacter,
          targetWord: targetWord,
          translation: translation,
          reading: reading,
          simplified: simplified,
          traditional: traditional,
          hanja: hanja,
          kanji: kanji,
          variants: variants,
          onyomi: onyomi,
          kunyomi: kunyomi,
          pinyin: pinyin,
          jyutping: jyutping,
          zhuyin: zhuyin,
          pos: section.last,
          sectionPath: section,
          audioUrl: vocabAudio,
          ttsText: ttsText,
          notes: notes,
          disambiguation: disambiguation,
          sentenceIds: itemSentenceIds,
          sentenceEmphasis: itemEmphasis,
        );
        // The reading cards asked for that the word has a reading for, on.
        final offered = vocab.readingPrompts(wordSupport);
        for (final direction in itemCards ?? fileCards ?? const {}) {
          if (offered.containsKey(direction)) {
            vocab.shared.ensureCard(direction).isEnabled = true;
          }
        }
        vocab.source = VocabSource(
          targetWord: targetWord,
          translation: translation,
          reading: reading,
          simplified: simplified,
          traditional: traditional,
          hanja: hanja,
          kanji: kanji,
          variants: variants,
          onyomi: onyomi,
          kunyomi: kunyomi,
          pinyin: pinyin,
          jyutping: jyutping,
          zhuyin: zhuyin,
          sectionPath: entrySection,
          examples: [
            for (final id in itemSentenceIds)
              vocab.exampleKey(sentenceById[id]!),
          ],
          fromDictionary: filledWords.containsKey(id),
        );
        vocabList.add(vocab);
        locations.add(
          VocabEntryLocation(
            path: [...yamlPath, itemIndex],
            targetKey: targetKey,
            translationKey: translationKey,
            ttsKey: ttsKey,
            formKeys: formKeys,
            examples: exampleLocations,
            hasExamples: item['examples'] is List,
          ),
        );
      }
    }
  }

  for (final entry in vocabularyDoc.entries) {
    final sectionName = entry.key.toString().trim();
    // A plain YAML file's `cards:` sits beside its sections.
    if (identical(vocabularyDoc, doc) &&
        sectionName.toLowerCase() == YamlParserService.cardsKey) {
      continue;
    }
    if (sectionName.isNotEmpty) {
      parseSection(sectionName, entry.value, const [], [
        ...vocabularyPath,
        entry.key,
      ]);
    }
  }

  // Entries keyed by a language (`zh:`) say the language but not the region
  // or script. The file's `target: zh-TW` says both, so it is kept when it
  // is that same language: the region picks the voice and tells which
  // characters the lesson is written in. A region that says nothing more
  // than the language (`ko-KR`, `ja-JP`) is dropped. Generated ids were
  // made from the language as it was read above, and still are.
  final stated = statedTargetLang;
  final lessonTargetLang = Lesson.withoutDefaultRegion(
    stated != null &&
            stated.toLowerCase() != targetLang &&
            Lesson.languageCodeOf(stated) == targetLang
        ? stated
        : targetLang,
  );

  final lesson = Lesson(
    title: title,
    unitTitle: unitTitle,
    targetLanguage: lessonTargetLang,
    // Dictionaries give English meanings; ones the lesson wrote beside them
    // may be in another language.
    meaningLanguage:
        statedMeaningLang ??
        keys.meaningLanguage ??
        (filledWords.isNotEmpty && !writtenMeanings ? 'en' : ''),
    vocabularies: vocabList,
    markdownContent: markdownContent,
    fileName: _markdownFileName(sourcePath),
    fileFolder: _markdownFileName(sourcePath) == null
        ? null
        : _folderOf(sourcePath!),
  );

  if (missingEmphasis.isNotEmpty) {
    throw MissingEmphasisException(missingEmphasis);
  }

  // Link sentence lessonId
  for (final s in allSentences) {
    s.lessonId = lesson.id;
  }

  return YamlParseResult(
    lesson: lesson,
    sentences: allSentences,
    locations: locations,
    sections: sections,
    vocabularyPath: vocabularyPath,
    vocabularySection: removedVocabularySection,
    wordsFromSection: wordsFromSection,
    languageFromScript: languageFromScript,
    wordsToFill: wordsToFill.values.toList(),
    skippedWords: [
      if (fills != null)
        for (final word in wordsToFill.values)
          if (!fills.containsKey(word.key)) word,
    ],
    filledWords: filledWords,
  );
}

/// The word of [item], an entry with a word and no meaning, for a dictionary
/// to fill in. Null for any other: one with an `id` was written by the app
/// or another tool, meaning or not, and one that [isKanji] can be studied by
/// its on'yomi and kun'yomi alone.
WordToFill? _wordToFillOf(
  Map item,
  _LessonKeys keys,
  LanguageSupport support, {
  required bool isKanji,
}) {
  var word = '';
  var reading = '';
  final forms = <String, String>{};
  for (final field in item.entries) {
    final key = field.key.toString().trim().toLowerCase();
    final role = keys.roleOf(key);
    if (role == _KeyRole.word) {
      if (word.isEmpty) word = field.value?.toString().trim() ?? '';
      continue;
    }
    final text = _formText(field.value);
    if (text.isEmpty) continue;
    if (role == _KeyRole.meaning ||
        const ['id', 'vocab_id', 'vocabid'].contains(key) ||
        (isKanji &&
            (YamlParserService.onyomiKeys.contains(key) ||
                YamlParserService.kunyomiKeys.contains(key)))) {
      return null;
    }
    if (YamlParserService.readingKeys.contains(key)) {
      final other = switch (support.otherReadingKey) {
        VocabSource.pinyinField => YamlParserService.pinyinKeys,
        VocabSource.jyutpingField => YamlParserService.jyutpingKeys,
        _ => const <String>[],
      };
      if (reading.isEmpty && !other.contains(key)) reading = text;
    } else if (YamlParserService.sectionFormKeys.contains(key) &&
        !const [
          VocabSource.variantsField,
          VocabSource.onyomiField,
          VocabSource.kunyomiField,
        ].contains(key)) {
      forms[key] = text;
    }
  }
  return word.isEmpty
      ? null
      : WordToFill(word, reading: reading, forms: forms, isKanji: isKanji);
}

/// Whether the entries of the section at [path] are kanji in a lesson of
/// [language] ([VocabItem.isKanjiEntryIn]).
bool _isKanjiSection(Iterable<String> path, LanguageSupport language) =>
    language.hasKanjiReadings && path.any(language.isCharacterSection);

/// [item], an entry without a meaning, with what [fill] says of its word.
/// What the lesson says stays: its reading, forms, and its notes and
/// examples before the dictionary's.
Map<Object?, Object?> _filledEntry(Map item, WordFill fill) {
  final given = {
    for (final field in item.entries)
      if (field.value != null && field.value.toString().trim().isNotEmpty)
        field.key.toString().trim().toLowerCase(),
  };
  final hasReading = given.any(YamlParserService.readingKeys.contains);
  List<Object?> listOf(Object? value) => switch (value) {
    null => const [],
    final List list => list,
    _ => [value],
  };
  return {
    ...item,
    for (final MapEntry(:key, :value) in fill.entry.entries)
      if (key == 'notes' || key == 'examples')
        key: [...listOf(item[key]), ...listOf(value)]
      else if (!given.contains(key) &&
          !(hasReading && YamlParserService.readingKeys.contains(key)))
        key: value,
  };
}

/// The reading cards a `cards:` key turns on (#470): a name or a list of
/// them. `reading` is every card that asks for a reading from the word as
/// written (a kanji's on'yomi and kun'yomi too), `meaning-reading` the one
/// that asks for it from the meaning, and `onyomi` and `kunyomi` (or `on`
/// and `kun`) one of a kanji's. Other names are left out: the two cards
/// every word has follow their own rules.
Set<CardDirection> _cardsOf(Object? value) {
  final names = value is List ? value : [value];
  return {
    for (final name in names)
      ...?YamlParserService.cardNames[name?.toString().trim().toLowerCase()],
  };
}

/// What the entries under [vocabulary] say about their language before
/// they are read: the first language key an entry is keyed by (`ja:`; not
/// `en:`, which is taken for the meaning), and the words of entries keyed by
/// `target:`, `term:` or `word:`, whose script can tell it.
({String? key, List<String> words}) _entryLanguageHint(Object? vocabulary) {
  String? key;
  final words = <String>[];
  void visit(Object? node) {
    if (node is List) {
      node.forEach(visit);
      return;
    }
    if (node is! Map) return;
    for (final entry in node.entries) {
      final name = entry.key.toString().trim().toLowerCase();
      if (YamlParserService.wordKeys.contains(name)) {
        words.add(entry.value?.toString() ?? '');
        return;
      }
      if (name == 'en' || !YamlParserService.languageKeys.contains(name)) {
        continue;
      }
      key ??= name;
      return;
    }
    node.values.forEach(visit);
  }

  visit(vocabulary);
  return (key: key, words: words);
}

String _formText(Object? value) => value is List
    ? [
        for (final item in value)
          if ((item?.toString().trim() ?? '').isNotEmpty)
            item.toString().trim(),
      ].join(VocabItem.variantsSeparator)
    : value?.toString().trim() ?? '';

Object _formYaml(String value) {
  final variants = VocabItem.variantsOf(value);
  return switch (variants) {
    [] => '',
    [final single] => single,
    _ => variants,
  };
}

/// The id of an entry without an `id`, made from its word and meaning. A
/// character's is made apart from a word's, so the character 学 and the word
/// 学 with the same meaning are two entries with cards of their own (#211).
String _generatedVocabId(
  String targetLanguage,
  String targetWord,
  String translation, {
  bool isCharacter = false,
}) {
  String normalize(String value) => value
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll(RegExp(r'[*_`~]'), '')
      .toLowerCase()
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  final identity = [
    normalize(targetLanguage),
    normalize(targetWord),
    normalize(translation),
    if (isCharacter) LanguageSupport.characterSection,
  ].join('\u0000');
  return 'auto-${sha256.convert(utf8.encode(identity))}';
}

/// `notes` may be one string or a list of strings (joined as paragraphs).
String _notesText(dynamic value) {
  if (value is List) {
    return value
        .map((note) => note.toString().trim())
        .where((note) => note.isNotEmpty)
        .join('\n\n');
  }
  return value.toString().trim();
}

/// `tts` holds alternate text for TTS. The old names `<lang>_text` (such as
/// `ko_text`) and `target_text` (written by older exports) are still read.
bool _isTtsKey(String key) {
  if (key == 'tts') return true;
  if (!key.endsWith('_text')) return false;
  final name = key.substring(0, key.length - '_text'.length);
  return YamlParserService.wordKeys.contains(name) ||
      (name != 'en' && YamlParserService.languageKeys.contains(name));
}

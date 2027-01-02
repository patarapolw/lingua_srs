part of '../yaml_parser_service.dart';

// Reading a `## Vocabulary` section: entries, their forms, notes and examples.

Map<String, Object> _sectionWordYaml(
  SectionWord word, {
  required String targetLanguage,
}) {
  final language = targetLanguage.toLowerCase();
  // A kanji's readings are its on'yomi and kun'yomi, not how a word is read.
  final kanji =
      _isKanjiSection([word.section], LanguageSupport.of(targetLanguage))
      ? LanguageSupport.of(targetLanguage).kanjiReadings(word.reading)
      : null;
  final forms = {
    ...word.forms,
    if (kanji != null) ...{
      if (kanji.onyomi.isNotEmpty) VocabSource.onyomiField: kanji.onyomi,
      if (kanji.kunyomi.isNotEmpty) VocabSource.kunyomiField: kanji.kunyomi,
    },
  };
  final notes = [...word.notes];
  final examples = <Map<String, Object>>[];
  for (final example in word.examples) {
    final sentence = _emphasizeWord(
      example.sentence,
      word.word,
      alternatives: word.forms.values.expand(VocabItem.variantsOf),
      language: language,
    );
    if (sentence == null) {
      notes.add(
        'Example: ${example.sentence}'
        '${example.translation.isEmpty ? '' : ' — ${example.translation}'}',
      );
      continue;
    }
    examples.add({
      'target': sentence,
      if (example.translation.isNotEmpty) 'meaning': example.translation,
      'notes': ?_sectionNotesValue(example.notes),
    });
  }
  return {
    'target': word.word,
    if (word.reading.isNotEmpty && kanji == null)
      LanguageSupport.of(targetLanguage).readingKey: _formYaml(word.reading),
    for (final MapEntry(:key, :value) in forms.entries)
      if (value.isNotEmpty && value != word.word) key: _formYaml(value),
    if (word.meaning.isNotEmpty) 'meaning': word.meaning,
    'notes': ?_sectionNotesValue(notes),
    if (examples.isNotEmpty) 'examples': examples,
  };
}

/// Notes as the frontmatter writes them: one string, a list of
/// paragraphs, or null for none.
Object? _sectionNotesValue(List<String> notes) {
  final kept = [
    for (final note in notes)
      if (note.trim().isNotEmpty) note.trim(),
  ];
  if (kept.isEmpty) return null;
  return kept.length == 1 ? kept.single : kept;
}

String? _nearMissVocabularyHeading(String markdown) {
  for (final match in RegExp(
    r'^##[ \t]+(vocabular(?:y|ies))[ \t]*:?[ \t]*$',
    multiLine: true,
    caseSensitive: false,
  ).allMatches(markdown)) {
    final heading = match[0]!.trim();
    if (heading != '## Vocabulary') return heading;
  }
  return null;
}

String? _vocabularySectionOf(String markdown) {
  if (!YamlParserService.vocabularySectionPattern.hasMatch(markdown)) {
    return null;
  }
  return [
    for (final match in YamlParserService.vocabularySectionPattern.allMatches(
      markdown,
    ))
      _vocabularySectionText(match[0]!),
  ].where((text) => text.isNotEmpty).join('\n\n');
}

/// The text of a [YamlParserService.vocabularySectionPattern] match, without
/// its heading and closing comment.
String _vocabularySectionText(String match) => match
    .replaceFirst(RegExp(r'^\r?\n?## Vocabulary'), '')
    .replaceFirst(RegExp(r'\r?\n<!-- /Vocabulary -->$'), '')
    .trim();

VocabularySectionReading _parseVocabularySection(
  String section, {
  required String targetLanguage,
  bool Function(WordToFill word)? takeBare,
}) {
  final language = targetLanguage.trim().toLowerCase();
  final words = <SectionWord>[];
  final unread = <String>[];
  final withoutMeaning = <WordToFill>[];
  final kept = <String>[];
  var current = 'words';
  String? heading;

  void keep(String line) {
    if (heading != null) {
      if (kept.isNotEmpty && kept.last.trim().isNotEmpty) kept.add('');
      kept
        ..add(heading!)
        ..add('');
      heading = null;
    }
    kept.add(line);
  }

  SectionWord? entry;
  var entryIndent = 0;
  // Whether [entry] is a bare word that was not taken: the lines under it
  // are kept with it.
  var skipped = false;
  SectionExample? example;
  var exampleIndent = 0;
  List<String?>? columns;
  String? pendingHeader;
  var inTable = false;

  /// Whether [word], which has no meaning, is to be read as a word.
  bool takes(SectionWord word) {
    final asked = _wordToFillOf(
      _sectionWordYaml(word, targetLanguage: language),
      _LessonKeys(),
      LanguageSupport.of(language),
      isKanji: _isKanjiSection([word.section], LanguageSupport.of(language)),
    );
    // A kanji with its readings, which is imported without a meaning.
    if (asked == null) return true;
    if (takeBare?.call(asked) ?? false) return true;
    withoutMeaning.add(asked);
    return false;
  }

  void addRow(String line, List<String?>? roles) {
    final row = _tableRow(line, roles, current, language);
    if (row == null) {
      unread.add(line);
      keep(line);
    } else if (row.meaning.isEmpty && !takes(row)) {
      keep(line);
    } else {
      words.add(row);
    }
  }

  for (final raw in section.split(RegExp(r'\r?\n'))) {
    final line = raw.trim();
    if (!line.startsWith('|')) {
      if (pendingHeader != null) addRow(pendingHeader, null);
      pendingHeader = null;
      inTable = false;
      columns = null;
    }
    if (line.isEmpty) {
      if (entry == null && heading == null && kept.isNotEmpty) {
        if (kept.last.isNotEmpty) kept.add('');
      }
      continue;
    }
    final indent = _indentOf(raw);

    final headingMatch = RegExp(r'^#{3,6}\s+(.+)$').firstMatch(line);
    if (headingMatch != null) {
      entry = null;
      final name = _sectionSlug(headingMatch[1]!);
      if (name.isNotEmpty) current = name;
      heading = line;
      continue;
    }

    if (line.startsWith('|')) {
      entry = null;
      if (!inTable) {
        inTable = true;
        pendingHeader = line;
        continue;
      }
      final isRule = _tableCells(line)
          .every((cell) => RegExp(r'^:?-{3,}:?$').hasMatch(cell));
      if (pendingHeader != null) {
        if (isRule) {
          columns = _tableRoles(_tableCells(pendingHeader), language);
        } else {
          addRow(pendingHeader, null);
        }
        pendingHeader = null;
        if (isRule) continue;
      }
      if (!isRule) addRow(line, columns);
      continue;
    }

    final item = _listItem.firstMatch(line);
    final text = item?[1] ?? line;
    if (entry != null &&
        indent > entryIndent &&
        !(item != null && _isOwnWord(entry, item[1]!, current, language))) {
      if (skipped) {
        keep(raw.trimRight());
        continue;
      }
      if (example != null && indent > exampleIndent) {
        final note = _labelled(_noteLabel, text);
        if (note == null && example.translation.isEmpty) {
          example = _withTranslation(example, _plainSectionText(text));
          entry.examples[entry.examples.length - 1] = example;
        } else {
          example.notes.add(note ?? text);
        }
        continue;
      }
      example = _nestedLine(entry, text, language);
      exampleIndent = indent;
      continue;
    }
    entry = null;
    example = null;
    skipped = false;
    final parsed = item == null
        ? null
        : _entryLine(item[1]!, current, language) ??
              _bareWord(item[1]!, current, language);
    if (parsed != null) {
      entry = parsed;
      entryIndent = indent;
      skipped = parsed.meaning.isEmpty && !takes(parsed);
      if (skipped) {
        keep(raw.trimRight());
      } else {
        words.add(parsed);
      }
      continue;
    }
    if (item != null) unread.add(line);
    keep(raw.trimRight());
  }
  if (pendingHeader != null) addRow(pendingHeader, null);
  return VocabularySectionReading(
    words: words,
    unread: unread,
    withoutMeaning: withoutMeaning,
    notes: kept.join('\n').trim(),
  );
}

final _listItem = RegExp(r'^(?:[-*+]|\d+[.)])\s+(.+)$');

final _latin = RegExp(r'\p{Script=Latin}', unicode: true);

final _noteLabel = RegExp(
  r'^(?:notes?|usage|注意?|备注|備註|说明|說明|참고|메모|メモ|注釈)\s*[:：]\s*',
  caseSensitive: false,
);

final _exampleLabel = RegExp(
  r'^(?:examples?\s*[:：]|e\.g\.,?|ex\.|例句?\s*[:：]?|예문\s*[:：]?|예\s*[:：])\s*',
  caseSensitive: false,
);

/// Separates a word from its meaning in a list item.
/// A dash `—` or `–` needs no spaces around it (`学生（がくせい）—
/// student`); a hyphen or `=` does.
final _wordSeparator = RegExp(r'\s*[—–]+\s*|\s+[=-]+\s+|\s*：\s*|\s*:\s+|\t+');

/// Separates a sentence from its translation: not `:`, which sentences
/// have.
final _sentenceSeparator = RegExp(r'\s+[—–=-]+\s+|\t+');

/// A bracketed group at the end of a text: `(…)`, `（…）`, `[…]`, `【…】`.
final _trailingGroup = RegExp(
  r'\s*(?:\(([^()]*)\)|（([^（）]*)）|\[([^\[\]]*)\]|【([^【】]*)】)\s*$',
);

/// The first match of [pattern] in [text] that is not inside brackets,
/// so `老师（繁：老師）：teacher` splits at its last `：`.
RegExpMatch? _outsideBrackets(RegExp pattern, String text) {
  for (final match in pattern.allMatches(text)) {
    var depth = 0;
    for (final char in text.substring(0, match.start).split('')) {
      if ('(（[【'.contains(char)) depth++;
      if (')）]】'.contains(char) && depth > 0) depth--;
    }
    if (depth == 0) return match;
  }
  return null;
}

int _indentOf(String raw) {
  var width = 0;
  for (final char in raw.split('')) {
    if (char == ' ') {
      width++;
    } else if (char == '\t') {
      width += 4;
    } else {
      break;
    }
  }
  return width;
}

String _sectionSlug(String name) =>
    _plainSectionText(name)
        .toLowerCase()
        .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');

/// [text] after a [label], or null when it does not start with one.
String? _labelled(RegExp label, String text) {
  final match = label.firstMatch(text);
  if (match == null) return null;
  final rest = text.substring(match.end).trim();
  return rest.isEmpty ? null : rest;
}

/// A word's list item, `WORD (forms…) — MEANING`, or null if it is not one.
SectionWord? _entryLine(String text, String section, String language) {
  final separator = _outsideBrackets(_wordSeparator, text);
  if (separator == null) return null;
  final head = _wordAndForms(
    text.substring(0, separator.start),
    language,
    section,
  );
  final meaning = _plainSectionText(text.substring(separator.end));
  if (head.word.isEmpty || meaning.isEmpty) return null;
  return SectionWord(
    section: section,
    word: head.word,
    meaning: meaning,
    reading: head.reading,
    forms: head.forms,
    notes: head.notes,
  );
}

/// A list item with a word alone, `WORD (forms…)`, whose meaning is left to a
/// dictionary. Null for prose: a sentence, or text that isn't in the script
/// of [language] when it has one of its own.
SectionWord? _bareWord(String text, String section, String language) {
  final head = _wordAndForms(
    text.replaceFirst(RegExp(r'(?:\s*[—–：]|\s+[=-]|\s*:)+\s*$'), ''),
    language,
    section,
  );
  if (head.word.isEmpty ||
      RegExp(r'[。！？!?]|\.$').hasMatch(head.word) ||
      !_inScriptOf(language, head.word)) {
    return null;
  }
  return SectionWord(
    section: section,
    word: head.word,
    meaning: '',
    reading: head.reading,
    forms: head.forms,
    notes: head.notes,
  );
}

/// Whether [text] has the script of [language], or that language has none
/// that tells it apart.
bool _inScriptOf(String language, String text) =>
    LanguageSupport.of(language).detectedAs.isEmpty ||
    LanguageSupport.detect([text]) != null;

/// Whether [text], a list item under the bare word [entry], is a word of its
/// own, as in a list grouped under *Food*, rather than a note or an example
/// of it.
bool _isOwnWord(
  SectionWord entry,
  String text,
  String section,
  String language,
) {
  if (entry.meaning.isNotEmpty ||
      _labelled(_noteLabel, text) != null ||
      _labelled(_exampleLabel, text) != null ||
      _exampleText(text, entry, language) != null) {
    return false;
  }
  final own = _entryLine(text, section, language);
  return own != null && _inScriptOf(language, own.word);
}

/// A word and the bracketed groups after it, sorted into its reading,
/// other written forms and notes.
({String word, String reading, Map<String, String> forms, List<String> notes})
_wordAndForms(String text, String language, String section) {
  var word = _plainSectionText(text);
  final groups = <String>[];
  for (
    var match = _trailingGroup.firstMatch(word);
    match != null && match.start > 0;
    match = _trailingGroup.firstMatch(word)
  ) {
    groups.insert(
      0,
      (match[1] ?? match[2] ?? match[3] ?? match[4] ?? '').trim(),
    );
    word = word.substring(0, match.start).trim();
  }
  var reading = '';
  final forms = <String, String>{};
  final notes = <String>[];
  for (final group in groups.where((group) => group.isNotEmpty)) {
    final form = _classifyForm(group, word, language);
    if (form == null) {
      notes.add(group);
    } else if (form.key == 'reading') {
      if (reading.isEmpty) {
        reading = form.value;
      } else if (_isKanjiSection([section], LanguageSupport.of(language))) {
        // Its on'yomi in one bracket and its kun'yomi in another.
        reading += '${VocabItem.variantsSeparator}${form.value}';
      }
    } else if (form.value != word) {
      forms.putIfAbsent(form.key, () => form.value);
    }
  }
  return (word: word, reading: reading, forms: forms, notes: notes);
}

/// What a bracketed [group] after [word] is: `reading`, `simplified`,
/// `traditional`, `hanja`, `kanji` or `variants`, with its text. Null for
/// anything else, which becomes a note.
MapEntry<String, String>? _classifyForm(
  String group,
  String word,
  String language,
) {
  final support = LanguageSupport.of(language);
  final labelled = RegExp(
    r'^(pinyin|拼音|jyutping|粵拼|粤拼|reading|読み|读音|讀音|'
    r'trad(?:itional)?\.?|繁(?:體|体)?(?:字)?|'
    r'simp(?:lified)?\.?|简(?:体)?(?:字)?|簡(?:體)?(?:字)?|'
    r'hanja|漢字|한자|kanji)\s*[:：]?\s*(.+)$',
    caseSensitive: false,
  ).firstMatch(group);
  // Other spellings need their colon: `(also: colour)`, while
  // `(also used for …)` is a note.
  final variant = RegExp(
    r'^(?:variants?|also(?: written)?)\s*[:：]\s*(.+)$',
    caseSensitive: false,
  ).firstMatch(group);
  if (variant != null) return MapEntry('variants', variant[1]!.trim());
  if (labelled != null) {
    final label = labelled[1]!.toLowerCase();
    final value = labelled[2]!.trim();
    if (RegExp(r'^(pinyin|拼音|jyutping|粵拼|粤拼|reading|読み|读音|讀音)$')
        .hasMatch(label)) {
      return MapEntry('reading', value);
    }
    if (label.startsWith('trad') || label.startsWith('繁')) {
      return MapEntry('traditional', value);
    }
    if (label.startsWith('simp') ||
        label.startsWith('简') ||
        label.startsWith('簡')) {
      return MapEntry('simplified', value);
    }
    if (label == 'kanji') return MapEntry('kanji', value);
    if (label == '漢字') {
      return MapEntry(support.hanCharactersForm ?? 'hanja', value);
    }
    return MapEntry('hanja', value);
  }
  return support.classifyBracket(group, word, language);
}

/// Adds a line nested under [entry] to it, as a note or an example; the
/// example, when it is one, for lines nested under it in turn.
SectionExample? _nestedLine(SectionWord entry, String text, String language) {
  final note = _labelled(_noteLabel, text);
  if (note != null) {
    entry.notes.add(note);
    return null;
  }
  // An example is labelled, marks the word in `**`, or has the word and
  // a translation. Any other line is a note.
  final labelled = _labelled(_exampleLabel, text);
  final example = _exampleText(labelled ?? text, entry, language);
  if (example != null &&
      (labelled != null ||
          text.contains('**') ||
          example.translation.isNotEmpty)) {
    entry.examples.add(example);
    return example;
  }
  entry.notes.add(labelled == null ? text : 'Example: $labelled');
  return null;
}

/// An example, `SENTENCE — TRANSLATION` or `SENTENCE (TRANSLATION)`, with
/// [entry]'s word marked in `**`. Null when the word cannot be found in
/// the sentence to mark it.
SectionExample? _exampleText(String text, SectionWord entry, String language) {
  var sentence = text.trim();
  var translation = '';
  final separator = _outsideBrackets(_sentenceSeparator, sentence);
  if (separator != null) {
    translation = sentence.substring(separator.end).trim();
    sentence = sentence.substring(0, separator.start).trim();
  } else {
    final group = _trailingGroup.firstMatch(sentence);
    final inner = group == null
        ? null
        : (group[1] ?? group[2] ?? group[3] ?? group[4])?.trim();
    final before = group == null ? '' : sentence.substring(0, group.start);
    // A translation in brackets: Latin text after a sentence that is not.
    if (inner != null &&
        inner.isNotEmpty &&
        _latin.hasMatch(inner) &&
        !_latin.hasMatch(before.replaceAll(RegExp(r'\*\*'), ''))) {
      translation = inner;
      sentence = before.trim();
    }
  }
  final emphasized = sentence.contains('**')
      ? sentence
      : _emphasizeWord(
          sentence,
          entry.word,
          alternatives: entry.forms.values.expand(VocabItem.variantsOf),
          language: language,
        );
  if (emphasized == null || emphasized.trim().isEmpty) return null;
  return SectionExample(
    sentence: emphasized.replaceAll('`', '').trim(),
    translation: translation.replaceAll('`', '').trim(),
  );
}

SectionExample _withTranslation(SectionExample example, String translation) =>
    SectionExample(
      sentence: example.sentence,
      translation: translation,
      notes: example.notes,
    );

String? _emphasizeWord(
  String sentence,
  String word, {
  Iterable<String> alternatives = const [],
  String language = '',
}) {
  if (sentence.contains('**')) return sentence;
  final support = LanguageSupport.of(language);
  final forms = <String>[
    word,
    ...alternatives,
  ].map((candidate) => candidate.trim()).where((c) => c.isNotEmpty).toList();
  final candidates = [...forms, ...support.wordStems(word)];
  String mark(int at, int end) =>
      '${sentence.substring(0, at)}**${sentence.substring(at, end)}**'
      '${sentence.substring(end)}';
  for (final candidate in candidates) {
    final place = WordPlaces.wholeIn(sentence, candidate).firstOrNull;
    if (place != null) return mark(place.start, place.end);
  }
  // Conjugated: 食べました for 食べる, or for its kana reading たべる.
  for (final form in forms) {
    final match = support
        .inflectedForms(form)
        ?.allMatches(sentence)
        .where((match) => match.end > match.start)
        .firstOrNull;
    if (match != null) return mark(match.start, match.end);
  }
  // The start of a longer word: `cat` in `cats`.
  for (final form in forms) {
    final place = WordPlaces.startsOf(sentence, form).firstOrNull;
    if (place != null) return mark(place.start, place.end);
  }
  return null;
}

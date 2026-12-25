part of '../yaml_parser_service.dart';

// Reading a `## Vocabulary` section written as a table.

List<String> _tableCells(String line) {
  final cells = line.split('|').map((cell) => cell.trim()).toList();
  return cells.sublist(
    1,
    line.length > 1 && line.endsWith('|') ? cells.length - 1 : null,
  );
}

/// What each column of a table with these [headers] holds: `word`,
/// `reading`, `simplified`, `traditional`, `hanja`, `meaning`, `example`,
/// `exampleTranslation`, `notes` or `pos`. A column it does not know is
/// null, and its cells become notes headed by its name.
List<String?> _tableRoles(List<String> headers, String language) {
  final base = LanguageSupport.codeOf(language);
  final hanCharacters = LanguageSupport.of(language).hanCharactersForm;
  String? role(String header) {
    final h = _plainSectionText(header).toLowerCase().trim();
    bool any(List<String> names) => names.any(h.contains);
    final aboutExample = any(['example', 'sentence', '例', '예문']);
    if (aboutExample &&
        any(['translation', 'english', 'meaning', '翻译', '翻譯', '意思'])) {
      return 'exampleTranslation';
    }
    if (aboutExample) return 'example';
    // Before the reading, whose names are in theirs (音読み).
    if (['on', 'on readings'].contains(h) ||
        any(["on'yomi", 'onyomi', '音読み'])) {
      return VocabSource.onyomiField;
    }
    if (['kun', 'kun readings'].contains(h) ||
        any(["kun'yomi", 'kunyomi', '訓読み'])) {
      return VocabSource.kunyomiField;
    }
    if (any([
      'pinyin',
      '拼音',
      'jyutping',
      '粵拼',
      '粤拼',
      'reading',
      'kana',
      '読み',
      '读音',
      '讀音',
    ])) {
      return 'reading';
    }
    if (any(['traditional', '繁'])) return 'traditional';
    if (any(['simplified', '简', '簡'])) return 'simplified';
    if (any(['hanja', '한자'])) return 'hanja';
    if (any(['kanji'])) return 'kanji';
    if (h == '漢字' && hanCharacters != null) return hanCharacters;
    if (any(['variant', 'also written'])) return 'variants';
    if (h == 'pos' || any(['part of speech', '词性', '詞性', '품사'])) {
      return 'pos';
    }
    if (any(['note', 'usage', '注', '备注', '備註', '참고'])) return 'notes';
    if (any([
      'meaning',
      'translation',
      'english',
      'definition',
      '意思',
      '意味',
      '뜻',
      '의미',
    ])) {
      return 'meaning';
    }
    if (any([
          'word',
          'term',
          'vocab',
          'korean',
          'chinese',
          'japanese',
          'hanzi',
          '汉字',
          '漢字',
          '词',
          '詞',
          '단어',
          '単語',
        ]) ||
        h == base) {
      return 'word';
    }
    return null;
  }

  final roles = headers.map(role).toList();
  // A list of kanji, not of words with their kanji.
  if (!roles.contains('word') && roles.firstOrNull == 'kanji') {
    roles[0] = 'word';
  }
  // The first columns are the word and its meaning unless named otherwise.
  if (!roles.contains('word') && roles.isNotEmpty && roles[0] == null) {
    roles[0] = 'word';
  }
  if (!roles.contains('meaning')) {
    final free = roles.indexWhere((r) => r == null);
    if (free != -1) roles[free] = 'meaning';
  }
  return [
    for (var i = 0; i < roles.length; i++)
      roles[i] ?? 'note:${_plainSectionText(headers[i])}',
  ];
}

/// A word from a table row, with columns as [roles] says, or the word and
/// its meaning in the first two columns without them. Its meaning is empty
/// when the row has none. Null if the row has no word.
SectionWord? _tableRow(
  String line,
  List<String?>? roles,
  String section,
  String language,
) {
  final cells = _tableCells(line);
  roles ??= ['word', 'meaning', for (var i = 2; i < cells.length; i++) null];
  final values = <String, String>{};
  final notes = <String>[];
  for (var i = 0; i < cells.length && i < roles.length; i++) {
    final role = roles[i];
    final value = cells[i].replaceAll(RegExp(r'<br\s*/?>'), '\n').trim();
    if (value.isEmpty || value == '-' || role == null) continue;
    if (role.startsWith('note:')) {
      final name = role.substring(5);
      notes.add(name.isEmpty ? value : '$name: $value');
    } else if (role == 'notes') {
      notes.add(value);
    } else {
      values.putIfAbsent(role, () => value);
    }
  }
  final head = _wordAndForms(values['word'] ?? '', language, section);
  final meaning = _plainSectionText(values['meaning'] ?? '');
  if (head.word.isEmpty ||
      (meaning.isEmpty && !_inScriptOf(language, head.word))) {
    return null;
  }
  final forms = {
    ...head.forms,
    for (final key in YamlParserService.sectionFormKeys)
      if (values[key] case final value? when value != head.word)
        key: _plainSectionText(value),
  };
  final word = SectionWord(
    section: values['pos'] == null || _sectionSlug(values['pos']!).isEmpty
        ? section
        : _sectionSlug(values['pos']!),
    word: head.word,
    meaning: meaning,
    reading: values['reading'] == null
        ? head.reading
        : _plainSectionText(values['reading']!),
    forms: forms,
    notes: [...head.notes, ...notes],
  );
  if (values['example'] case final text?) {
    final example = _exampleText(
      values['exampleTranslation'] == null
          ? text
          : '$text\t${values['exampleTranslation']}',
      word,
      language,
    );
    if (example == null) {
      word.notes.add('Example: $text');
    } else {
      word.examples.add(example);
    }
  }
  return word;
}

/// [text] without Markdown emphasis and code marks.
String _plainSectionText(String text) => text
    .replaceAll(RegExp(r'\*\*|__|`'), '')
    .replaceAll(RegExp(r'^[*_]+|[*_]+$'), '')
    .trim();

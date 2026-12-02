part of '../yaml_parser_service.dart';

// Leaving out suggested vocabulary the learner already has.

String _vocabularyKey(String word) =>
    word.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

/// Hanja (CJK ideographs).
final _hanja = RegExp(r'[\u3400-\u4DBF\u4E00-\u9FFF\uF900-\uFAFF]');

/// What tells [word], a word of the language [support] is for, apart from
/// words written alike.
///
/// In a language whose words are written as they are read
/// ([LanguageSupport.targetWordIsReading]), such as Korean, whose Hangul is
/// how a word is read and its Hanja how it is written: the `hangul` field
/// ([KnownVocabulary.reading]) is always its reading; the `ko` field
/// ([KnownVocabulary.word]) is its reading too unless it has Hanja in it,
/// and then it is its form, as the `hanja` field is. It is compared under
/// its reading, or its form if it has none.
///
/// A word in any other language is written as its target word, which it
/// is compared under, and read as its `reading` or `pinyin`.
_WordIdentity _identity(KnownVocabulary word, LanguageSupport support) {
  final target = word.word.trim();
  if (!support.targetWordIsReading) {
    return (
      key: _vocabularyKey(target),
      form: target,
      reading: word.reading.trim(),
    );
  }
  final targetIsForm = _hanja.hasMatch(target);
  final form = word.hanja.trim().isNotEmpty
      ? word.hanja.trim()
      : targetIsForm
      ? target
      : '';
  final reading = word.reading.trim().isNotEmpty
      ? word.reading.trim()
      : targetIsForm
      ? ''
      : target;
  return (
    key: _vocabularyKey(reading.isNotEmpty ? reading : form),
    form: form,
    reading: reading,
  );
}

bool _meaningsOverlap(String a, String b) {
  final senses = _senses(a);
  final others = _senses(b);
  if (senses.isEmpty || others.isEmpty) return true;
  return senses.any(others.contains);
}

Set<String> _senses(String meaning) => {
  for (final part
      in meaning
          .toLowerCase()
          .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), ' ')
          .split(RegExp(r'[,;/]')))
    if (part
            .replaceAll(RegExp(r'[^\p{L}\p{N}\s]+', unicode: true), ' ')
            .trim()
            .replaceAll(RegExp(r'\s+'), ' ')
            .replaceFirst(RegExp(r'^(to )?(be )?((a|an|the) )?'), '')
        case final sense when sense.isNotEmpty)
      sense,
};

VocabularyYamlFilter _withoutKnownVocabulary(
  String yaml,
  Iterable<KnownVocabulary> known, {
  required String language,
}) {
  final support = LanguageSupport.of(language);
  final YamlNode root;
  try {
    root = loadYamlNode(yaml);
  } on YamlException {
    return VocabularyYamlFilter(
      yaml: yaml,
      keptEntries: const [],
      removed: const [],
    );
  }
  if (root is! YamlMap) {
    return VocabularyYamlFilter(
      yaml: yaml,
      keptEntries: const [],
      removed: const [],
    );
  }
  final vocabulary = root.nodes['vocabulary'];
  final sections = vocabulary is YamlMap ? vocabulary : root;

  final seen =
      <
        String,
        List<({KnownVocabulary word, _WordIdentity identity, bool inList})>
      >{};
  void remember(KnownVocabulary word, {required bool inList}) {
    final identity = _identity(word, support);
    if (identity.key.isEmpty) return;
    (seen[identity.key] ??= []).add((
      word: word,
      identity: identity,
      inList: inList,
    ));
  }

  for (final word in known) {
    remember(word, inList: false);
  }
  final kept = <KeptVocabularyEntry>[];
  final removed = <String>[];
  final possibleDuplicates = <PossibleDuplicate>[];
  final cuts = <(int, int)>[];

  // The start of the line [offset] is on.
  int lineStart(int offset) => yaml.lastIndexOf('\n', offset - 1) + 1;
  // Just after the end of the last line [node] has text on.
  int lineEndAfter(YamlNode node) {
    var end = node.span.end.offset;
    while (end > 0 && ' \t\r\n'.contains(yaml[end - 1])) {
      end--;
    }
    final newline = yaml.indexOf('\n', end);
    return newline == -1 ? yaml.length : newline + 1;
  }

  String? targetWord(YamlMap item) {
    for (final entry in item.entries) {
      final key = entry.key.toString().trim().toLowerCase();
      if (YamlParserService.knownLangKeys.contains(key)) {
        return entry.value?.toString() ?? '';
      }
    }
    return null;
  }

  String field(YamlMap item, List<String> keys) {
    for (final entry in item.entries) {
      final key = entry.key.toString().trim().toLowerCase();
      if (keys.contains(key)) return _formText(entry.value);
    }
    return '';
  }

  // Whether two forms, or two readings, do not tell words apart.
  // Alike when either is missing, or they have an alternative in common
  // (`shéi / shuí` and `shéi`).
  bool alike(String a, String b) {
    if (a.isEmpty || b.isEmpty) return true;
    Set<String> variants(String value) => {
      for (final variant in VocabItem.variantsOf(value))
        variant.replaceAll(RegExp(r'\s+'), '').toLowerCase(),
    };
    return variants(a).intersection(variants(b)).isNotEmpty;
  }

  void filterSection(YamlNode key, YamlNode value) {
    if (value is YamlMap) {
      for (final entry in value.nodes.entries) {
        filterSection(entry.key as YamlNode, entry.value);
      }
      return;
    }
    if (value is! YamlList) return;
    final block = value.style == CollectionStyle.BLOCK;
    final items = value.nodes;
    final gone = <int>[];
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      if (item is! YamlMap) continue;
      final word = targetWord(item)?.trim();
      if (word == null || word.isEmpty) continue;
      final entry = (
        word: word,
        meaning: field(item, YamlParserService.knownNativeKeys),
        hanja: field(item, YamlParserService.hanjaKeys),
        reading: field(item, YamlParserService.readingKeys),
      );
      // Words compared under the same key whose forms and readings do not
      // tell them apart.
      final identity = _identity(entry, support);
      final same = [
        for (final other in seen[identity.key] ?? const [])
          if (alike(identity.form, other.identity.form) &&
              alike(identity.reading, other.identity.reading))
            other,
      ];
      final duplicate = same.any(
        (other) => _meaningsOverlap(entry.meaning, other.word.meaning),
      );
      if (block && duplicate) {
        removed.add(word);
        gone.add(i);
        continue;
      }
      kept.add((word: word, section: key.value.toString().trim()));
      if (block && same.isNotEmpty) {
        // A word the learner has comes before one in the list.
        final other = same.firstWhere(
          (other) => !other.inList,
          orElse: () => same.first,
        );
        possibleDuplicates.add((
          word: word,
          meaning: entry.meaning,
          otherMeaning: other.word.meaning,
          inList: other.inList,
        ));
      }
      remember(entry, inList: true);
    }
    if (gone.isEmpty) return;
    if (gone.length == items.length) {
      // Nothing is left under this part of speech: its key goes too.
      cuts.add((lineStart(key.span.start.offset), lineEndAfter(value)));
      return;
    }
    for (final i in gone) {
      final start = lineStart(items[i].span.start.offset);
      final end = i + 1 < items.length
          ? lineStart(items[i + 1].span.start.offset)
          : lineEndAfter(items[i]);
      cuts.add((start, end));
    }
  }

  for (final entry in sections.nodes.entries) {
    filterSection(entry.key as YamlNode, entry.value);
  }

  var text = yaml;
  for (final (start, end) in cuts.reversed) {
    text = text.replaceRange(start, end, '');
  }
  return VocabularyYamlFilter(
    yaml: text,
    keptEntries: kept,
    removed: removed,
    possibleDuplicates: possibleDuplicates,
  );
}

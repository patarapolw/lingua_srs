/// What a dictionary says about a word, kept in the word's notes in a block of
/// its own.
library;

/// A part of a dictionary's text and what it says: `(DictionaryNote.ipa,
/// '/mɛ.zɔ̃/')`.
typedef DictionaryNotePart = (String label, String text);

/// A dictionary whose text notes keep in a fenced block, tagged with [tag] and
/// the word it is about:
///
/// ````markdown
/// ```wiktionary maison
/// tags: noun
/// grammar: maison f (plural maisons)
/// ipa: /mɛ.zɔ̃/
/// source: https://en.wiktionary.org/wiki/maison#French
/// license: CC BY-SA 4.0
/// ```
/// ````
///
/// The block has the dictionary's data as text to read, a part a line, and no
/// Markdown for looks. `NoteFormats` turns it into Markdown each time the notes
/// are shown ([format]), so what is shown of it, and how, can change without
/// importing the words again. Words imported are saved with their block, so
/// the labels have to stay readable: add new ones, don't rename these.
class DictionaryNote {
  /// What the block is tagged with.
  final String tag;

  /// The dictionary's name, shown as the source.
  final String name;

  const DictionaryNote(this.tag, this.name);

  static const tags = 'tags';

  /// The whole meaning, when the card's was cut short. With a number
  /// ([numbered]), another meaning of the word, which this card isn't about.
  static const meaning = 'meaning';

  /// The meaning explained, in the learner's language. Numbered like
  /// [meaning].
  static const definition = 'definition';

  /// The meaning explained in the word's own language.
  static const ownDefinition = 'own definition';

  /// The wider meaning this one is listed under.
  static const under = 'under';

  /// The word with its gender and forms, which `NounGender` reads.
  static const grammar = 'grammar';

  /// How the word sounds, as `WordSound` reads it.
  static const ipa = 'ipa';

  /// A sentence, followed by its [exampleReading] and [exampleMeaning].
  static const example = 'example';
  static const exampleReading = 'example reading';
  static const exampleMeaning = 'example meaning';
  static const measureWord = 'measure word';

  /// The address of the word's page.
  static const source = 'source';
  static const license = 'license';

  static const _labels = {
    tags, meaning, definition, ownDefinition, under, grammar, ipa, //
    example, exampleReading, exampleMeaning, measureWord, source, license,
  };

  /// [label] of the word's meaning number [number]: `meaning 2`.
  static String numbered(String label, int number) => '$label $number';

  static final _numbered = RegExp('^($meaning|$definition) (\\d+)\$');
  static final _spaces = RegExp(r'\s+');

  /// The block of [word], with [parts] in the order given. Those without text
  /// are left out.
  String write(String word, Iterable<DictionaryNotePart> parts) {
    // Every line starts with its label, so none can end the block.
    final lines = [
      for (final (label, text) in parts)
        if (text.trim().isNotEmpty)
          '$label: ${text.trim().replaceAll(_spaces, ' ')}',
    ];
    return [
      // A backtick can't be in the line that starts a block.
      '```$tag ${word.replaceAll('`', '')}'.trimRight(),
      // An empty line for none: a block without a line isn't one.
      if (lines.isEmpty) '' else ...lines,
      '```',
    ].join('\n');
  }

  /// The part [line] of a block has, or null for a line without a known
  /// label, such as one typed there.
  static DictionaryNotePart? readLine(String line) {
    final colon = line.indexOf(':');
    if (colon < 0) return null;
    final label = line.substring(0, colon).trim();
    return _labels.contains(label) || _numbered.hasMatch(label)
        ? (label, line.substring(colon + 1).trim())
        : null;
  }

  /// [text], what a block has between its fences, as Markdown to show: the
  /// source with its license and the tags, then a paragraph for each other
  /// part. A line without a known label is a paragraph as it is.
  String format(String text) {
    final credit = <String, String>{};
    final paragraphs = <String>[];
    // The example or numbered meaning the lines after it still add to.
    String? open;
    for (final line in text.split('\n')) {
      if (line.trim().isEmpty) continue;
      final part = readLine(line);
      if (part == null) {
        paragraphs.add(line.trim());
        open = null;
        continue;
      }
      final (label, value) = part;
      if (value.isEmpty) continue;
      final number = _numbered.firstMatch(label)?[2];
      switch (label) {
        case tags || source || license:
          credit[label] = value;
        // The reading says the sentence too: a Russian one with its stress.
        case exampleReading when open == example:
          paragraphs.last = value;
        case exampleMeaning when open == example:
          paragraphs.last += ' — $value';
        case _ when number != null && open == number:
          paragraphs.last += ': $value';
        default:
          paragraphs.add(switch (label) {
            under => 'Under: $value',
            ipa => 'IPA: $value',
            measureWord => 'Measure word: $value',
            _ when number != null => '$number. $value',
            _ => value,
          });
          open = number ?? label;
      }
    }
    final page = credit[source];
    final from = [
      page == null ? name : '[$name]($page)',
      ?credit[license],
    ].join(', ');
    return [
      [from, ?credit[tags]].join(': '),
      ...paragraphs,
    ].join('\n\n');
  }
}

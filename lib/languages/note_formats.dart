import '../services/dictionary/dictionary_note.dart';
import '../services/dictionary/wiktionary/wiktionary_lessons.dart';
import 'japanese/jmdict/jmdict_lessons.dart';
import 'korean/krdict/krdict_lessons.dart';
import 'pleco/pleco_flashcards.dart';

/// Notes kept in another app's own format, or with a dictionary's text
/// ([DictionaryNote]), shown formatted. A word's notes
/// can hold such text as written, in a fenced block tagged with the format
/// and its arguments:
///
/// ````markdown
/// ```pleco 学生 學生
/// noun student
/// ```
/// ````
///
/// The block is turned into Markdown each time the notes are shown
/// ([expand]), so a better way of showing it comes with the app, without
/// importing the words again. A block with any other tag stays a code
/// block.
abstract final class NoteFormats {
  /// The dictionaries whose text notes keep in a block.
  static const _dictionaries = [
    WiktionaryLessons.note,
    JmdictLessons.note,
    KrdictLessons.note,
  ];

  static final _dictionaryFormats = <String, _Format>{
    for (final dictionary in _dictionaries)
      dictionary.tag: (text, _) => dictionary.format(text),
  };

  /// The formats by tag.
  static final _formats = <String, _Format>{
    PlecoDefinition.noteFormat: PlecoDefinition.formatNote,
    ..._dictionaryFormats,
  };

  /// [markdown] with every block of a known format turned into Markdown.
  static String expand(String markdown) => _expand(markdown, _formats);

  /// [notes] to search in: a dictionary's block as it is shown, since its
  /// labels (`meaning`, `example`) are in the notes of every word made from
  /// one, and would find them all.
  static String searchable(String notes) => _expand(notes, _dictionaryFormats);

  /// [notes] without how a word sounds ([DictionaryNote.ipa]) in the blocks of
  /// dictionaries, for a card that doesn't show it. A line that says it
  /// outside a block is the learner's, and stays.
  static String withoutSound(String notes) => _expand(notes, _withoutSound);

  static final _withoutSound = <String, _Format>{
    for (final dictionary in _dictionaries)
      dictionary.tag: (text, args) {
        final lines = [
          for (final line in text.split('\n'))
            if (DictionaryNote.readLine(line)?.$1 != DictionaryNote.ipa) line,
        ];
        return [
          ['```${dictionary.tag}', ...args].join(' '),
          // An empty line for none: a block without a line isn't one.
          if (lines.isEmpty) '' else ...lines,
          '```',
        ].join('\n');
      },
  };

  static String _expand(String markdown, Map<String, _Format> formats) {
    if (!markdown.contains('```')) return markdown;
    return markdown.replaceAllMapped(_block, (match) {
      final words = match[1]!.trim().split(RegExp(r'\s+'));
      final format = formats[words.first];
      if (format == null) return match[0]!;
      return format(match[2]!, words.skip(1).toList());
    });
  }

  /// A fenced block: its tag and arguments, then its text.
  static final _block = RegExp(
    r'^```[ \t]*(\S[^\n`]*)\n([\s\S]*?)\n```[ \t]*$',
    multiLine: true,
  );
}

/// Turns a block's text and the words after its tag into Markdown.
typedef _Format = String Function(String text, List<String> args);

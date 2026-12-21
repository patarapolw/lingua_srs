import 'mandarin/pleco_flashcards.dart';

/// Notes kept in another app's own format, shown formatted. A word's notes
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
  /// The formats by tag: each turns the block's text and the words after
  /// its tag into Markdown.
  static const _formats = <String, String Function(String, List<String>)>{
    PlecoDefinition.noteFormat: PlecoDefinition.formatNote,
  };

  /// [markdown] with every block of a known format turned into Markdown.
  static String expand(String markdown) {
    if (!markdown.contains('```')) return markdown;
    return markdown.replaceAllMapped(_block, (match) {
      final words = match[1]!.trim().split(RegExp(r'\s+'));
      final format = _formats[words.first];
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

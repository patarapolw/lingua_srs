/// Markdown for an AI answer while it streams in.
library;

import 'package:material_ui/material_ui.dart';

import 'markdown_content.dart';

/// [content] shown as [MarkdownContent] blocks, one per paragraph, list or
/// code block ([blocks]). An answer that streams in only grows at its end,
/// so each new piece re-parses and lays out its last block alone, not the
/// whole answer: on a phone a long answer took 200 ms and more per piece
/// (#411). Once saved, the answer is shown whole by [MarkdownContent].
class StreamingMarkdown extends StatelessWidget {
  final String content;
  final bool selectable;

  const StreamingMarkdown({
    super.key,
    required this.content,
    this.selectable = false,
  });

  /// The space [MarkdownContent] puts between blocks.
  static const blockSpacing = 16.0;

  /// [content] split at blank lines into blocks that render alone as they
  /// do together: never inside a fenced code block or a `<details>` block,
  /// nor before an indented line, which may continue a list item.
  static List<String> blocks(String content) {
    final blocks = <String>[];
    final current = <String>[];
    var inFence = false;
    String? fence;
    var detailsDepth = 0;
    var blankLines = 0;

    void close() {
      if (current.isNotEmpty) blocks.add(current.join('\n'));
      current.clear();
    }

    for (final line in content.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty && !inFence && detailsDepth == 0) {
        if (current.isNotEmpty) blankLines++;
        continue;
      }
      if (blankLines > 0) {
        final indented = line.startsWith(' ') || line.startsWith('\t');
        if (indented) {
          current.addAll(List.filled(blankLines, ''));
        } else {
          close();
        }
        blankLines = 0;
      }
      current.add(line);

      final fenceMatch = RegExp(r'^\s*(```|~~~)').firstMatch(line);
      if (fenceMatch != null) {
        final marker = fenceMatch[1]!;
        if (!inFence) {
          inFence = true;
          fence = marker;
        } else if (marker == fence) {
          inFence = false;
          fence = null;
        }
      } else if (!inFence) {
        final lower = trimmed.toLowerCase();
        detailsDepth += RegExp(r'<details\b').allMatches(lower).length;
        detailsDepth -= RegExp(r'</details\s*>').allMatches(lower).length;
        if (detailsDepth < 0) detailsDepth = 0;
      }
    }
    close();
    return blocks;
  }

  @override
  Widget build(BuildContext context) {
    final parts = blocks(content);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < parts.length; i++) ...[
          if (i > 0) const SizedBox(height: blockSpacing),
          MarkdownContent(
            key: ValueKey(i),
            content: parts[i],
            selectable: selectable,
          ),
        ],
      ],
    );
  }
}

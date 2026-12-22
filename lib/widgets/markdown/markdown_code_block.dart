import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

import '../touch_scroll_over_text.dart';

/// Builds a selectable code block that a finger can scroll sideways (#583).
///
/// The renderer's own has the same scroll view, but its selectable text takes
/// the finger's drag in a browser, so the ends of long lines can't be read.
class MarkdownCodeBlockBuilder extends MarkdownElementBuilder {
  final MarkdownStyleSheet styleSheet;

  MarkdownCodeBlockBuilder({required this.styleSheet});

  @override
  Widget visitText(md.Text text, TextStyle? preferredStyle) =>
      MarkdownCodeBlock(
        code: text.text.replaceAll(RegExp(r'\n$'), ''),
        style: styleSheet.code,
        padding: styleSheet.codeblockPadding,
      );
}

/// The code of a block, on lines that don't wrap; the renderer draws the box
/// around it.
class MarkdownCodeBlock extends StatefulWidget {
  final String code;
  final TextStyle? style;
  final EdgeInsetsGeometry? padding;

  const MarkdownCodeBlock({
    super.key,
    required this.code,
    this.style,
    this.padding,
  });

  @override
  State<MarkdownCodeBlock> createState() => _MarkdownCodeBlockState();
}

class _MarkdownCodeBlockState extends State<MarkdownCodeBlock> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
    controller: _controller,
    child: SingleChildScrollView(
      controller: _controller,
      scrollDirection: Axis.horizontal,
      padding: widget.padding,
      child: TouchScrollOverText(
        axis: Axis.horizontal,
        child: SelectableText.rich(
          TextSpan(style: widget.style, text: widget.code),
          // As the renderer's own, so that every line is as high.
          strutStyle: StrutStyle(
            fontFamily: widget.style?.fontFamily,
            fontSize: widget.style?.fontSize,
            height: widget.style?.height,
            leading: 0,
            forceStrutHeight: true,
          ),
        ),
      ),
    ),
  );
}

/// Markdown renderer for notes and chat.
library;

import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../languages/note_formats.dart';
import '../audio/audio_button.dart';
import '../touch_scroll_over_text.dart';
import 'cached_markdown_image.dart';
import 'markdown_code_block.dart';
import 'markdown_details.dart';
import 'markdown_heading.dart';
import 'markdown_inline_html.dart';
import 'youtube_embed.dart';

class MarkdownContent extends StatelessWidget {
  final String content;
  final TextStyle? style;
  final bool selectable;

  /// Called first for every tapped link; return true if it was handled.
  final bool Function(String href)? onLink;

  /// The language `lingua-audio` text buttons speak in, such as the lesson's
  /// target language. A button's own `lang` (from `<TTS lang="...">`)
  /// overrides it, and a locale prefix on the text overrides both. When
  /// null, the language the script of the text shows is used (#296).
  final String? language;

  const MarkdownContent({
    super.key,
    required this.content,
    this.style,
    this.selectable = true,
    this.onLink,
    this.language,
  });

  /// Turns spoilers into `lingua-spoiler:` images that [SpoilerText] shows:
  /// the `<Spoiler>...</Spoiler>` component, and the older
  /// `<span class="spoiler">...</span>` form, which still works (#346).
  static String prepareSpoilers(String input) {
    String marker(Match match) {
      final text = (match[1] ?? '').replaceAll(RegExp(r'<[^>]*>'), '').trim();
      final spoilerUri = Uri(
        scheme: 'lingua-spoiler',
        queryParameters: {'text': text},
      );
      return '![spoiler](<$spoilerUri>)';
    }

    return input
        .replaceAllMapped(
          RegExp(r'<Spoiler\b[^>]*(?<!/)>([\s\S]*?)</Spoiler\s*>'),
          marker,
        )
        .replaceAllMapped(
          RegExp(
            r'''<span\b(?=[^>]*\bclass\s*=\s*["'][^"']*\bspoiler\b[^"']*["'])[^>]*>([\s\S]*?)</span\s*>''',
            caseSensitive: false,
          ),
          marker,
        );
  }

  static String prepareYouTube(String input) => input.replaceAllMapped(
    RegExp(
      r'<YouTube\b([^>]*?)/>|<YouTube\b([^>]*)>(?:[\s\S]*?</YouTube\s*>)?',
      caseSensitive: false,
    ),
    (match) {
      final embedUrl = YouTubeEmbed.embedUrlFromAttributes(
        match[1] ?? match[2] ?? '',
      );
      if (embedUrl == null) return '';
      final uri = Uri(
        scheme: 'lingua-youtube',
        queryParameters: {'url': embedUrl},
      );
      return '\n\n![YouTube](<$uri>)\n\n';
    },
  );

  /// Cleans up raw HTML <p> tags into markdown friendly newlines
  String _normalizeContent(String input) {
    // Notes kept in another app's format, such as a Pleco definition.
    String text = prepareYouTube(NoteFormats.expand(input));
    // Replace <p> with empty or single newline and </p> with double newlines
    text = text.replaceAll(RegExp(r'<p\s*>', caseSensitive: false), '');
    text = text.replaceAll(RegExp(r'</p\s*>', caseSensitive: false), '\n\n');
    // `<br>` is left for [HtmlBreakSyntax], which makes it a line break
    // wherever it is, a table cell included.
    text = text.replaceAll(
      RegExp(r'<hr\b[^>]*\/?>', caseSensitive: false),
      '\n\n---\n\n',
    );
    return _prepareHtmlDel(text).trim();
  }

  String _prepareHtmlDel(String input) {
    final code = <String>[];
    var prefix = 'LINGUA_MARKDOWN_CODE_';
    while (input.contains(prefix)) {
      prefix += 'X';
    }

    String protectCode(Match match) {
      code.add(match[0]!);
      return '$prefix${code.length - 1}';
    }

    var text = input.replaceAllMapped(
      RegExp(
        r'(^```[\s\S]*?^```[ \t]*$|^~~~[\s\S]*?^~~~[ \t]*$)',
        multiLine: true,
      ),
      protectCode,
    );
    text = text.replaceAllMapped(RegExp(r'(`+)[^\n]*?\1'), protectCode);
    // Spoilers in notes and chat as in lessons (#346), but not in code.
    text = prepareSpoilers(text);
    text = text.replaceAllMapped(
      RegExp(r'<del\b[^>]*>([\s\S]*?)</del\s*>', caseSensitive: false),
      (match) => '~~${match[1]}~~',
    );
    return text.replaceAllMapped(
      RegExp('$prefix(\\d+)'),
      (match) => code[int.parse(match[1]!)],
    );
  }

  /// The Markdown around `<details>` blocks, and each block as a summary
  /// that shows and hides its own Markdown.
  Widget _buildWithDetails(List<MarkdownDetailsPart> parts) {
    MarkdownContent markdown(String text) => MarkdownContent(
      content: text,
      style: style,
      selectable: selectable,
      onLink: onLink,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final part in parts)
          if (part.isDetails)
            MarkdownDetails(
              initiallyOpen: part.open,
              // Never selectable: selectable text takes the tap, so only the
              // arrow would open the block, which is hard to hit on a phone.
              summary: MarkdownContent(
                content: part.summary!,
                style: style,
                selectable: false,
                onLink: onLink,
              ),
              child: markdown(part.text),
            )
          else
            markdown(part.text),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final parts = MarkdownDetailsPart.split(content);
    if (parts != null) return _buildWithDetails(parts);

    final theme = Theme.of(context);
    final normalized = _normalizeContent(content);

    if (normalized.isEmpty) {
      return const SizedBox.shrink();
    }

    final bodyFontSize =
        style?.fontSize ?? theme.textTheme.bodyMedium!.fontSize!;
    TextStyle? headingStyle(TextStyle? base, double sizeEm) => base?.copyWith(
      fontSize: bodyFontSize * sizeEm,
      fontWeight: FontWeight.bold,
    );
    final h1 = headingStyle(theme.textTheme.headlineSmall, 2);
    final h2 = headingStyle(theme.textTheme.titleLarge, 1.5);
    final h3 = headingStyle(theme.textTheme.titleMedium, 1.17);
    final h4 = headingStyle(theme.textTheme.bodyLarge, 1);
    final h5 = headingStyle(theme.textTheme.bodyLarge, 0.83);
    final h6 = headingStyle(theme.textTheme.bodyLarge, 0.67);
    const blockSpacing = 16.0;
    EdgeInsets headingPadding(TextStyle? heading, double marginEm) {
      final margin = (heading?.fontSize ?? bodyFontSize) * marginEm;
      final extraBottomMargin = margin > blockSpacing
          ? margin - blockSpacing
          : 0.0;
      return EdgeInsets.only(top: margin, bottom: extraBottomMargin);
    }

    final mdStyle = MarkdownStyleSheet(
      p: style ?? theme.textTheme.bodyMedium?.copyWith(height: 1.5),
      h1: h1,
      h2: h2,
      h3: h3,
      h4: h4,
      h5: h5,
      h6: h6,
      h1Align: WrapAlignment.start,
      h2Align: WrapAlignment.start,
      h3Align: WrapAlignment.start,
      h4Align: WrapAlignment.start,
      h5Align: WrapAlignment.start,
      h6Align: WrapAlignment.start,
      h1Padding: headingPadding(h1, 0.67),
      h2Padding: headingPadding(h2, 0.83),
      h3Padding: headingPadding(h3, 1),
      h4Padding: headingPadding(h4, 1.33),
      h5Padding: headingPadding(h5, 1.67),
      h6Padding: headingPadding(h6, 2.33),
      blockSpacing: blockSpacing,
      // The rest is what MarkdownStyleSheet.fromTheme gives, which takes the
      // ThemeData of the deprecated flutter/material.dart, not the app's.
      a: const TextStyle(color: Colors.blue),
      pPadding: EdgeInsets.zero,
      blockquote: theme.textTheme.bodyMedium,
      img: theme.textTheme.bodyMedium,
      checkbox: theme.textTheme.bodyMedium?.copyWith(color: theme.primaryColor),
      listIndent: 24.0,
      listBullet: theme.textTheme.bodyMedium,
      listBulletPadding: const EdgeInsets.only(right: 4),
      tableHead: const TextStyle(fontWeight: FontWeight.w600),
      tableBody: theme.textTheme.bodyMedium,
      tableHeadAlign: TextAlign.center,
      tablePadding: const EdgeInsets.only(bottom: 4.0),
      tableBorder: TableBorder.all(color: theme.dividerColor),
      tableColumnWidth: const FlexColumnWidth(),
      tableCellsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      tableCellsDecoration: const BoxDecoration(),
      blockquotePadding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 4,
      ),
      blockquoteDecoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(3),
        border: Border(
          left: BorderSide(color: theme.colorScheme.primary, width: 3),
        ),
      ),
      codeblockPadding: const EdgeInsets.all(8.0),
      codeblockDecoration: BoxDecoration(
        color: theme.cardTheme.color ?? theme.cardColor,
        borderRadius: BorderRadius.circular(2.0),
      ),
      // Inline styles merge into the block's style. Leave out the font size
      // and line height so bold or italic text in a heading or table keeps
      // that block's size.
      strong: TextStyle(
        fontWeight: FontWeight.bold,
        color: theme.colorScheme.primary,
      ),
      em: const TextStyle(fontStyle: FontStyle.italic),
      del: const TextStyle(decoration: TextDecoration.lineThrough),
      // The renderer merges this sheet over one from the light theme of
      // flutter/material.dart, whose code style does not inherit: code
      // would keep its near-black color in dark mode, and lose the locale
      // and fallback fonts that draw Han characters in the language's
      // shapes, such as Hanja in Korean (#474).
      code: TextStyle(
        color: theme.colorScheme.onSurface,
        locale: (style ?? theme.textTheme.bodyMedium)?.locale,
        fontFamilyFallback:
            (style ?? theme.textTheme.bodyMedium)?.fontFamilyFallback,
        backgroundColor: theme.colorScheme.surfaceContainerHighest,
        fontFamily: 'monospace',
        fontSize: (style?.fontSize ?? 14) * 0.9,
      ),
      horizontalRuleDecoration: BoxDecoration(
        border: Border(top: BorderSide(width: 1, color: theme.dividerColor)),
      ),
    );
    // For headings, which are built from this sheet. Body text gets these
    // styles from [InlineHtmlBuilder]: the renderer copies the sheet and
    // drops styles it does not know.
    mdStyle.styles.addAll(inlineHtmlStyles(theme));

    Future<void> openLink(String href) async {
      if (onLink?.call(href) ?? false) return;
      final uri = Uri.tryParse(href);
      if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
        return;
      }
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }

    Widget buildImage(Uri uri, String? title, String? alt) {
      if (uri.scheme == 'lingua-spoiler') {
        return SpoilerText(text: uri.queryParameters['text'] ?? '');
      }
      if (uri.scheme == 'lingua-youtube') {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: SizedBox(
            width: (MediaQuery.sizeOf(context).width - 48).clamp(200.0, 640.0),
            child: YouTubeEmbed(embedUrl: uri.queryParameters['url'] ?? ''),
          ),
        );
      }
      if (uri.scheme == 'lingua-audio') {
        final textToSpeak = uri.queryParameters['text'];
        return AudioButton(
          audioUrl: uri.queryParameters['src'],
          fallbackText: textToSpeak,
          language: uri.queryParameters['lang'] ?? language,
          compact: true,
        );
      }
      return CachedMarkdownImage(url: uri.toString());
    }

    MarkdownHeadingBuilder headingBuilder(EdgeInsets? padding) =>
        MarkdownHeadingBuilder(
          styleSheet: mdStyle,
          padding: padding ?? EdgeInsets.zero,
          selectable: selectable,
          onLink: openLink,
          imageBuilder: buildImage,
        );

    final body = MarkdownBody(
      data: normalized,
      selectable: selectable,
      // The renderer's own default is the toolbar of the deprecated
      // flutter/material.dart, which looks up localizations the app's
      // material_ui MaterialApp does not provide, and fails when text is
      // selected. This one is material_ui's.
      contextMenuBuilder: (context, editableTextState) =>
          AdaptiveTextSelectionToolbar.editableText(
            editableTextState: editableTextState,
          ),
      styleSheet: mdStyle,
      inlineSyntaxes: inlineHtmlSyntaxes(),
      builders: {
        ...InlineHtmlBuilder.all(theme),
        if (selectable) 'pre': MarkdownCodeBlockBuilder(styleSheet: mdStyle),
        'h1': headingBuilder(mdStyle.h1Padding),
        'h2': headingBuilder(mdStyle.h2Padding),
        'h3': headingBuilder(mdStyle.h3Padding),
        'h4': headingBuilder(mdStyle.h4Padding),
        'h5': headingBuilder(mdStyle.h5Padding),
        'h6': headingBuilder(mdStyle.h6Padding),
      },
      onTapLink: (text, href, title) async {
        if (href != null) await openLink(href);
      },
      imageBuilder: buildImage,
    );
    return selectable ? TouchScrollOverText(child: body) : body;
  }
}

/// Blurs arbitrary content (e.g. rendered Markdown) until tapped or hovered.
class SpoilerBlock extends StatefulWidget {
  final Widget child;

  const SpoilerBlock({super.key, required this.child});

  @override
  State<SpoilerBlock> createState() => _SpoilerBlockState();
}

class _SpoilerBlockState extends State<SpoilerBlock> {
  bool _hovered = false;
  bool _revealedByTap = false;

  bool get _revealed => _hovered || _revealedByTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: _revealed ? null : 'Spoiler. Tap to reveal.',
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _revealedByTap = !_revealedByTap),
          child: _revealed
              ? widget.child
              : ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                  child: widget.child,
                ),
        ),
      ),
    );
  }
}

class SpoilerText extends StatefulWidget {
  final String text;

  const SpoilerText({super.key, required this.text});

  @override
  State<SpoilerText> createState() => _SpoilerTextState();
}

class _SpoilerTextState extends State<SpoilerText> {
  bool _hovered = false;
  bool _revealedByTap = false;

  bool get _revealed => _hovered || _revealedByTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = TextSpan(
      style: theme.textTheme.bodyMedium,
      children: inlineMarkdownSpans(widget.text, theme),
    );
    return Semantics(
      label: _revealed ? content.toPlainText() : 'Spoiler. Tap to reveal.',
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _revealedByTap = !_revealedByTap),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 150),
            child: _revealed
                ? Text.rich(content, key: const ValueKey('revealed'))
                : ImageFiltered(
                    key: const ValueKey('blurred'),
                    imageFilter: ui.ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                    child: Text.rich(content),
                  ),
          ),
        ),
      ),
    );
  }
}

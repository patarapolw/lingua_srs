/// Per-card handwriting or typed answer area.
library;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Letters typed in the answer box turned into another script as they are
/// typed (romaji into kana), with a button in its title row to turn that
/// off and on.
class TypedConversion {
  const TypedConversion({
    required this.label,
    required this.name,
    required this.on,
    required this.onChanged,
    required this.convert,
    required this.finish,
  });

  /// The button's text (`あ`) and what it does, as its tooltip names it.
  final String label;
  final String name;

  /// Whether letters are turned as they are typed.
  final bool on;
  final ValueChanged<bool> onChanged;

  /// The field after an edit, its letters turned, those not decided yet
  /// left as typed.
  final TextEditingValue Function(TextEditingValue value) convert;

  /// The text with every letter turned, once the answer is given.
  final String Function(String text) finish;
}

class AnswerWorkspace extends StatefulWidget {
  final VoidCallback onSubmit;

  /// Opens with a one-line text field, for a card whose answer is short
  /// and typed, such as a reading (#470): Enter submits, as Ctrl+Enter does
  /// in the multi-line field.
  final bool typeFirst;

  /// [typeFirst]'s field takes focus at once. For a keyboard at hand
  /// (desktop and web); on a phone it would raise the keyboard over the card.
  final bool autofocus;

  /// The text typed, as [onTextChanged] last gave it: kept by the screen,
  /// so turning the card over keeps what was typed.
  final String initialText;

  final ValueChanged<String>? onTextChanged;

  /// Told whether the box is open, after the frame it is first built in and
  /// each time it is opened or hidden.
  final ValueChanged<bool>? onExpandedChanged;

  /// The hint in the typed field; `Type your answer…` when null.
  final String? hintText;

  /// What the text typed reads as, shown under the field while it is
  /// typed (pinyin's tone numbers as tone marks: `xue2` as `xué`), or null
  /// to show nothing.
  final String? Function(String text)? previewOf;

  /// Once the answer is checked: [result] under the field, in place of the
  /// preview (✓ Right or ✗ Wrong, and what was typed with its wrong parts
  /// marked), with the field outlined in [resultColor]. The title row
  /// stays as it is, so nothing above the field moves.
  final Widget? result;
  final Color? resultColor;

  /// Opens in typing mode, not drawing, wherever it is: for an answer that
  /// is typed, such as a reading, on the back of its card too.
  final bool typed;

  /// Letters typed turned into another script as they are typed, with a
  /// button to turn it off; null for none.
  final TypedConversion? conversion;

  /// Whether the keyboard may correct what is typed. Off for a reading,
  /// where it would turn romaji or pinyin into English words (`taberu`
  /// into "tablet"). Suggestions stay on: on Android, Flutter can only turn
  /// them off by asking for a password keyboard, which leaves Gboard with
  /// Latin letters alone (#570).
  final bool autocorrect;

  const AnswerWorkspace({
    super.key,
    required this.onSubmit,
    this.typeFirst = false,
    this.autofocus = false,
    this.initialText = '',
    this.onTextChanged,
    this.onExpandedChanged,
    this.hintText,
    this.previewOf,
    this.result,
    this.resultColor,
    this.typed = false,
    this.conversion,
    this.autocorrect = true,
  });

  @override
  State<AnswerWorkspace> createState() => _AnswerWorkspaceState();
}

enum _AnswerMode { draw, type }

class _AnswerStroke {
  final List<Offset> points;
  final Color color;
  final bool eraser;

  const _AnswerStroke({
    required this.points,
    required this.color,
    required this.eraser,
  });
}

class _AnswerWorkspaceState extends State<AnswerWorkspace>
    with WidgetsBindingObserver {
  // The open box, to scroll it into view in full.
  final _boxKey = GlobalKey();
  final _fieldKey = GlobalKey();
  final _fieldFocus = FocusNode();

  // How far the box reaches past its field on each side, plus a margin:
  // the field scrolls itself into view with this padding as it is typed
  // in and as the keyboard opens, so the whole box comes into view.
  EdgeInsets _scrollPadding = const EdgeInsets.all(20);

  /// Measures [_scrollPadding] from the box and the field as laid out.
  void _measureScrollPadding() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final box = _boxKey.currentContext?.findRenderObject() as RenderBox?;
      final field = _fieldKey.currentContext?.findRenderObject() as RenderBox?;
      if (!mounted || box == null || field == null) return;
      if (!box.attached || !field.attached) return;
      final top = field.localToGlobal(Offset.zero, ancestor: box).dy;
      final bottom = box.size.height - top - field.size.height;
      final padding = EdgeInsets.fromLTRB(20, top + 20, 20, bottom + 20);
      if ((padding.top - _scrollPadding.top).abs() > 0.5 ||
          (padding.bottom - _scrollPadding.bottom).abs() > 0.5) {
        setState(() => _scrollPadding = padding);
        // The box grew (a preview under the field) after the field last
        // scrolled itself into view.
        if (_fieldFocus.hasFocus) _showInFull();
      }
    });
  }

  static const _colors = {
    'Black': Colors.black,
    'Blue': Colors.blue,
    'Red': Colors.red,
    'Green': Colors.green,
  };

  late final _textController = TextEditingController(text: widget.initialText);
  final _canvasKey = GlobalKey();
  final List<_AnswerStroke> _strokes = [];
  // Typing on a computer, for a typed answer, or when something was typed
  // already (the back of a card, showing what was typed on its front).
  late _AnswerMode _mode =
      _isDesktop ||
          widget.typeFirst ||
          widget.typed ||
          widget.initialText.isNotEmpty
      ? _AnswerMode.type
      : _AnswerMode.draw;
  Color _color = Colors.black;
  bool _eraser = false;
  bool _drawing = false;
  late bool _expanded = widget.typeFirst || widget.initialText.isNotEmpty;

  bool get _isDesktop => switch (defaultTargetPlatform) {
    TargetPlatform.windows ||
    TargetPlatform.macOS ||
    TargetPlatform.linux => true,
    _ => false,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _fieldFocus.addListener(() {
      if (_fieldFocus.hasFocus) _showInFull();
    });
    if (widget.result != null) _showInFull();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onExpandedChanged?.call(_expanded);
    });
  }

  void _setExpanded(bool expanded) {
    setState(() => _expanded = expanded);
    widget.onExpandedChanged?.call(expanded);
  }

  @override
  void didUpdateWidget(AnswerWorkspace old) {
    super.didUpdateWidget(old);
    // The screen finished what was typed when it turned the card over.
    if (widget.initialText != old.initialText &&
        widget.initialText != _textController.text) {
      _textController.value = TextEditingValue(
        text: widget.initialText,
        selection: TextSelection.collapsed(offset: widget.initialText.length),
      );
    }
    if (widget.result != null && old.result == null) _showInFull();
  }

  /// The keyboard opening or closing: a focused field's box stays in view.
  @override
  void didChangeMetrics() {
    if (_fieldFocus.hasFocus) _showInFull();
  }

  /// Scrolls the whole box into view, its title down to the line under its
  /// field, once laid out: when its field takes focus (and the keyboard
  /// opens) and when it shows a checked answer, which must not be cut off
  /// at the screen's edge or under the keyboard. As it is typed in, the
  /// field keeps the box in view itself ([_scrollPadding]).
  void _showInFull() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      for (final policy in [
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ]) {
        final box = _boxKey.currentContext;
        if (!mounted || box == null || !box.mounted) return;
        await Scrollable.ensureVisible(
          box,
          alignmentPolicy: policy,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _fieldFocus.dispose();
    _textController.dispose();
    super.dispose();
  }

  Offset _normalize(Offset point, Size size) => Offset(
    (point.dx / size.width).clamp(0.0, 1.0).toDouble(),
    (point.dy / size.height).clamp(0.0, 1.0).toDouble(),
  );

  Size get _canvasSize {
    final renderBox =
        _canvasKey.currentContext!.findRenderObject() as RenderBox;
    return renderBox.size;
  }

  void _startStroke(DragStartDetails details, StateSetter setDialogState) {
    final size = _canvasSize;
    setDialogState(() {
      _drawing = true;
      _strokes.add(
        _AnswerStroke(
          points: [_normalize(details.localPosition, size)],
          color: _color,
          eraser: _eraser,
        ),
      );
    });
  }

  void _extendStroke(DragUpdateDetails details, StateSetter setDialogState) {
    if (!_drawing || _strokes.isEmpty) return;
    final size = _canvasSize;
    final last = _strokes.last;
    setDialogState(() {
      _strokes[_strokes.length - 1] = _AnswerStroke(
        points: [...last.points, _normalize(details.localPosition, size)],
        color: last.color,
        eraser: last.eraser,
      );
    });
  }

  void _endStroke() {
    _drawing = false;
  }

  KeyEventResult _handleTextKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        HardwareKeyboard.instance.isControlPressed &&
        (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
      widget.onSubmit();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    const title = 'Your answer';
    const shortTitle = 'Answer';

    if (!_expanded) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
          ),
          icon: const Icon(Icons.edit_note, size: 18),
          label: const Text(title),
          onPressed: () => _setExpanded(true),
        ),
      );
    }

    final theme = Theme.of(context);
    _measureScrollPadding();
    return Container(
      key: _boxKey,
      width: double.infinity,
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              // On one line, so the field below never moves: `Answer` where
              // `Your answer` doesn't fit beside the buttons (a phone with
              // the kana button), and smaller still before it wraps.
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final style = theme.textTheme.labelLarge;
                    final full = TextPainter(
                      text: TextSpan(text: title, style: style),
                      textDirection: Directionality.of(context),
                      textScaler: MediaQuery.textScalerOf(context),
                      maxLines: 1,
                    )..layout();
                    final fits = full.width <= constraints.maxWidth;
                    full.dispose();
                    return FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        fits ? title : shortTitle,
                        key: const ValueKey('answer-title'),
                        maxLines: 1,
                        style: style,
                      ),
                    );
                  },
                ),
              ),
              if (widget.conversion case final conversion?
                  when _mode == _AnswerMode.type)
                IconButton(
                  key: const ValueKey('answer-conversion'),
                  tooltip:
                      '${conversion.name}: ${conversion.on ? 'on' : 'off'}',
                  visualDensity: VisualDensity.compact,
                  isSelected: conversion.on,
                  icon: CustomPaint(
                    key: const ValueKey('answer-conversion-label'),
                    size: const Size.square(24),
                    painter: _LabelPainter(
                      label: conversion.label,
                      off: !conversion.on,
                      style: theme.textTheme.titleMedium!.copyWith(
                        fontSize: 21,
                        // Bold as the icons' strokes when on; off, it is
                        // regular, as a turned-off button needn't stand out.
                        fontWeight: conversion.on
                            ? FontWeight.w700
                            : FontWeight.w400,
                        height: 1,
                        leadingDistribution: TextLeadingDistribution.even,
                        color: conversion.on
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  onPressed: () {
                    final on = !conversion.on;
                    conversion.onChanged(on);
                    // Turned on, what is typed already is turned too.
                    if (on) _convert(conversion.convert);
                  },
                ),
              IconButton(
                tooltip: 'Draw',
                visualDensity: VisualDensity.compact,
                isSelected: _mode == _AnswerMode.draw,
                icon: const Icon(Icons.draw_outlined),
                onPressed: () {
                  setState(() => _mode = _AnswerMode.draw);
                  _openDrawing();
                },
              ),
              IconButton(
                tooltip: 'Type',
                visualDensity: VisualDensity.compact,
                isSelected: _mode == _AnswerMode.type,
                icon: const Icon(Icons.keyboard_outlined),
                onPressed: () => setState(() => _mode = _AnswerMode.type),
              ),
              IconButton(
                tooltip: 'Hide scratchpad',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.expand_less),
                onPressed: () => _setExpanded(false),
              ),
            ],
          ),
          if (_mode == _AnswerMode.type)
            Focus(
              onKeyEvent: _handleTextKey,
              key: _fieldKey,
              child: TextField(
                key: const ValueKey('answer-text'),
                focusNode: _fieldFocus,
                scrollPadding: _scrollPadding,
                controller: _textController,
                autocorrect: widget.autocorrect,
                autofocus: widget.typeFirst && widget.autofocus,
                minLines: 1,
                maxLines: widget.typeFirst ? 1 : 3,
                textInputAction: widget.typeFirst ? TextInputAction.done : null,
                inputFormatters: [
                  if (widget.conversion case final conversion?
                      when conversion.on)
                    TextInputFormatter.withFunction(
                      (old, value) => old.text == value.text
                          ? value
                          : conversion.convert(value),
                    ),
                ],
                onSubmitted: widget.typeFirst
                    ? (_) {
                        if (widget.conversion case final conversion?
                            when conversion.on) {
                          _convert((value) {
                            final text = conversion.finish(value.text);
                            return TextEditingValue(
                              text: text,
                              selection: TextSelection.collapsed(
                                offset: text.length,
                              ),
                            );
                          });
                        }
                        widget.onSubmit();
                      }
                    : null,
                decoration: InputDecoration(
                  hintText: widget.hintText ?? 'Type your answer…',
                  border: const OutlineInputBorder(),
                  enabledBorder: widget.resultColor == null
                      ? null
                      : OutlineInputBorder(
                          borderSide: BorderSide(
                            color: widget.resultColor!,
                            width: 2,
                          ),
                        ),
                  focusedBorder: widget.resultColor == null
                      ? null
                      : OutlineInputBorder(
                          borderSide: BorderSide(
                            color: widget.resultColor!,
                            width: 2,
                          ),
                        ),
                  suffixIcon: IconButton(
                    tooltip: 'Clear typed answer',
                    onPressed: _textController.text.isEmpty
                        ? null
                        : () {
                            _textController.clear();
                            widget.onTextChanged?.call('');
                            setState(() {});
                          },
                    icon: const Icon(Icons.clear),
                  ),
                ),
                onChanged: (text) {
                  widget.onTextChanged?.call(text);
                  setState(() {});
                },
              ),
            ),
          if (_mode == _AnswerMode.type && widget.result != null)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 4),
              child: widget.result,
            )
          else if (_mode == _AnswerMode.type)
            if (widget.previewOf?.call(_textController.text) case final shown?)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 4),
                child: Text(
                  shown,
                  key: const ValueKey('answer-preview'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          if (_mode != _AnswerMode.type)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.fullscreen, size: 18),
                label: Text(
                  _strokes.isEmpty ? 'Open drawing pad' : 'Continue drawing',
                ),
                onPressed: _openDrawing,
              ),
            ),
        ],
      ),
    );
  }

  /// Turns what is typed with [convert], and tells the screen.
  void _convert(TextEditingValue Function(TextEditingValue) convert) {
    final value = convert(_textController.value);
    if (value.text == _textController.text) return;
    _textController.value = value;
    widget.onTextChanged?.call(value.text);
    setState(() {});
  }

  Future<void> _openDrawing() =>
      showDialog<void>(
        context: context,
        barrierColor: Colors.transparent,
        builder: (context) => StatefulBuilder(
          builder: (context, setDialogState) =>
              _buildDrawingScratchpad(context, setDialogState),
        ),
      ).then((_) {
        if (mounted) setState(() {});
      });

  Widget _buildDrawingScratchpad(
    BuildContext context,
    StateSetter setDialogState,
  ) {
    final theme = Theme.of(context);
    return Dialog.fullscreen(
      backgroundColor: Colors.transparent,
      child: Scaffold(
        backgroundColor: theme.colorScheme.surface.withValues(alpha: 0.6),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              children: [
                Material(
                  elevation: 3,
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(24),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 2,
                      children: [
                        IconButton(
                          tooltip: 'Close scratchpad',
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        for (final entry in _colors.entries)
                          IconButton(
                            tooltip: '${entry.key} pen',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => setDialogState(() {
                              _color = entry.value;
                              _eraser = false;
                            }),
                            icon: Icon(
                              Icons.circle,
                              color: entry.value,
                              size: 20,
                            ),
                            style: IconButton.styleFrom(
                              side: _color == entry.value && !_eraser
                                  ? BorderSide(color: theme.colorScheme.primary)
                                  : BorderSide.none,
                            ),
                          ),
                        IconButton(
                          tooltip: _eraser ? 'Pen' : 'Eraser',
                          visualDensity: VisualDensity.compact,
                          onPressed: () =>
                              setDialogState(() => _eraser = !_eraser),
                          icon: Icon(
                            _eraser ? Icons.edit : Icons.auto_fix_normal,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Clear drawing',
                          visualDensity: VisualDensity.compact,
                          onPressed: _strokes.isEmpty
                              ? null
                              : () => setDialogState(_strokes.clear),
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    key: _canvasKey,
                    behavior: HitTestBehavior.opaque,
                    onTap: () {},
                    onPanStart: (details) =>
                        _startStroke(details, setDialogState),
                    onPanUpdate: (details) =>
                        _extendStroke(details, setDialogState),
                    onPanEnd: (_) => _endStroke(),
                    child: CustomPaint(
                      key: const ValueKey('answer-drawing-canvas'),
                      foregroundPainter: _AnswerPainter(
                        List.unmodifiable(_strokes),
                      ),
                      child: Center(
                        child: _strokes.isEmpty
                            ? DecoratedBox(
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.surface.withValues(
                                    alpha: 0.55,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  child: Text(
                                    'Write with your finger or pen',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ),
                              )
                            : null,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AnswerPainter extends CustomPainter {
  final List<_AnswerStroke> strokes;

  const _AnswerPainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.saveLayer(Offset.zero & size, Paint());
    for (final stroke in strokes) {
      final paint = Paint()
        ..color = stroke.color
        ..strokeWidth = stroke.eraser ? 20 : 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      if (stroke.eraser) paint.blendMode = BlendMode.clear;
      final points = stroke.points
          .map((point) => Offset(point.dx * size.width, point.dy * size.height))
          .toList();
      if (points.length == 1) {
        canvas.drawCircle(points.first, paint.strokeWidth / 2, paint);
      } else {
        final path = Path()..moveTo(points.first.dx, points.first.dy);
        for (final point in points.skip(1)) {
          path.lineTo(point.dx, point.dy);
        }
        canvas.drawPath(path, paint);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AnswerPainter oldDelegate) =>
      !identical(strokes, oldDelegate.strokes);
}

/// A button's text drawn as an icon is: in the icons' 24-pixel square and
/// centred as they are (kana sit low in their
/// line, so it is raised to the icons' middle), and when [off], slashed as
/// Material's "off" icons are, with a gap cut out beside the slash so it
/// stands apart from the strokes it crosses.
class _LabelPainter extends CustomPainter {
  const _LabelPainter({
    required this.label,
    required this.off,
    required this.style,
  });

  final String label;
  final bool off;
  final TextStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    final text = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    final bounds = Offset.zero & size;
    canvas.saveLayer(bounds, Paint());
    text.paint(
      canvas,
      Offset(
        (size.width - text.width) / 2,
        (size.height - text.height) / 2 - 1.5,
      ),
    );
    if (off) {
      final from = Offset(size.width * 0.12, size.height * 0.12);
      final to = Offset(size.width * 0.88, size.height * 0.88);
      // The gap, a little below the slash, cut out of the text.
      canvas.drawLine(
        from.translate(-1, 2),
        to.translate(-1, 2),
        Paint()
          ..blendMode = BlendMode.clear
          ..strokeWidth = 2.5,
      );
      canvas.drawLine(
        from,
        to,
        Paint()
          ..color = style.color!
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LabelPainter oldDelegate) =>
      label != oldDelegate.label ||
      off != oldDelegate.off ||
      style != oldDelegate.style;
}

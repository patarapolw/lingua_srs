import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/sentence.dart';

/// A sentence field whose `**` emphasis is toggled on the selected text, so
/// the markers never have to be typed at both ends.
///
/// While text is selected, the selection toolbar (on a computer, the
/// right-click menu) offers *Emphasize*, or *Remove emphasis*. On a computer,
/// Ctrl+B (⌘B on a Mac) does the same, and with nothing selected toggles the
/// word at the cursor. Nothing is added around the field: a button that
/// appeared under it grew the dialog, which moved the field and lost a
/// selection still being dragged (#369).
///
/// While [textEditable] is false the field is read-only: text can be selected
/// and its emphasis toggled, but the sentence itself cannot change.
class EmphasisField extends StatelessWidget {
  final TextEditingController controller;
  final InputDecoration decoration;
  final bool textEditable;
  final ValueChanged<String>? onChanged;
  final int? minLines;
  final int? maxLines;

  const EmphasisField({
    super.key,
    required this.controller,
    this.decoration = const InputDecoration(),
    this.textEditable = true,
    this.onChanged,
    this.minLines,
    this.maxLines = 1,
  });

  /// Whether this platform has a keyboard shortcut worth mentioning.
  static bool get hasShortcut => switch (defaultTargetPlatform) {
    TargetPlatform.macOS ||
    TargetPlatform.windows ||
    TargetPlatform.linux => true,
    _ => false,
  };

  /// The keyboard shortcut that toggles emphasis, as this platform writes it.
  static String get shortcutLabel =>
      defaultTargetPlatform == TargetPlatform.macOS ? '⌘B' : 'Ctrl+B';

  /// How to emphasize a part, for helper text: `Select a part and choose
  /// Emphasize`, with the shortcut on a computer.
  static String howTo(String part) =>
      'Select $part and choose Emphasize'
      '${hasShortcut ? ' (or press $shortcutLabel)' : ''}';

  /// [value] with the emphasis of its selection toggled, as
  /// [Sentence.toggleEmphasis] describes. A value with no selection, or no
  /// change, is returned as it is.
  static TextEditingValue toggle(TextEditingValue value) {
    final selection = value.selection;
    if (!selection.isValid) return value;
    final toggled = Sentence.toggleEmphasis(
      value.text,
      selection.start,
      selection.end,
    );
    if (toggled.text == value.text) return value;
    return TextEditingValue(
      text: toggled.text,
      selection: TextSelection(
        baseOffset: toggled.start,
        extentOffset: toggled.end,
      ),
    );
  }

  void _toggle() {
    final value = controller.value;
    final toggled = toggle(value);
    if (identical(toggled, value)) return;
    controller.value = toggled;
    onChanged?.call(toggled.text);
  }

  /// The platform's selection toolbar, with Emphasize (or Remove emphasis)
  /// first while text is selected.
  Widget _contextMenu(BuildContext context, EditableTextState state) {
    final selection = controller.selection;
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: state.contextMenuAnchors,
      buttonItems: [
        if (selection.isValid && !selection.isCollapsed)
          ContextMenuButtonItem(
            label:
                Sentence.isEmphasized(
                  controller.text,
                  selection.start,
                  selection.end,
                )
                ? 'Remove emphasis'
                : 'Emphasize',
            onPressed: () {
              state.hideToolbar();
              _toggle();
            },
          ),
        ...state.contextMenuButtonItems,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyB, control: true): _toggle,
        const SingleActivator(LogicalKeyboardKey.keyB, meta: true): _toggle,
      },
      child: TextField(
        controller: controller,
        readOnly: !textEditable,
        minLines: minLines,
        maxLines: maxLines,
        onChanged: onChanged,
        decoration: decoration,
        contextMenuBuilder: _contextMenu,
      ),
    );
  }
}

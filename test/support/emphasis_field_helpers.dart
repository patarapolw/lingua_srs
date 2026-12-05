/// Test helpers for `EmphasisField`, whose Emphasize button lives in the
/// selection toolbar.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Focuses [field] (a `TextField`), selects [start]–[end] of it as a long
/// press does, and opens the selection toolbar over it.
///
/// Setting the controller's selection directly would not build the selection
/// overlay, so the toolbar could not show.
Future<void> selectWithToolbar(
  WidgetTester tester,
  Finder field,
  int start,
  int end,
) async {
  await tester.tap(field);
  await tester.pump();
  final editable = tester.state<EditableTextState>(
    find.descendant(of: field, matching: find.byType(EditableText)),
  );
  editable.userUpdateTextEditingValue(
    editable.textEditingValue.copyWith(
      selection: TextSelection(baseOffset: start, extentOffset: end),
    ),
    SelectionChangedCause.longPress,
  );
  await tester.pump();
  editable.showToolbar();
  await tester.pump();
}

/// The toolbar button labelled [label] (Emphasize or Remove emphasis).
Finder toolbarButton(String label) => find.descendant(
  of: find.byType(AdaptiveTextSelectionToolbar),
  matching: find.text(label),
);

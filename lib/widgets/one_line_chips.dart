/// Chips kept on one line: as many as fit, then an overflow chip for the
/// rest (#527).
library;

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// [chips] on one line, in order, as many as fit the width; when some
/// don't, [overflow] of how many are hidden (a *+2* chip, say, that lists
/// them) ends the line. The first chip always shows, made narrower when
/// even it doesn't fit beside the overflow chip, so its label should cut
/// itself short (`TextOverflow.ellipsis`).
///
/// Hidden chips are laid out to measure them, but not painted, tapped or
/// read out.
class OneLineChips extends MultiChildRenderObjectWidget {
  OneLineChips({
    super.key,
    required List<Widget> chips,
    required Widget Function(int hidden) overflow,
    this.spacing = 8,
  }) : chipCount = chips.length,
       super(
         children: [
           ...chips,
           // One for each number that can be hidden: the line picks one.
           for (var hidden = 1; hidden < chips.length; hidden++)
             overflow(hidden),
         ],
       );

  /// How many of the children are chips; the rest are overflow chips.
  final int chipCount;

  /// The gap between two chips.
  final double spacing;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderOneLineChips(chipCount, spacing);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderOneLineChips renderObject,
  ) {
    renderObject
      ..chipCount = chipCount
      ..spacing = spacing;
  }
}

class _ChipParentData extends ContainerBoxParentData<RenderBox> {}

/// Lays out [OneLineChips].
class RenderOneLineChips extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ChipParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ChipParentData> {
  /// Shows the first [chipCount] children as chips, with [spacing].
  RenderOneLineChips(int chipCount, double spacing)
    : _chipCount = chipCount,
      _spacing = spacing;

  int _chipCount;
  set chipCount(int value) {
    if (value == _chipCount) return;
    _chipCount = value;
    markNeedsLayout();
  }

  double _spacing;
  set spacing(double value) {
    if (value == _spacing) return;
    _spacing = value;
    markNeedsLayout();
  }

  /// The children shown, in order, from the last layout.
  final List<RenderBox> _shown = [];

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ChipParentData) {
      child.parentData = _ChipParentData();
    }
  }

  @override
  void performLayout() {
    final children = getChildrenAsList();
    final maxWidth = constraints.maxWidth;
    final widths = [
      for (final child in children)
        (child..layout(
              BoxConstraints(maxWidth: maxWidth),
              parentUsesSize: true,
            ))
            .size
            .width,
    ];
    final count = math.min(_chipCount, children.length);
    // The overflow chip when [shown] chips show, or null with all of them.
    int? overflowOf(int shown) =>
        shown < count ? count + count - shown - 1 : null;
    double widthOf(int shown) {
      var width = _spacing * (shown - 1);
      for (var i = 0; i < shown; i++) {
        width += widths[i];
      }
      final overflow = overflowOf(shown);
      if (overflow != null) width += _spacing + widths[overflow];
      return width;
    }

    var shown = count;
    while (shown > 1 && widthOf(shown) > maxWidth) {
      shown--;
    }
    final overflow = overflowOf(shown);
    if (shown == 1 && widthOf(1) > maxWidth) {
      final rest = overflow == null ? 0.0 : widths[overflow] + _spacing;
      children.first.layout(
        BoxConstraints(maxWidth: math.max(0, maxWidth - rest)),
        parentUsesSize: true,
      );
    }
    _shown
      ..clear()
      ..addAll(children.take(shown));
    if (overflow != null) _shown.add(children[overflow]);

    final height = _shown.fold(
      0.0,
      (h, child) => math.max(h, child.size.height),
    );
    var x = 0.0;
    for (final child in _shown) {
      (child.parentData! as _ChipParentData).offset = Offset(
        x,
        (height - child.size.height) / 2,
      );
      x += child.size.width + _spacing;
    }
    size = constraints.constrain(
      Size(_shown.isEmpty ? 0 : x - _spacing, height),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final child in _shown) {
      context.paintChild(
        child,
        (child.parentData! as _ChipParentData).offset + offset,
      );
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final child in _shown.reversed) {
      final hit = result.addWithPaintOffset(
        offset: (child.parentData! as _ChipParentData).offset,
        position: position,
        hitTest: (result, transformed) =>
            child.hitTest(result, position: transformed),
      );
      if (hit) return true;
    }
    return false;
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    _shown.forEach(visitor);
  }
}

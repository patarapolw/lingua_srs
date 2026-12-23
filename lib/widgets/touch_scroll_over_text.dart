import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// Lets a finger scroll what selectable text is in, where the text would
/// take the drag to select, or for nothing (#583).
///
/// Text takes a drag along the scroll view's [axis] once it has moved as far
/// as the scroll view needs, and being the innermost, wins. Two cases, both
/// in the web demo on a phone:
///
/// - Sideways ([Axis.horizontal], a code block): on Android and iOS too,
///   text takes sideways drags. The Android app only scrolls because the
///   phone tells it a shorter distance for scrolls, which a browser does not.
/// - Up and down ([Axis.vertical], the page): text takes these on Linux,
///   macOS and Windows, one of which a phone's browser reports when it asks
///   for the desktop site. Elsewhere this is only [child].
///
/// This lies over [child] to see the finger first, and passes its drags
/// along [axis] to the nearest scroll view around it with that axis. A mouse
/// still selects, as do a long press and a double tap, and taps go through.
class TouchScrollOverText extends StatefulWidget {
  final Widget child;
  final Axis axis;

  const TouchScrollOverText({
    super.key,
    this.axis = Axis.vertical,
    required this.child,
  });

  @override
  State<TouchScrollOverText> createState() => _TouchScrollOverTextState();
}

class _TouchScrollOverTextState extends State<TouchScrollOverText> {
  Drag? _drag;

  ScrollPosition? get _position =>
      Scrollable.maybeOf(context, axis: widget.axis)?.position;

  /// False when everything fits, so that the text keeps the drag.
  bool _canScroll() {
    final position = _position;
    return position != null &&
        position.physics.shouldAcceptUserOffset(position);
  }

  void _start(DragStartDetails details) {
    _drag = _position?.drag(details, () => _drag = null);
  }

  @override
  void dispose() {
    // The text went while a finger was on it. Its page may be going too, so
    // let that finish first: a page that is gone has ended the drag itself.
    if (_drag != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _drag?.cancel());
    }
    super.dispose();
  }

  GestureRecognizerFactory _factory<T extends DragGestureRecognizer>(
    T Function() create,
  ) {
    final velocityTracker = ScrollConfiguration.of(context)
        .velocityTrackerBuilder(context);
    final gestureSettings = MediaQuery.maybeGestureSettingsOf(context);
    return GestureRecognizerFactoryWithHandlers<T>(
      create,
      (recognizer) => recognizer
        ..onStart = _start
        ..onUpdate = ((details) => _drag?.update(details))
        ..onEnd = ((details) => _drag?.end(details))
        ..onCancel = (() => _drag?.cancel())
        ..gestureSettings = gestureSettings
        ..velocityTrackerBuilder = velocityTracker,
    );
  }

  @override
  Widget build(BuildContext context) {
    final sideways = widget.axis == Axis.horizontal;
    final textTakesDrag =
        sideways ||
        switch (defaultTargetPlatform) {
          TargetPlatform.linux ||
          TargetPlatform.macOS ||
          TargetPlatform.windows => true,
          _ => false,
        };
    if (!textTakesDrag ||
        Scrollable.maybeOf(context, axis: widget.axis) == null) {
      return widget.child;
    }
    return Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        Positioned.fill(
          child: RawGestureDetector(
            // Translucent: the text below gets every touch too.
            behavior: HitTestBehavior.translucent,
            excludeFromSemantics: true,
            gestures: {
              if (sideways)
                _SidewaysDrag: _factory(
                  () => _SidewaysDrag(_canScroll, debugOwner: this),
                )
              else
                _UpDownDrag: _factory(
                  () => _UpDownDrag(_canScroll, debugOwner: this),
                ),
            },
          ),
        ),
      ],
    );
  }
}

/// How far the finger has moved in both directions, so that a drag along one
/// axis leaves a drag that goes more the other way to that way's scroll view.
mixin _Moved on OneSequenceGestureRecognizer {
  Offset moved = Offset.zero;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    moved = Offset.zero;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) moved += event.delta;
    super.handleEvent(event);
  }
}

class _SidewaysDrag extends HorizontalDragGestureRecognizer with _Moved {
  final bool Function() canScroll;

  _SidewaysDrag(this.canScroll, {super.debugOwner})
    : super(supportedDevices: const {PointerDeviceKind.touch});

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) =>
      moved.dx.abs() > moved.dy.abs() &&
      super.hasSufficientGlobalDistanceToAccept(
        pointerDeviceKind,
        deviceTouchSlop,
      ) &&
      canScroll();
}

class _UpDownDrag extends VerticalDragGestureRecognizer with _Moved {
  final bool Function() canScroll;

  _UpDownDrag(this.canScroll, {super.debugOwner})
    : super(supportedDevices: const {PointerDeviceKind.touch});

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) =>
      moved.dy.abs() >= moved.dx.abs() &&
      super.hasSufficientGlobalDistanceToAccept(
        pointerDeviceKind,
        deviceTouchSlop,
      ) &&
      canScroll();
}

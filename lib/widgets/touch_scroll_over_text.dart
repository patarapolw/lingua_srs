import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// Lets a finger scroll the page from selectable text on the platforms where
/// that text takes drags in any direction: Linux, macOS and Windows (#583).
///
/// The web demo runs as one of them on a phone whose browser asks for the
/// desktop site. There a quick flick passes the distance that starts a
/// selection and the one that starts a scroll in a single move, and the text,
/// being the innermost, wins. This lies over [child] to see the finger first,
/// and passes a vertical drag to the vertical scroll view around it. A mouse
/// still selects, as do a long press and a double tap, and taps go through.
///
/// On Android and iOS selectable text leaves vertical drags alone, so there
/// it is only [child].
class TouchScrollOverText extends StatefulWidget {
  final Widget child;

  const TouchScrollOverText({super.key, required this.child});

  @override
  State<TouchScrollOverText> createState() => _TouchScrollOverTextState();
}

class _TouchScrollOverTextState extends State<TouchScrollOverText> {
  Drag? _drag;

  void _start(DragStartDetails details) {
    final position = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    // As a scroll view does with its own drags when everything fits.
    if (position == null ||
        !position.physics.shouldAcceptUserOffset(position)) {
      return;
    }
    _drag = position.drag(details, () => _drag = null);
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

  @override
  Widget build(BuildContext context) {
    final textTakesAnyDrag = switch (defaultTargetPlatform) {
      TargetPlatform.linux ||
      TargetPlatform.macOS ||
      TargetPlatform.windows => true,
      _ => false,
    };
    if (!textTakesAnyDrag ||
        Scrollable.maybeOf(context, axis: Axis.vertical) == null) {
      return widget.child;
    }
    final velocityTracker = ScrollConfiguration.of(context)
        .velocityTrackerBuilder(context);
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
              _MostlyVerticalDragRecognizer:
                  GestureRecognizerFactoryWithHandlers<
                    _MostlyVerticalDragRecognizer
                  >(
                    () => _MostlyVerticalDragRecognizer(debugOwner: this),
                    (recognizer) => recognizer
                      ..onStart = _start
                      ..onUpdate = ((details) => _drag?.update(details))
                      ..onEnd = ((details) => _drag?.end(details))
                      ..onCancel = (() => _drag?.cancel())
                      ..velocityTrackerBuilder = velocityTracker,
                  ),
            },
          ),
        ),
      ],
    );
  }
}

/// A finger's vertical drag, leaving one that goes more sideways to what is
/// below, such as a code block that scrolls sideways.
class _MostlyVerticalDragRecognizer extends VerticalDragGestureRecognizer {
  _MostlyVerticalDragRecognizer({super.debugOwner})
    : super(supportedDevices: const {PointerDeviceKind.touch});

  Offset _moved = Offset.zero;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _moved = Offset.zero;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) _moved += event.delta;
    super.handleEvent(event);
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) =>
      _moved.dy.abs() >= _moved.dx.abs() &&
      super.hasSufficientGlobalDistanceToAccept(
        pointerDeviceKind,
        deviceTouchSlop,
      );
}

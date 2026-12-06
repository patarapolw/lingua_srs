import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

/// Builds [builder] again whenever the [T] it watches changes, but only
/// while its route is the one shown. While another route covers it, such as
/// a study session on top of the lesson list, it keeps what it last built,
/// and builds again once it is shown, with what changed meanwhile (#392).
///
/// On a large library, the lesson list rebuilt about 10,000 widgets after
/// every rating made in a study session over it, which held back frames by
/// about 200 ms, for a screen nobody could see.
///
/// [builder] runs with this widget's context: read [T] there with
/// `context.read`, since this widget watches it.
class WatchWhileShown<T extends Listenable> extends StatefulWidget {
  const WatchWhileShown({super.key, required this.builder});

  final WidgetBuilder builder;

  @override
  State<WatchWhileShown<T>> createState() => _WatchWhileShownState<T>();
}

class _WatchWhileShownState<T extends Listenable>
    extends State<WatchWhileShown<T>> {
  Widget? _built;

  @override
  void didUpdateWidget(WatchWhileShown<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A parent built again with a new builder: use it.
    _built = null;
  }

  @override
  Widget build(BuildContext context) {
    context.watch<T>();
    // Also builds again when the route is shown again, or stops being shown.
    final shown = ModalRoute.isCurrentOf(context) ?? true;
    final built = _built;
    if (!shown && built != null) return built;
    return _built = widget.builder(context);
  }
}

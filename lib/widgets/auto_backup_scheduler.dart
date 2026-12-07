import 'dart:async';

import 'package:flutter/widgets.dart';

/// Asks for an automatic backup (#356) when the app goes to the background,
/// and once after it has loaded. [backup] decides whether one is due; this
/// widget only decides when to ask.
class AutoBackupScheduler extends StatefulWidget {
  const AutoBackupScheduler({
    super.key,
    required this.changes,
    required this.isLoaded,
    required this.backup,
    required this.child,
  });

  /// Notifies when loading ends, such as the app provider.
  final Listenable changes;
  final bool Function() isLoaded;
  final Future<void> Function() backup;
  final Widget child;

  @override
  State<AutoBackupScheduler> createState() => _AutoBackupSchedulerState();
}

class _AutoBackupSchedulerState extends State<AutoBackupScheduler> {
  late final AppLifecycleListener _lifecycle;
  bool _askedAfterLoad = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: _backup);
    widget.changes.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) => _changed());
  }

  @override
  void didUpdateWidget(AutoBackupScheduler oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.changes, widget.changes)) {
      oldWidget.changes.removeListener(_changed);
      widget.changes.addListener(_changed);
    }
  }

  void _changed() {
    if (!mounted || _askedAfterLoad || !widget.isLoaded()) return;
    _askedAfterLoad = true;
    widget.changes.removeListener(_changed);
    _backup();
  }

  void _backup() {
    if (widget.isLoaded()) unawaited(widget.backup());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    widget.changes.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

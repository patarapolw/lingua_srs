import 'package:material_ui/material_ui.dart';

/// Asks before leaving text that isn't saved (#280).
///
/// While [hasChanges], going back (the app bar arrow, the system back
/// button, Esc, or a tap outside a dialog, all of which go through
/// [Navigator.maybePop]) asks **Discard changes?** instead of leaving. With
/// no changes, back leaves without asking. A [Navigator.pop] by the screen
/// itself, such as after a save, is not asked about.
///
/// Discard calls [onDiscard], if given, then goes back again through
/// [Navigator.maybePop], so other guards of the same route, such as
/// Review's own leave question, still have their say. A guard that asks
/// questions of its own skips them while [hasChangesIn] is true, as this
/// scope asks first.
class UnsavedChangesScope extends StatefulWidget {
  /// Whether the text differs from what's saved.
  final bool hasChanges;

  /// Called when the person chooses Discard, before going back again: for an
  /// editor inside a screen that stays, such as Review's note, to close
  /// itself and drop the edits.
  final VoidCallback? onDiscard;

  final String title;
  final String message;
  final Widget child;

  const UnsavedChangesScope({
    super.key,
    required this.hasChanges,
    required this.child,
    this.onDiscard,
    this.title = 'Discard changes?',
    this.message = 'Your changes haven\'t been saved.',
  });

  /// Whether a scope in the route of [context] has changes and will ask
  /// before leaving.
  static bool hasChangesIn(BuildContext context) {
    final route = ModalRoute.of(context);
    if (route == null) return false;
    return _UnsavedChangesScopeState._active.any(
      (scope) => scope._route == route && scope._blocks,
    );
  }

  @override
  State<UnsavedChangesScope> createState() => _UnsavedChangesScopeState();
}

class _UnsavedChangesScopeState extends State<UnsavedChangesScope> {
  static final Set<_UnsavedChangesScopeState> _active = {};

  ModalRoute<Object?>? _route;
  bool _asking = false;

  /// Set by Discard, so that going back again leaves.
  bool _discarded = false;

  bool get _blocks => widget.hasChanges && !_discarded;

  @override
  void initState() {
    super.initState();
    _active.add(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void didUpdateWidget(UnsavedChangesScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Edits made after a Discard that did not leave are new edits.
    if (!widget.hasChanges) _discarded = false;
  }

  @override
  void dispose() {
    _active.remove(this);
    super.dispose();
  }

  Future<void> _ask(Object? result) async {
    if (_asking) return;
    _asking = true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(widget.title),
        content: Text(widget.message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    _asking = false;
    if (discard != true || !mounted) return;
    final navigator = Navigator.of(context);
    setState(() => _discarded = true);
    widget.onDiscard?.call();
    // Once rebuilt, this scope no longer blocks (or is gone, with the
    // editor onDiscard closed), and back goes on to the route's other
    // guards.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (navigator.mounted) navigator.maybePop(result);
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: !_blocks,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _blocks) _ask(result);
      },
      child: widget.child,
    );
  }
}

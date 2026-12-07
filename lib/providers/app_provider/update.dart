part of '../app_provider.dart';

/// The update check (#355): a newer release on GitHub, the dot on the
/// Settings gear until Settings has shown it, and the setting that turns
/// the check off.
mixin _UpdateArea on _AppProviderState {
  /// The newer release on GitHub, when there is one and the check is on.
  /// Never in a build without the check, whatever an earlier one saved.
  AvailableUpdate? get availableUpdate => UpdateCheck.supported
      ? UpdateCheck.state.newerThan(UpdateCheck.current)
      : null;

  /// Whether the gear shows a dot: an update Settings hasn't shown yet.
  bool get updateBadgeShown {
    final update = availableUpdate;
    return update != null &&
        UpdateCheck.state.seenVersion != update.version.toString();
  }

  /// Whether this build checks for updates at all (Android, not the demo).
  bool get updateCheckSupported => UpdateCheck.supported;

  bool get updateCheckOn => UpdateCheck.state.checkOn;

  /// Asks GitHub for the latest release, at most once a day ([UpdateCheck]).
  Future<void> checkForUpdate({http.Client? client}) async {
    if (!UpdateCheck.supported) return;
    await UpdateCheck.currentVersion();
    await UpdateCheck.check(client: client);
    notifyListeners();
  }

  /// Notes that Settings showed the available update, which hides the dot.
  Future<void> markUpdateSeen() async {
    final update = availableUpdate;
    if (update == null || !updateBadgeShown) return;
    await UpdateCheck.markSeen(update.version);
    notifyListeners();
  }

  Future<void> setUpdateCheckOn(bool on) async {
    await UpdateCheck.setCheckOn(on);
    notifyListeners();
    if (on) await checkForUpdate();
  }
}

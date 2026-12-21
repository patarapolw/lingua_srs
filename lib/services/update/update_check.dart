/// Tells the learner when GitHub Releases has a newer version than the one
/// installed (#355). GitHub Releases is the only channel, for the Android APK
/// and the Windows zip (#483), and nothing else says a newer one exists. At
/// most once a day, on Android and Windows, the app asks GitHub's API for the
/// latest release; the request carries nothing but the usual IP address and
/// user agent (docs/privacy-policy.md). The web demo never asks.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../web_demo.dart';

/// A release version, `major.minor.patch`, as `pubspec.yaml` and release
/// tags write it.
@immutable
class AppVersion implements Comparable<AppVersion> {
  const AppVersion(this.major, this.minor, this.patch);

  final int major;
  final int minor;
  final int patch;

  /// Reads `1.2.3`, `v1.2.3` or `1.2.3+4` (the build number is left out),
  /// and `1.2` as `1.2.0`. Null for anything else, a pre-release such as
  /// `1.2.3-beta.1` included: betas are only offered to those who ask
  /// (#355).
  static AppVersion? tryParse(String text) {
    final match = RegExp(
      r'^[vV]?(\d+)\.(\d+)(?:\.(\d+))?(?:\+[0-9A-Za-z.-]+)?$',
    ).firstMatch(text.trim());
    if (match == null) return null;
    return AppVersion(
      int.parse(match[1]!),
      int.parse(match[2]!),
      int.parse(match[3] ?? '0'),
    );
  }

  @override
  int compareTo(AppVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    return patch.compareTo(other.patch);
  }

  bool operator >(AppVersion other) => compareTo(other) > 0;

  @override
  bool operator ==(Object other) =>
      other is AppVersion && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch);

  @override
  String toString() => '$major.$minor.$patch';
}

/// The platforms released on GitHub, each with the file a release has for
/// it (docs/release.md).
enum ReleasePlatform {
  android,
  windows;

  /// Whether [assetName], a file of a release, is this platform's download:
  /// an APK for Android, `LinguaSRS-<version>-windows-x64.zip` for Windows.
  bool isAsset(String assetName) {
    final name = assetName.toLowerCase();
    return switch (this) {
      ReleasePlatform.android => name.endsWith('.apk'),
      ReleasePlatform.windows => name.endsWith('-windows-x64.zip'),
    };
  }
}

/// A newer release than the installed one.
@immutable
class AvailableUpdate {
  const AvailableUpdate({required this.version, required this.url});

  final AppVersion version;

  /// The release's page on GitHub, where this platform's file is
  /// downloaded.
  final String url;
}

/// What the update check knows, as saved on this device. Immutable; the
/// store replaces it.
@immutable
class UpdateCheckState {
  const UpdateCheckState({
    this.checkOn = true,
    this.lastCheckedAt,
    this.latestVersion,
    this.latestUrl,
    this.seenVersion,
  });

  /// False when the check was turned off in Settings.
  final bool checkOn;

  /// When GitHub last answered, whatever it said.
  final DateTime? lastCheckedAt;

  /// The latest release's version and page, from the last answer; null
  /// when there was no release.
  final String? latestVersion;
  final String? latestUrl;

  /// The version the learner was last shown in Settings: the dot on the
  /// gear stays hidden until a newer one comes out.
  final String? seenVersion;

  /// The latest release, if it is newer than [current] and the check is on.
  AvailableUpdate? newerThan(AppVersion? current) {
    final latest = latestVersion == null
        ? null
        : AppVersion.tryParse(latestVersion!);
    final url = latestUrl;
    if (!checkOn || current == null || latest == null || url == null) {
      return null;
    }
    return latest > current ? AvailableUpdate(version: latest, url: url) : null;
  }

  UpdateCheckState copyWith({
    bool? checkOn,
    DateTime? Function()? lastCheckedAt,
    String? Function()? latestVersion,
    String? Function()? latestUrl,
    String? Function()? seenVersion,
  }) => UpdateCheckState(
    checkOn: checkOn ?? this.checkOn,
    lastCheckedAt: lastCheckedAt != null ? lastCheckedAt() : this.lastCheckedAt,
    latestVersion: latestVersion != null ? latestVersion() : this.latestVersion,
    latestUrl: latestUrl != null ? latestUrl() : this.latestUrl,
    seenVersion: seenVersion != null ? seenVersion() : this.seenVersion,
  );

  Map<String, dynamic> toJson() => {
    'checkOn': checkOn,
    if (lastCheckedAt != null)
      'lastCheckedAt': lastCheckedAt!.toUtc().toIso8601String(),
    if (latestVersion != null) 'latestVersion': latestVersion,
    if (latestUrl != null) 'latestUrl': latestUrl,
    if (seenVersion != null) 'seenVersion': seenVersion,
  };

  factory UpdateCheckState.fromJson(Map<String, dynamic> json) {
    String? text(String key) {
      final value = json[key];
      return value is String && value.isNotEmpty ? value : null;
    }

    final checked = text('lastCheckedAt');
    return UpdateCheckState(
      checkOn: json['checkOn'] != false,
      lastCheckedAt: checked == null ? null : DateTime.tryParse(checked),
      latestVersion: text('latestVersion'),
      latestUrl: text('latestUrl'),
      seenVersion: text('seenVersion'),
    );
  }
}

/// Asks GitHub for the latest release, and keeps the [UpdateCheckState] in a
/// preference of this device. Its key is one of a backup's device-only keys
/// (`BackupService`): never written to a backup, and left alone by a
/// restore.
class UpdateCheck {
  static const prefsKey = 'lingua_srs_update_check';

  /// GitHub's latest release, which is never a draft or a pre-release.
  static final latestReleaseUri = Uri.parse(
    'https://api.github.com/repos/patarapolw/lingua_srs/releases/latest',
  );

  /// How long an answer is trusted before GitHub is asked again.
  static const interval = Duration(days: 1);

  static UpdateCheckState? _state;
  static AppVersion? _current;
  static bool _currentRead = false;
  static bool? _supportedOverride;
  static ReleasePlatform? _platformOverride;
  static bool _platformOverridden = false;
  static DateTime Function() _clock = DateTime.now;
  static http.Client Function()? _clientFactory;

  /// The released platform this build runs on: Android or Windows, never
  /// the web demo. Null elsewhere (Linux, macOS, iOS), where nothing is
  /// released.
  static ReleasePlatform? get platform {
    if (_platformOverridden) return _platformOverride;
    if (kIsWeb || WebDemo.enabled) return null;
    if (Platform.isAndroid) return ReleasePlatform.android;
    if (Platform.isWindows) return ReleasePlatform.windows;
    return null;
  }

  /// Whether this build checks: only on a platform that is released.
  static bool get supported => _supportedOverride ?? platform != null;

  /// Test hooks.
  @visibleForTesting
  static set debugSupported(bool? value) => _supportedOverride = value;

  /// The platform a test runs as. A release is then offered only when it
  /// has that platform's file; with none set, as in tests that only set
  /// [debugSupported], any release is.
  @visibleForTesting
  static set debugPlatform(ReleasePlatform? value) {
    _platformOverride = value;
    _platformOverridden = true;
  }

  @visibleForTesting
  static set debugCurrentVersion(AppVersion? value) {
    _current = value;
    _currentRead = true;
  }

  @visibleForTesting
  static set clockForTesting(DateTime Function() clock) => _clock = clock;

  /// The client a check makes when none is passed, so a test never reaches
  /// GitHub.
  @visibleForTesting
  static set clientFactoryForTesting(http.Client Function()? factory) =>
      _clientFactory = factory;

  @visibleForTesting
  static void resetForTesting() {
    _state = null;
    _current = null;
    _currentRead = false;
    _supportedOverride = null;
    _platformOverride = null;
    _platformOverridden = false;
    _clock = DateTime.now;
    _clientFactory = null;
  }

  /// The state as last loaded or saved; the default before [load].
  static UpdateCheckState get state => _state ?? const UpdateCheckState();

  /// The installed version, once [currentVersion] has read it.
  static AppVersion? get current => _current;

  /// Where the app was built from: `git describe --tags --always --dirty`,
  /// passed as `--dart-define=GIT_DESCRIBE=…` (docs/release.md). Empty
  /// when the build didn't pass it, as runs from an editor don't.
  static const buildDescribe = String.fromEnvironment('GIT_DESCRIBE');

  /// The branch the app was built from, passed as
  /// `--dart-define=GIT_BRANCH=…` beside [buildDescribe], so a build from a
  /// pull request's branch can't pass for one from `main` (#567). Empty when
  /// the build didn't pass it or was made on a detached HEAD, such as a tag.
  static const buildBranch = String.fromEnvironment('GIT_BRANCH');

  /// The app's name and [version] as *About* shows them, with [describe]
  /// and [branch] after it in brackets
  /// (`LinguaSRS 1.0.0 (v1.0.0-45-gb3cdd30 on main)`), so a build made
  /// between releases says which commit and branch it is. A build of the
  /// release itself, whose [describe] is that version's tag (`v1.0.0`), and
  /// a build without it show the version alone, whatever the branch.
  static String versionLabel(
    AppVersion? version, {
    String describe = buildDescribe,
    String branch = buildBranch,
  }) {
    final from = describe.trim();
    final name = version == null ? 'LinguaSRS' : 'LinguaSRS $version';
    if (from.isEmpty || (version != null && from == 'v$version')) {
      return name;
    }
    final on = branch.trim();
    return on.isEmpty ? '$name ($from)' : '$name ($from on $on)';
  }

  /// Reads the installed version; null where it can't be read.
  static Future<AppVersion?> currentVersion() async {
    if (_currentRead) return _current;
    try {
      final info = await PackageInfo.fromPlatform();
      _current = AppVersion.tryParse(info.version);
    } catch (error) {
      debugPrint('Could not read the app version: $error');
    }
    _currentRead = true;
    return _current;
  }

  static Future<UpdateCheckState> load() async {
    if (_state != null) return _state!;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(prefsKey);
    var loaded = const UpdateCheckState();
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          loaded = UpdateCheckState.fromJson(
            Map<String, dynamic>.from(decoded),
          );
        }
      } on FormatException {
        // An unreadable state starts over.
      }
    }
    return _state ??= loaded;
  }

  static Future<void> save(UpdateCheckState state) async {
    _state = state;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefsKey, jsonEncode(state.toJson()));
  }

  /// Asks GitHub for the latest release, unless this build doesn't check,
  /// the check is off, or GitHub answered less than [interval] ago. Any
  /// answer is noted, so a 404 (no release yet) or a rate limit waits a day
  /// too; a failed request (offline) is silent and tried again at the next
  /// start.
  static Future<UpdateCheckState> check({http.Client? client}) async {
    final current = await load();
    if (!supported || !current.checkOn) return current;
    final now = _clock();
    final last = current.lastCheckedAt;
    if (last != null && !last.isAfter(now) && now.difference(last) < interval) {
      return current;
    }

    final http.Response response;
    final owned = client == null;
    final httpClient = client ?? _clientFactory?.call() ?? http.Client();
    try {
      response = await httpClient
          .get(
            latestReleaseUri,
            headers: const {'Accept': 'application/vnd.github+json'},
          )
          .timeout(const Duration(seconds: 15));
    } catch (error) {
      debugPrint('Could not check for a new version: $error');
      return current;
    } finally {
      if (owned) httpClient.close();
    }

    var next = current.copyWith(lastCheckedAt: () => now);
    if (response.statusCode == 200) {
      final release = _release(response.body);
      if (release != null) {
        next = next.copyWith(
          latestVersion: () => release.version.toString(),
          latestUrl: () => release.url,
        );
      }
    } else if (response.statusCode == 404) {
      next = next.copyWith(latestVersion: () => null, latestUrl: () => null);
    }
    await save(next);
    return next;
  }

  /// The version and page of a release GitHub sent, or null when it isn't
  /// one to offer: a draft, a pre-release, a tag that isn't a version, or a
  /// release without this platform's file (an Android-only release, on
  /// Windows).
  static AvailableUpdate? _release(String body) {
    try {
      final json = jsonDecode(body);
      if (json is! Map) return null;
      if (json['draft'] == true || json['prerelease'] == true) return null;
      final tag = json['tag_name'];
      final url = json['html_url'];
      if (tag is! String || url is! String) return null;
      final version = AppVersion.tryParse(tag);
      if (version == null || !url.startsWith('https://github.com/')) {
        return null;
      }
      final platform = UpdateCheck.platform;
      if (platform != null && !_hasAsset(json['assets'], platform)) {
        return null;
      }
      return AvailableUpdate(version: version, url: url);
    } on FormatException {
      return null;
    }
  }

  static bool _hasAsset(Object? assets, ReleasePlatform platform) =>
      assets is List &&
      assets.any(
        (asset) =>
            asset is Map &&
            asset['name'] is String &&
            platform.isAsset(asset['name'] as String),
      );

  /// Notes that Settings showed [version], which hides the dot on the gear.
  static Future<void> markSeen(AppVersion version) async {
    final current = await load();
    if (current.seenVersion == version.toString()) return;
    await save(current.copyWith(seenVersion: () => version.toString()));
  }

  static Future<void> setCheckOn(bool on) async {
    final current = await load();
    await save(
      current.copyWith(
        checkOn: on,
        // Turned back on, it asks at once.
        lastCheckedAt: on ? () => null : null,
      ),
    );
  }
}

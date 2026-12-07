import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'yaml_parser_service.dart';

/// The web build is a demo (#277): flashcards and lessons only. It has no AI
/// features and no sync, so it needs no server and sends nothing to one; all
/// data stays in the browser's storage.
abstract final class WebDemo {
  static bool? _override;

  /// Whether this build is the web demo: true on the web.
  static bool get enabled => _override ?? kIsWeb;

  /// Makes [enabled] return [value] (null: back to [kIsWeb]), for tests.
  @visibleForTesting
  static set debugEnabled(bool? value) => _override = value;

  /// What Settings says about the demo in place of the sync and AI sections.
  static const settingsNote =
      'This is the web demo. It has no account and no server: lessons and '
      'study progress are kept in this browser only. Back up keeps a copy, '
      'which Restore can open in the Android app. The app adds AI chats and '
      'suggestions, with your own DeepSeek API key. It is an APK from '
      'GitHub, installed by hand.';

  /// Where to get the app (#447): the latest release's APKs on GitHub, the
  /// only place it is published so far. Add the Play Store here once it is
  /// there (#269).
  static final androidAppUrl = Uri.parse(
    'https://github.com/patarapolw/lingua_srs/releases/latest',
  );

  /// The project's page on GitHub: its README, source and issues.
  static final repoUrl = Uri.parse('https://github.com/patarapolw/lingua_srs');

  /// The label of Settings' button that opens [repoUrl].
  static const repoLinkLabel = 'View on GitHub';

  /// The label of the buttons that open [androidAppUrl].
  static const appLinkLabel = 'Get the Android app';

  /// What the lesson list's card says under [appLinkLabel].
  static const appLinkDetail =
      'AI chats with your own DeepSeek key. An APK from GitHub.';

  /// Set once the lesson list's card was closed, so it stays closed. Like
  /// [_seededKey], a backup leaves it out.
  static const _appLinkClosedKey = 'web_demo_app_link_closed';

  /// Whether the lesson list shows its card about the app: in the demo,
  /// until it is closed.
  static Future<bool> showAppLink() async {
    if (!enabled) return false;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_appLinkClosedKey) != true;
  }

  /// Hides the lesson list's card about the app for good.
  static Future<void> closeAppLink() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_appLinkClosedKey, true);
  }

  /// Opens [androidAppUrl] in a new tab, so the demo stays open.
  static Future<bool> openAndroidApp() => _openInNewTab(androidAppUrl);

  /// Opens [repoUrl] in a new tab, so the demo stays open.
  static Future<bool> openRepo() => _openInNewTab(repoUrl);

  static Future<bool> _openInNewTab(Uri url) => launchUrl(
    url,
    mode: LaunchMode.externalApplication,
    webOnlyWindowName: '_blank',
  );

  /// The lessons a first visit starts with, and the folder each goes in.
  static const sampleLessons = [
    (asset: 'assets/demo/korean-greetings.md', folder: 'Korean basics'),
    (asset: 'assets/demo/korean-cafe.md', folder: 'Korean basics'),
    (asset: 'assets/demo/chinese-polite-words.md', folder: 'Chinese basics'),
    (asset: 'assets/demo/chinese-restaurant.md', folder: 'Chinese basics'),
  ];

  /// Set once the sample lessons were added, so a learner who deletes them
  /// does not get them back. It does not start with `lingua_srs_`, so a
  /// backup leaves it out and a restore keeps it.
  static const _seededKey = 'web_demo_seeded';

  /// Whether the sample lessons should be added now: in the demo, on a first
  /// visit, with no lessons yet.
  static Future<bool> shouldAddSamples({required bool hasLessons}) async {
    if (!enabled || hasLessons) return false;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_seededKey) != true;
  }

  /// Remembers that the sample lessons were added.
  static Future<void> markSamplesAdded() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_seededKey, true);
  }

  /// Reads [sampleLessons] from [bundle] (the app's assets by default).
  static Future<List<YamlParseResult>> loadSamples([
    AssetBundle? bundle,
  ]) async {
    final assets = bundle ?? rootBundle;
    return [
      for (final sample in sampleLessons)
        YamlParserService.parseLessonYaml(
          await assets.loadString(sample.asset),
          defaultUnitTitle: sample.folder,
        ),
    ];
  }
}

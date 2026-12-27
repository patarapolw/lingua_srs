import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/lesson.dart';
import 'page_address.dart';
import 'yaml_parser_service.dart';

/// The web build is a demo (#277): flashcards, lessons and, with the
/// learner's own DeepSeek key, AI chats (#443), which the browser sends to
/// DeepSeek itself. It has no sync, so it needs no server of its own; all
/// data stays in the browser's storage.
abstract final class WebDemo {
  static bool? _override;

  /// Whether this build is the web demo: true on the web.
  static bool get enabled => _override ?? kIsWeb;

  /// Makes [enabled] return [value] (null: back to [kIsWeb]), for tests.
  @visibleForTesting
  static set debugEnabled(bool? value) => _override = value;

  static Uri? _addressOverride;

  /// Makes [address] the one the demo was opened at (null: back to the
  /// page's own), for tests.
  @visibleForTesting
  static set debugAddress(Uri? address) => _addressOverride = address;

  /// The one of [languages] (`Lesson.languageKey`s) that the demo's address
  /// asks to open on with `?lang=`, such as `?lang=ja`: the same language and
  /// region, else the first of another region, so `zh-TW` opens Mainland
  /// Mandarin while there is no Taiwan Mandarin. Null in the apps, without a
  /// `lang`, and for a language there are no lessons of.
  static String? linkedLanguage(List<String> languages) {
    if (!enabled) return null;
    final String asked;
    try {
      final address = _addressOverride ?? Uri.base;
      asked = address.queryParameters['lang']?.trim() ?? '';
    } on FormatException {
      return null; // Bytes that aren't UTF-8, such as `?lang=%FF`.
    }
    if (asked.isEmpty) return null;
    final key = Lesson.languageKeyOf(asked);
    if (languages.contains(key)) return key;
    final code = Lesson.languageCodeOf(key);
    return languages
        .where((language) => Lesson.languageCodeOf(language) == code)
        .firstOrNull;
  }

  /// Takes `lang` out of the address once [linkedLanguage] is shown, so a
  /// reload stays on a language the visitor switches to afterwards.
  static void clearLinkedLanguage() =>
      replacePageAddress(withoutLinkedLanguage(_addressOverride ?? Uri.base));

  /// [address] without its `lang`, and the rest of it as it was.
  @visibleForTesting
  static Uri withoutLinkedLanguage(Uri address) {
    if (!address.hasQuery) return address;
    final kept = address.query
        .split('&')
        .where((part) => part.split('=').first != 'lang')
        .join('&');
    final text = address.toString();
    final start = text.indexOf('?');
    final end = start + 1 + address.query.length;
    return Uri.parse(
      text.replaceRange(start, end, kept.isEmpty ? '' : '?$kept'),
    );
  }

  /// What Settings says about the demo in place of the sync section.
  static const settingsNote =
      'This is the web version. It has no account and no server of its own: '
      'lessons and study progress are kept in this browser only. Back up '
      'keeps a copy, which Restore can open in the app for Android or '
      'Windows. Download the APK or the Windows zip from GitHub.';

  /// What Settings says under [settingsNote] about Cloudflare Web Analytics,
  /// which is on for the demo only (#625, docs/privacy-policy.md).
  static const visitsNote =
      'Cloudflare counts visits to this site; your lessons are never included.';

  /// What the demo says under the key field, before [apiKeyTermsLabel]:
  /// where the key is kept, since a browser has no keychain (#443), and that
  /// DeepSeek's terms (2.2) advise against a key in a browser (#632).
  static const apiKeyNote =
      'In the web version, the key is sent only to DeepSeek, and is forgotten '
      'when you close or reload this tab, unless you tick the box. DeepSeek’s '
      'terms say not to expose an API key in a browser, so whether to use one '
      'here is your choice. The app keeps it in the device’s secure storage.';

  /// The label of the link to [apiKeyTermsUrl] after [apiKeyNote].
  static const apiKeyTermsLabel = 'Read DeepSeek’s terms';

  static final apiKeyTermsUrl = Uri.parse(
    'https://cdn.deepseek.com/policies/en-US/'
    'deepseek-open-platform-terms-of-service.html',
  );

  /// The label of the checkbox that saves the key in the browser, and what
  /// it says under it.
  static const rememberKeyLabel = 'Remember the key in this browser';
  static const rememberKeyNote =
      'Anyone who can use this browser can then use the key.';

  /// Where to get the app (#447): the latest release on GitHub, with the
  /// Android APK and, from v1.1.0, the Windows zip (#483). It is published
  /// nowhere else so far. Add the Play Store once it is there (#269).
  static final appUrl = Uri.parse(
    'https://github.com/patarapolw/lingua_srs/releases/latest',
  );

  /// The project's page on GitHub: its README, source and issues.
  static final repoUrl = Uri.parse('https://github.com/patarapolw/lingua_srs');

  /// The label of Settings' button that opens [repoUrl].
  static const repoLinkLabel = 'View on GitHub';

  /// The label of the buttons that open [appUrl].
  static const appLinkLabel = 'Get the app for Android or Windows';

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

  /// Opens [appUrl] in a new tab, so the demo stays open.
  static Future<bool> openApp() => _openInNewTab(appUrl);

  /// Opens [apiKeyTermsUrl] in a new tab, so the key typed in stays.
  static Future<bool> openApiKeyTerms() => _openInNewTab(apiKeyTermsUrl);

  /// Opens [repoUrl] in a new tab, so the demo stays open.
  static Future<bool> openRepo() => _openInNewTab(repoUrl);

  static Future<bool> _openInNewTab(Uri url) => launchUrl(
    url,
    mode: LaunchMode.externalApplication,
    webOnlyWindowName: '_blank',
  );

  /// The lessons a first visit starts with, and the folder each goes in.
  /// A sample added to the end later is also added for a returning visitor
  /// ([samplesToAdd]).
  static const sampleLessons = [
    (asset: 'assets/demo/korean-greetings.md', folder: 'Korean basics'),
    (asset: 'assets/demo/korean-cafe.md', folder: 'Korean basics'),
    (asset: 'assets/demo/chinese-polite-words.md', folder: 'Chinese basics'),
    (asset: 'assets/demo/chinese-restaurant.md', folder: 'Chinese basics'),
    (
      asset: 'assets/demo/japanese-meeting-people.md',
      folder: 'Japanese basics',
    ),
    (asset: 'assets/demo/japanese-eating-out.md', folder: 'Japanese basics'),
    (asset: 'assets/demo/japanese-kanji.md', folder: 'Japanese basics'),
    (asset: 'assets/demo/japanese-reading.md', folder: 'Japanese basics'),
    (asset: 'assets/demo/chinese-reading.md', folder: 'Chinese basics'),
    (asset: 'assets/demo/korean-reading.md', folder: 'Korean basics'),
  ];

  /// The samples the demo had when it only remembered that they were added
  /// ([_legacySeededKey]), not which.
  static const _firstSamples = 4;

  /// The [sampleLessons] assets added so far, so a learner who deletes one
  /// does not get it back, and a sample new since the last visit is added.
  /// Like the keys below, it does not start with `lingua_srs_`, so a backup
  /// leaves it out and a restore keeps it.
  static const _seededKey = 'web_demo_seeded_samples';

  /// Set by earlier versions once the first [_firstSamples] were added.
  static const _legacySeededKey = 'web_demo_seeded';

  /// The [sampleLessons] to add now, in the demo: all of them on a first
  /// visit with no lessons yet, and on a later visit those not added before,
  /// such as the Japanese ones for a visitor who had only the Korean and
  /// Chinese samples. None in the apps.
  static Future<List<({String asset, String folder})>> samplesToAdd({
    required bool hasLessons,
  }) async {
    if (!enabled) return const [];
    final prefs = await SharedPreferences.getInstance();
    final seeded = _seeded(prefs);
    if (seeded == null) return hasLessons ? const [] : sampleLessons;
    return [
      for (final sample in sampleLessons)
        if (!seeded.contains(sample.asset)) sample,
    ];
  }

  /// The samples added before, or null on a first visit.
  static Set<String>? _seeded(SharedPreferences prefs) {
    final list = prefs.getStringList(_seededKey);
    if (list != null) return list.toSet();
    if (prefs.getBool(_legacySeededKey) == true) {
      return {
        for (final sample in sampleLessons.take(_firstSamples)) sample.asset,
      };
    }
    return null;
  }

  /// Preferences of a visitor who has every sample already, for tests that
  /// need the demo without them.
  @visibleForTesting
  static Map<String, Object> get allSamplesAdded => {
    _seededKey: [for (final sample in sampleLessons) sample.asset],
  };

  /// Remembers that [samples] were added, with those added before.
  static Future<void> markSamplesAdded(
    Iterable<({String asset, String folder})> samples,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_seededKey, [
      ...?_seeded(prefs),
      for (final sample in samples) sample.asset,
    ]);
    await prefs.remove(_legacySeededKey);
  }

  /// What every sample lesson says under its title (docs/ai-content.md).
  static const aiNote =
      '*This sample lesson was written with AI to show the app, and may have '
      'mistakes.*';

  /// Set once the samples of an earlier visit have [aiNote].
  static const _aiNotedKey = 'web_demo_samples_ai_noted';

  /// Whether samples added before they had [aiNote] may still be without it:
  /// a sample is added to a browser once, so a later edit to its file doesn't
  /// reach a returning visitor.
  static Future<bool> needsAiNotes() async =>
      enabled &&
      (await SharedPreferences.getInstance()).getBool(_aiNotedKey) != true;

  static Future<void> markAiNoted() async =>
      (await SharedPreferences.getInstance()).setBool(_aiNotedKey, true);

  /// Puts [aiNote] under the title of each of [lessons] that is one of
  /// [samples], and leaves the rest of its text as the visitor has it. True
  /// when any changed.
  static bool addAiNotes(Iterable<Lesson> lessons, Iterable<Lesson> samples) {
    var changed = false;
    for (final lesson in lessons) {
      final text = lesson.markdownContent;
      if (text.contains(aiNote) || !samples.any((s) => _isSample(lesson, s))) {
        continue;
      }
      final title = RegExp(r'^# .*$', multiLine: true).firstMatch(text);
      lesson.markdownContent = title == null
          ? '$aiNote\n\n$text'
          : text.replaceRange(title.end, title.end, '\n\n$aiNote');
      changed = true;
    }
    return changed;
  }

  /// Whether [lesson] is [sample] as added: by its folder and title, or, once
  /// renamed or moved, by its first paragraph.
  static bool _isSample(Lesson lesson, Lesson sample) {
    if (lesson.languageKey != sample.languageKey) return false;
    if (lesson.displayTitle == sample.displayTitle &&
        listEquals(lesson.folderPath, sample.folderPath)) {
      return true;
    }
    final intro = sample.markdownContent
        .split('\n')
        .where(
          (line) => line.isNotEmpty && !line.startsWith('#') && line != aiNote,
        )
        .firstOrNull;
    return intro != null && lesson.markdownContent.contains(intro);
  }

  /// Reads [samples] ([sampleLessons] by default) from [bundle] (the app's
  /// assets by default). All are asked for at once: one after another, a first
  /// visit would wait for a round trip to the server for each.
  static Future<List<YamlParseResult>> loadSamples([
    AssetBundle? bundle,
    Iterable<({String asset, String folder})> samples = sampleLessons,
  ]) async {
    final assets = bundle ?? rootBundle;
    final wanted = samples.toList();
    final texts = await Future.wait([
      for (final sample in wanted) assets.loadString(sample.asset),
    ]);
    return [
      for (final (index, sample) in wanted.indexed)
        YamlParserService.parseLessonYaml(
          texts[index],
          defaultUnitTitle: sample.folder,
        ),
    ];
  }
}

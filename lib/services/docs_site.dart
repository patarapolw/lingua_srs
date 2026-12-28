import 'package:url_launcher/url_launcher.dart';

/// The documentation website (docs/website.md, #273), and its pages the app
/// links to. Released apps keep opening these addresses, so a page here must
/// not move; `test/repo/docs_test.dart` checks that each one exists.
class DocsSite {
  static final home = Uri.parse('https://patarapolw.github.io/lingua_srs/');

  static final gettingStarted = home.resolve('getting-started.html');
  static final lessonFormat = home.resolve('lesson-format.html');

  /// What the app does for each language, and asking its learners for
  /// feedback.
  static final yourLanguage = home.resolve('your-language.html');

  /// The privacy policy, at the address it gives for itself.
  static final privacyPolicy = home.resolve('privacy-policy.html');

  /// Every page above but [home].
  static final pages = [
    gettingStarted,
    lessonFormat,
    yourLanguage,
    privacyPolicy,
  ];

  /// Opens [page] in the browser, in a new tab from the web demo.
  static Future<bool> open(Uri page) => launchUrl(
    page,
    mode: LaunchMode.externalApplication,
    webOnlyWindowName: '_blank',
  );
}

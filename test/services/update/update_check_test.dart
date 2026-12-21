import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingua_srs/services/update/update_check.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The update check (#355): which versions count as newer, and when GitHub
/// is asked.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppVersion', () {
    test('reads release tags and pubspec versions', () {
      expect(AppVersion.tryParse('1.2.3'), const AppVersion(1, 2, 3));
      expect(AppVersion.tryParse('v1.2.3'), const AppVersion(1, 2, 3));
      expect(AppVersion.tryParse('1.2.3+4'), const AppVersion(1, 2, 3));
      expect(AppVersion.tryParse('1.2'), const AppVersion(1, 2, 0));
    });

    test('leaves out pre-releases and anything else', () {
      expect(AppVersion.tryParse('1.2.3-beta.1'), isNull);
      expect(AppVersion.tryParse('latest'), isNull);
      expect(AppVersion.tryParse(''), isNull);
    });

    test('compares by number, not as text', () {
      expect(const AppVersion(1, 10, 0) > const AppVersion(1, 9, 9), isTrue);
      expect(const AppVersion(2, 0, 0) > const AppVersion(1, 99, 99), isTrue);
      expect(const AppVersion(1, 0, 0) > const AppVersion(1, 0, 0), isFalse);
    });
  });

  group('UpdateCheck.versionLabel', () {
    const version = AppVersion(1, 0, 0);

    test('adds where a build between releases was made from', () {
      expect(
        UpdateCheck.versionLabel(version, describe: 'v1.0.0-45-gb3cdd30'),
        'LinguaSRS 1.0.0 (v1.0.0-45-gb3cdd30)',
      );
      expect(
        UpdateCheck.versionLabel(version, describe: 'v1.0.0-dirty'),
        'LinguaSRS 1.0.0 (v1.0.0-dirty)',
      );
      // A clone without tags gives the commit alone.
      expect(
        UpdateCheck.versionLabel(version, describe: 'b3cdd30'),
        'LinguaSRS 1.0.0 (b3cdd30)',
      );
      // Built from the old tag after pubspec.yaml was raised.
      expect(
        UpdateCheck.versionLabel(const AppVersion(1, 0, 1), describe: 'v1.0.0'),
        'LinguaSRS 1.0.1 (v1.0.0)',
      );
    });

    test('says which branch a build between releases is from (#567)', () {
      expect(
        UpdateCheck.versionLabel(
          version,
          describe: 'v1.0.0-45-gb3cdd30',
          branch: 'main',
        ),
        'LinguaSRS 1.0.0 (v1.0.0-45-gb3cdd30 on main)',
      );
      expect(
        UpdateCheck.versionLabel(
          version,
          describe: 'v1.0.0-45-gb3cdd30-dirty',
          branch: 'claude/feat-567-about-shows-branch ',
        ),
        'LinguaSRS 1.0.0 '
        '(v1.0.0-45-gb3cdd30-dirty on claude/feat-567-about-shows-branch)',
      );
      // A detached HEAD has no branch.
      for (final blank in ['', '  ']) {
        expect(
          UpdateCheck.versionLabel(
            version,
            describe: 'v1.0.0-45-gb3cdd30',
            branch: blank,
          ),
          'LinguaSRS 1.0.0 (v1.0.0-45-gb3cdd30)',
        );
      }
    });

    test('leaves the branch out where the commit is', () {
      // A release built from its tag on main shows the version alone.
      expect(
        UpdateCheck.versionLabel(version, describe: 'v1.0.0', branch: 'main'),
        'LinguaSRS 1.0.0',
      );
      // A branch without a commit says nothing of the build.
      expect(
        UpdateCheck.versionLabel(version, describe: '', branch: 'main'),
        'LinguaSRS 1.0.0',
      );
    });

    test('shows the version alone for a release, or without it', () {
      expect(
        UpdateCheck.versionLabel(version, describe: 'v1.0.0'),
        'LinguaSRS 1.0.0',
      );
      for (final blank in ['', '  ']) {
        expect(
          UpdateCheck.versionLabel(version, describe: blank),
          'LinguaSRS 1.0.0',
        );
      }
      expect(UpdateCheck.versionLabel(null, describe: ''), 'LinguaSRS');
      expect(
        UpdateCheck.versionLabel(null, describe: 'b3cdd30'),
        'LinguaSRS (b3cdd30)',
      );
    });
  });

  group('UpdateCheckState.newerThan', () {
    const latest = UpdateCheckState(
      latestVersion: '1.0.1',
      latestUrl: 'https://github.com/patarapolw/lingua_srs/releases/tag/v1.0.1',
    );

    test('offers a newer release', () {
      final update = latest.newerThan(const AppVersion(1, 0, 0));
      expect(update?.version, const AppVersion(1, 0, 1));
      expect(update?.url, latest.latestUrl);
    });

    test('offers nothing once it is installed, or with the check off', () {
      expect(latest.newerThan(const AppVersion(1, 0, 1)), isNull);
      expect(latest.newerThan(const AppVersion(1, 1, 0)), isNull);
      expect(latest.newerThan(null), isNull);
      expect(
        latest.copyWith(checkOn: false).newerThan(const AppVersion(1, 0, 0)),
        isNull,
      );
    });
  });

  group('ReleasePlatform.isAsset', () {
    test('knows each platform\'s file', () {
      expect(ReleasePlatform.android.isAsset('LinguaSRS-1.0.0.apk'), isTrue);
      expect(
        ReleasePlatform.android.isAsset('LinguaSRS-1.1.0-windows-x64.zip'),
        isFalse,
      );
      expect(
        ReleasePlatform.windows.isAsset('LinguaSRS-1.1.0-windows-x64.zip'),
        isTrue,
      );
      expect(
        ReleasePlatform.windows.isAsset('LinguaSRS-1.1.0-Windows-x64.ZIP'),
        isTrue,
      );
      expect(ReleasePlatform.windows.isAsset('LinguaSRS-1.0.0.apk'), isFalse);
      expect(ReleasePlatform.windows.isAsset('source.zip'), isFalse);
    });
  });

  group('UpdateCheck.check', () {
    var now = DateTime.utc(2026, 12, 7, 10);
    late List<http.Request> requests;
    late http.Response Function() reply;

    String release({
      String tag = 'v1.0.1',
      bool prerelease = false,
      bool draft = false,
      List<String>? assets,
    }) => jsonEncode({
      'tag_name': tag,
      'html_url': 'https://github.com/patarapolw/lingua_srs/releases/tag/$tag',
      'prerelease': prerelease,
      'draft': draft,
      'assets': [
        for (final name
            in assets ??
                [
                  'LinguaSRS-${tag.substring(1)}.apk',
                  'LinguaSRS-${tag.substring(1)}-windows-x64.zip',
                ])
          {'name': name},
      ],
    });

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      UpdateCheck.resetForTesting();
      UpdateCheck.debugPlatform = ReleasePlatform.android;
      now = DateTime.utc(2026, 12, 7, 10);
      UpdateCheck.clockForTesting = () => now;
      requests = [];
      reply = () => http.Response(release(), 200);
      UpdateCheck.clientFactoryForTesting = () => MockClient((request) async {
        requests.add(request);
        return reply();
      });
    });
    tearDown(UpdateCheck.resetForTesting);

    test(
      'asks for the latest release and keeps its version and page',
      () async {
        final state = await UpdateCheck.check();
        expect(requests.single.url, UpdateCheck.latestReleaseUri);
        expect(state.latestVersion, '1.0.1');
        expect(
          state.latestUrl,
          'https://github.com/patarapolw/lingua_srs/releases/tag/v1.0.1',
        );
        expect(state.lastCheckedAt, now);

        // Saved, for the next start.
        final prefs = await SharedPreferences.getInstance();
        final saved = UpdateCheckState.fromJson(
          jsonDecode(prefs.getString(UpdateCheck.prefsKey)!)
              as Map<String, dynamic>,
        );
        expect(saved.latestVersion, '1.0.1');
      },
    );

    test('asks at most once a day', () async {
      await UpdateCheck.check();
      now = now.add(const Duration(hours: 23));
      await UpdateCheck.check();
      expect(requests, hasLength(1));

      now = now.add(const Duration(hours: 1));
      await UpdateCheck.check();
      expect(requests, hasLength(2));
    });

    test('asks again when the last check is in the future', () async {
      await UpdateCheck.check();
      // The clock was set back.
      now = now.subtract(const Duration(days: 3));
      await UpdateCheck.check();
      expect(requests, hasLength(2));
    });

    test('keeps no pre-release or draft', () async {
      reply = () => http.Response(release(prerelease: true), 200);
      expect((await UpdateCheck.check()).latestVersion, isNull);

      now = now.add(UpdateCheck.interval);
      reply = () => http.Response(release(draft: true), 200);
      expect((await UpdateCheck.check()).latestVersion, isNull);
    });

    test('offers a release only with this platform\'s file', () async {
      // v1.0.0 has only the APK: nothing for Windows to download.
      UpdateCheck.debugPlatform = ReleasePlatform.windows;
      reply = () => http.Response(
        release(tag: 'v1.0.0', assets: ['LinguaSRS-1.0.0.apk']),
        200,
      );
      expect((await UpdateCheck.check()).latestVersion, isNull);

      now = now.add(UpdateCheck.interval);
      reply = () => http.Response(
        release(
          tag: 'v1.1.0',
          assets: ['LinguaSRS-1.1.0.apk', 'LinguaSRS-1.1.0-windows-x64.zip'],
        ),
        200,
      );
      expect((await UpdateCheck.check()).latestVersion, '1.1.0');

      // A Windows-only release isn't offered on Android.
      UpdateCheck.resetForTesting();
      SharedPreferences.setMockInitialValues({});
      UpdateCheck.debugPlatform = ReleasePlatform.android;
      UpdateCheck.clockForTesting = () => now;
      UpdateCheck.clientFactoryForTesting = () =>
          MockClient((request) async => reply());
      reply = () => http.Response(
        release(tag: 'v1.1.1', assets: ['LinguaSRS-1.1.1-windows-x64.zip']),
        200,
      );
      expect((await UpdateCheck.check()).latestVersion, isNull);
    });

    test('a release with no files is not offered', () async {
      reply = () => http.Response(release(assets: []), 200);
      expect((await UpdateCheck.check()).latestVersion, isNull);
    });

    test('with no release yet, forgets the last one and waits a day', () async {
      await UpdateCheck.check();
      now = now.add(UpdateCheck.interval);
      reply = () => http.Response('{"message":"Not Found"}', 404);
      final state = await UpdateCheck.check();
      expect(state.latestVersion, isNull);
      expect(state.lastCheckedAt, now);
    });

    test('a failed request is silent and tried at the next start', () async {
      UpdateCheck.clientFactoryForTesting = () => MockClient((request) async {
        requests.add(request);
        throw http.ClientException('offline');
      });
      final state = await UpdateCheck.check();
      expect(state.lastCheckedAt, isNull);

      await UpdateCheck.check();
      expect(requests, hasLength(2));
    });

    test('never asks with the check off or in a build without it', () async {
      await UpdateCheck.setCheckOn(false);
      await UpdateCheck.check();
      expect(requests, isEmpty);

      await UpdateCheck.setCheckOn(true);
      UpdateCheck.debugSupported = false;
      await UpdateCheck.check();
      expect(requests, isEmpty);
    });

    test('a platform that isn\'t released never asks', () async {
      UpdateCheck.debugPlatform = null;
      expect(UpdateCheck.supported, isFalse);
      await UpdateCheck.check();
      expect(requests, isEmpty);
    });

    test('turned back on, asks at once', () async {
      await UpdateCheck.check();
      await UpdateCheck.setCheckOn(false);
      await UpdateCheck.setCheckOn(true);
      await UpdateCheck.check();
      expect(requests, hasLength(2));
    });
  });
}

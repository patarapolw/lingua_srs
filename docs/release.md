# Building a release

v1 is released as Android APKs on GitHub Releases, built and signed on the maintainer's machine. No workflow builds Android yet, so the signing key never leaves that machine (#268).

## The release key

Android installs an update only over an app signed with the same key. Every APK on GitHub Releases has to be signed with one key, kept for as long as the app exists: with a new or lost key, people can't update, and uninstalling to get the new version deletes their lessons and progress unless they synced or made a backup.

- **Keep the keystore and its passwords backed up** somewhere other than the dev machine. Record the certificate's SHA-256 fingerprint with it (`keytool -list -v -keystore <file>`), so you can always check which key signed a build.
- **Google Play later:** in Play App Signing, upload this key as the app signing key instead of letting Google make one, so Play and GitHub builds update each other. Play needs the certificate to be valid until after 22 October 2033.

## Setting up signing

Write `android/key.properties`. It is git-ignored; never commit it or the keystore.

```properties
storeFile=C:/path/to/release-keystore.jks
storePassword=...
keyAlias=...
```

A keystore made by `keytool` (PKCS12, its default) has one password, for the store and its keys. Add `keyPassword=...` only for an older JKS keystore whose key has a password of its own.

A relative `storeFile` is read from `android/app/`. A missing setting or keystore stops the build with an error that says which.

With the file there, every Android build is signed with this key, debug and profile too. A check build then installs over a released APK, and a released APK over a check build, without an uninstall.

Without the file (in CI or a fresh clone), builds are signed with the debug key, and a release build's APK can't update one signed with the release key. Gradle warns about it, but `flutter build` shows the warning only with `-v`: the `apksigner` check below is what catches it.

### Switching a device to the release key

A device that has a build signed with the debug key can't install one signed with the release key, or the other way round: `adb install` fails with `INSTALL_FAILED_UPDATE_INCOMPATIBLE`, and `flutter run` uninstalls the old app by itself, which deletes its data. To switch, make a backup in the app (Settings, Backup and restore), uninstall, install the new build and restore the backup. This happens once per device.

## Building

```sh
flutter build apk --release --dart-define=GIT_DESCRIBE=$(git describe --tags --always --dirty)
```

Release builds don't include sync, so leave out `--dart-define-from-file=env.json` (see [using sync](sync-guide.md)).

`GIT_DESCRIBE` says which commit a build is from. *About* in Settings shows it after the version, as in `LinguaSRS 1.0.0 (v1.0.0-45-gb3cdd30)`, unless it is that version's own tag, as on a release built from its tag. A build from the wrong commit, or with uncommitted changes (`-dirty`), shows it there.

Pass it to builds you install yourself too. The `$(…)` works in Git Bash and PowerShell, not in `cmd`. Editors pass it from a file: the `lingua_srs (sync server …)` and `(logging …)` configurations for VS Code, Android Studio and IntelliJ, and the VS Code build tasks, first run `dart tool/git_describe.dart`, which writes `build/git_describe.json`, then build with `--dart-define-from-file=build/git_describe.json`. The plain `lingua_srs` configurations don't, so their builds show the version alone. CI's web demo builds pass it too, so the live demo's About shows the commit it was deployed from.

Before uploading, check the signature with `apksigner` from the Android SDK's `build-tools`:

```sh
apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk
```

Its SHA-256 digest must match the fingerprint recorded with the key backup.

Each release raises the version in `pubspec.yaml` (`1.0.1+2`: the number after `+` is the Android `versionCode`). Android won't install a lower `versionCode` over a higher one.

## Installing from GitHub Releases

What someone installing the app goes through, for the release notes to say.

### On the phone

1. Download the APK from the release's page.
2. Open it, from the browser's download notice or the file manager. The first time, Android asks to allow that app to install unknown apps: allow it.
3. Google Play Protect warns that it doesn't know the app, and may warn twice: tap *More details*, then *Install anyway*.

On a Samsung phone with Auto Blocker on (Settings, Security and privacy), the install is blocked until Auto Blocker is turned off.

### With adb, from a computer

```sh
adb install -r LinguaSRS-1.0.0.apk
```

Some devices, Samsung's among them, refuse an APK sent over adb (`INSTALL_FAILED_VERIFICATION_FAILURE: Install not allowed`). Copy it to the device and open it there instead.

### Updating

Download the new APK and open it: Android offers *Update*, without the Play Protect warning, and lessons and progress are kept. Don't uninstall first; that deletes them. An APK that isn't signed with the release key (any build made without `key.properties`) can't update a released app.

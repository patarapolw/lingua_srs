# Building a release

Releases go on GitHub Releases: an Android APK and, from v1.1.0, a Windows zip (#483). Both are
built on the maintainer's machine. No workflow builds Android yet, so the signing key never leaves
that machine (#268).

## The release key

Android installs an update only if it is signed with the same key as the app. So every APK on GitHub
Releases needs one key, for as long as the app exists. With a new or lost key, people would have to
uninstall the app to update, which deletes their lessons and progress.

- **Back up the keystore and its passwords** somewhere other than the dev machine. Keep the
  certificate's SHA-256 fingerprint with them (`keytool -list -v -keystore <file>`), to check which
  key signed a build.
- **For Google Play later**, upload this key to Play App Signing instead of letting Google make one.
  Builds from Play and GitHub can then update each other. Play needs the certificate to be valid
  until after 22 October 2033.

## Setting up signing

Write `android/key.properties`. It is git-ignored; never commit it or the keystore.

```properties
storeFile=C:/path/to/release-keystore.jks
storePassword=...
keyAlias=...
```

- **`storeFile`** can be relative to `android/app/`.
- **`keyPassword=...`** is needed only for an older JKS keystore whose key has a password of its
  own. A keystore that `keytool` makes now (PKCS12) has one password for all.
- **If something is missing**, the build stops, and says what.

With this file, every Android build is signed with the release key, debug and profile too. A check
build and a released APK can then replace each other without an uninstall.

Without it, as in CI or a fresh clone, builds are signed with the debug key, and can't update a
released app. `flutter build` shows Gradle's warning about it only with `-v`, so check the signature
with `apksigner`, as below.

### Switching a device to the release key

A device with a build signed with the debug key can't install one signed with the release key, or
the other way round. `adb install` fails with `INSTALL_FAILED_UPDATE_INCOMPATIBLE`. **`flutter run`
uninstalls the old app by itself, which deletes its data.**

To switch, once for each device:

1. Save a backup in the app (*Settings → Backup and restore*).
2. Uninstall the app, and install the new build.
3. Restore the backup.

## Building

Raise the version in `pubspec.yaml` for each release, such as `1.0.1+2`. The number after `+` is
Android's `versionCode`, and Android won't install a lower one over a higher one. Then build:

```sh
flutter build apk --release --dart-define=GIT_DESCRIBE=$(git describe --tags --always --dirty) --dart-define=GIT_BRANCH=$(git branch --show-current)
```

Release builds don't include sync, so leave out `--dart-define-from-file=env.json` (see
[using sync](sync-guide.md)).

Before uploading, check the signature with `apksigner`, from the Android SDK's `build-tools`:

```sh
apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk
```

Its SHA-256 digest must match the fingerprint kept with the key.

### The commit and branch in About

`GIT_DESCRIBE` and `GIT_BRANCH` say which commit and branch a build is from. *About* in Settings
shows them after the version, as in `LinguaSRS 1.0.0 (v1.0.0-45-gb3cdd30 on main)`. A build from the
wrong commit, or with uncommitted changes (`-dirty`), is easy to see there.

- **From the release's own tag**, About shows the version alone. Without a branch, as with a tag
  checked out, it shows only the commit.
- **Pass them to builds you install yourself too.** The `$(…)` works in Git Bash and PowerShell, but
  not in `cmd`.
- **In the editors**, the `(sync server …)` and `(logging …)` configurations and the VS Code build
  tasks pass them. They run `dart tool/git_describe.dart` first, which writes
  `build/git_describe.json`, and build with `--dart-define-from-file` for that file. The plain
  `lingua_srs` configurations don't.
- **The web demo's builds** pass them too. In a pull request's run, which has no branch checked out,
  the branch comes from `GITHUB_HEAD_REF`. When a release is published, the demo is
  [deployed again](web-demo.md#deploying-it), to show its version.

## Windows

The Windows build is an unsigned zip: no installer and no code-signing certificate. SmartScreen
warns about it, much as Play Protect warns about the APK.

### What the build needs

GitHub's Windows runners come with all of this. A PC with only Flutter and Visual Studio doesn't.
`flutter test` and `flutter test integration_test -d windows` need it too, not only the zip.

- **Flutter** on the stable channel, at least the version at the end of `pubspec.lock` (`sdks:`).
- **Visual Studio 2022** with the *Desktop development with C++* workload. Let an update of it
  finish before building: while it runs, the compiler and linker are missing.
- **Developer Mode** (Settings, System, For developers), since `flutter pub get` links plugins with
  symlinks.
- **rustup** (`winget install Rustlang.Rustup`), for super_clipboard. Its build hook downloads the
  Rust version it needs.
- **nuget.exe** on the `PATH` (`winget install Microsoft.NuGet`), for flutter_tts.
- **nuget.org as a NuGet source**, in `%APPDATA%\NuGet\NuGet.Config`, for flutter_tts and
  audioplayers_windows.

### When the build fails

- *Building with plugins requires symlink support*: turn on Developer Mode.
- *Building native assets failed*, with `RustBuildRunner` in the trace: install rustup. With
  ``linker `link.exe` not found`` in the log, Visual Studio's C++ tools are missing, or it is still
  updating.
- *nuget.exe not found. Please install it.*: install nuget.exe, then open a new terminal so the
  `PATH` has it.
- *Argument cannot be null or empty. Parameter name: primarySources*: NuGet has no package source.
  Under `<packageSources>` in `%APPDATA%\NuGet\NuGet.Config`, add
  `<add key="nuget.org" value="https://api.nuget.org/v3/index.json" protocolVersion="3" />`.
- *No CMAKE_CXX_COMPILER could be found*: see [below](#when-the-windows-sdk-isnt-found).
- *Flutter failed to read a file at* a path ending in `AndroidStudio…\.home`: Android Studio is
  still installing. Build again when it has finished.

#### When the Windows SDK isn't found

If `build\windows\x64\CMakeFiles\CMakeConfigureLog.yaml` has `LNK1104: cannot open file
'ucrtd.lib'`, the registry doesn't point at the Windows SDK. The value `KitsRoot10` should be
`C:\Program Files (x86)\Windows Kits\10\`. In PowerShell run as administrator:

```powershell
Set-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows Kits\Installed Roots' -Name KitsRoot10 -Value 'C:\Program Files (x86)\Windows Kits\10\'
```

### Building the zip

On Windows, set up as in [What the build needs](#what-the-build-needs), from the repository root in
64-bit PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File tool\package_windows.ps1
```

[`tool/package_windows.ps1`](https://github.com/patarapolw/lingua_srs/blob/main/tool/package_windows.ps1):

1. runs `flutter clean`, since icons added since the last build otherwise ship blank (#124);
2. builds with `GIT_DESCRIBE` and `GIT_BRANCH`, and never with `env.json`, since release builds
   leave sync out;
3. copies the build into a folder named `LinguaSRS`, with the Visual C++ runtime DLLs, so that the
   app starts on any PC;
4. zips it as `build\windows\LinguaSRS-<version>-windows-x64.zip`, and prints the zip's SHA-256.

Before uploading, unzip it into a new folder, and start `lingua_srs.exe` from there. *About* should
show the version alone.

- **Keep the name's `-windows-x64.zip` ending.** The update check (#355) finds the Windows download
  by it. A release without one, such as v1.0.0, isn't offered on Windows.
- **CI runs the same script**, with `-NoClean`, on pull requests that change `windows/`, plugins or
  the script (the `windows` job in `desktop.yml`). That only checks that it works: the release's zip
  is the one built here.

### Publishing

Create the release as a draft, attach both the APK and the zip, then publish it. If it is published
before the files are attached, the update check doesn't see them, and waits a day before asking
again.

## Installing from GitHub Releases

The steps for people installing the app moved to [Installing and updating](installing.md):

- <a id="on-the-phone"></a>[On Android](installing.md#on-android), and
  <a id="updating"></a>[updating it](installing.md#updating-on-android)
- <a id="on-windows"></a>[On Windows](installing.md#on-windows),
  <a id="updating-on-windows"></a>[updating it](installing.md#updating-on-windows), and
  <a id="removing-it-from-windows"></a>[removing it](installing.md#removing-it-from-windows)

## With adb, from a computer

```sh
adb install -r LinguaSRS-1.0.0.apk
```

Some devices, Samsung's among them, refuse an APK sent over adb
(`INSTALL_FAILED_VERIFICATION_FAILURE: Install not allowed`). Copy it to the device and open it
there instead.

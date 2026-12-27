# Building a release

Releases go on GitHub Releases: an Android APK and, from v1.1.0, a Windows zip (#483). Both are built on the maintainer's machine. No workflow builds Android yet, so the signing key never leaves that machine (#268).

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
flutter build apk --release --dart-define=GIT_DESCRIBE=$(git describe --tags --always --dirty) --dart-define=GIT_BRANCH=$(git branch --show-current)
```

Release builds don't include sync, so leave out `--dart-define-from-file=env.json` (see [using sync](sync-guide.md)).

`GIT_DESCRIBE` says which commit a build is from, and `GIT_BRANCH` which branch. *About* in Settings shows them after the version, as in `LinguaSRS 1.0.0 (v1.0.0-45-gb3cdd30 on main)`, unless the commit is that version's own tag, as on a release built from its tag. A build from the wrong commit or branch, or with uncommitted changes (`-dirty`), shows it there.

On a detached HEAD, such as a tag checked out, `git branch --show-current` prints nothing, and About shows the commit alone.

Pass it to builds you install yourself too. The `$(…)` works in Git Bash and PowerShell, not in `cmd`. Editors pass it from a file: the `lingua_srs (sync server …)` and `(logging …)` configurations for VS Code, Android Studio and IntelliJ, and the VS Code build tasks, first run `dart tool/git_describe.dart`, which writes both to `build/git_describe.json`, then build with `--dart-define-from-file=build/git_describe.json`. The plain `lingua_srs` configurations don't, so their builds show the version alone. CI's web demo builds pass it too, so the live demo's About shows the commit it was deployed from, on `main`. A pull request's run checks out a merge commit with no branch, so there the tool takes the pull request's branch from `GITHUB_HEAD_REF`. Publishing a release deploys the demo again (`web-demo.yml`), so once the release's tag exists, a demo built from that commit shows the version alone.

Before uploading, check the signature with `apksigner` from the Android SDK's `build-tools`:

```sh
apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk
```

Its SHA-256 digest must match the fingerprint recorded with the key backup.

Each release raises the version in `pubspec.yaml` (`1.0.1+2`: the number after `+` is the Android `versionCode`). Android won't install a lower `versionCode` over a higher one.

## Windows

The Windows build is an unsigned zip: no installer and no code-signing certificate. SmartScreen warns about it, much as Play Protect warns about the APK.

### What the build needs

GitHub's Windows runners come with all of this, so CI passes without it. A PC set up with only Flutter and Visual Studio doesn't. `flutter test` and `flutter test integration_test -d windows` need it too, not only the zip.

- **Flutter** on the stable channel, at least the version at the end of `pubspec.lock` (`sdks:`).
- **Visual Studio 2022** with the *Desktop development with C++* workload. Let an update of it finish before building: while it runs, the compiler and linker are missing.
- **Developer Mode** (Settings, System, For developers): `flutter pub get` links plugins with symlinks, which Windows allows only in it.
- **rustup** (`winget install Rustlang.Rustup`): super_clipboard's build hook, in super_native_extensions, downloads the Rust version its crate pins through rustup, then links the crate with Visual Studio's linker.
- **nuget.exe** on the `PATH` (`winget install Microsoft.NuGet`): flutter_tts's CMake stops without it.
- **nuget.org as a NuGet source**, in `%APPDATA%\NuGet\NuGet.Config`: flutter_tts and audioplayers_windows install packages from it.

### When the build fails

- *Building with plugins requires symlink support*: turn on Developer Mode.
- *Building native assets failed*, with `RustBuildRunner` in the trace: install rustup. With ``linker `link.exe` not found`` in the log, Visual Studio's C++ tools are missing, or an update of Visual Studio is still running.
- *nuget.exe not found. Please install it.*: install nuget.exe, then open a new terminal so the `PATH` has it.
- *Argument cannot be null or empty. Parameter name: primarySources*: NuGet has no package source. Under `<packageSources>` in `%APPDATA%\NuGet\NuGet.Config`, add `<add key="nuget.org" value="https://api.nuget.org/v3/index.json" protocolVersion="3" />`.
- *No CMAKE_CXX_COMPILER could be found*, with `LNK1104: cannot open file 'ucrtd.lib'` in `build\windows\x64\CMakeFiles\CMakeConfigureLog.yaml`: the registry value `KitsRoot10` in `HKLM\SOFTWARE\Microsoft\Windows Kits\Installed Roots` doesn't point at the Windows SDK, so MSBuild can't find the C runtime's libraries. It should be `C:\Program Files (x86)\Windows Kits\10\`. In PowerShell run as administrator: `Set-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows Kits\Installed Roots' -Name KitsRoot10 -Value 'C:\Program Files (x86)\Windows Kits\10\'`.
- *Flutter failed to read a file at* a path ending in `AndroidStudio…\.home`: Android Studio is still installing. Flutter looks for it on every build; build again once the install has finished.

### Building the zip

On Windows, set up as in [What the build needs](#what-the-build-needs), from the repository root in 64-bit PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File tool\package_windows.ps1
```

[`tool/package_windows.ps1`](https://github.com/patarapolw/lingua_srs/blob/main/tool/package_windows.ps1):

- runs `flutter clean` first, since icons added since the last build otherwise ship blank (#124);
- builds with `flutter build windows --release`, `GIT_DESCRIBE` and `GIT_BRANCH`, and never with `env.json`, since release builds leave sync out;
- copies `build\windows\x64\runner\Release` into a folder named `LinguaSRS`, with the Visual C++ runtime DLLs (`msvcp140.dll`, `vcruntime140.dll`, `vcruntime140_1.dll`), so the app starts on a PC that doesn't have the Visual C++ Redistributable;
- zips that folder as `build\windows\LinguaSRS-<version>-windows-x64.zip`, with the version from `pubspec.yaml`, and prints the zip's SHA-256.

Keep the name's `-windows-x64.zip` ending: the update check (#355) finds the Windows download on a release by it, and doesn't tell Windows users about a release without one. An Android-only release, v1.0.0 for one, is never offered on Windows.

Before uploading, unzip it into a new folder and start `lingua_srs.exe` from there. *About* in Settings should show the version alone, as a build from the release's tag does.

CI's `windows` job in `desktop.yml` runs the same script with `-NoClean` on PRs that change `windows/`, plugins or the script, only to check that the build and the packaging still work. The release's zip is the one built here, as the APK is.

### Publishing

Create the release as a draft, attach both the APK and the zip, then publish it. A release published before its files are attached is seen without them, and the update check then waits a day before asking again.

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

### On Windows

Windows 10 or 11, 64-bit. The lesson reader uses the WebView2 runtime, which Windows 11 and an up-to-date Windows 10 have.

1. Download `LinguaSRS-<version>-windows-x64.zip` from the release's page.
2. Unzip it: right-click, *Extract All*. The app doesn't run from inside the zip. Put the `LinguaSRS` folder where you keep apps, such as `%LOCALAPPDATA%\Programs`.
3. Start `lingua_srs.exe` in it. The first time, SmartScreen says *Windows protected your PC*: click *More info*, then *Run anyway*. Pin it to the Start menu or taskbar from its right-click menu, if you like.

### Updating on Windows

Close the app, then replace the `LinguaSRS` folder with the new zip's. Lessons and progress are kept: they aren't in that folder, but in `%APPDATA%\cc.polv\lingua.srs`, with caches such as downloaded speech under `%LOCALAPPDATA%`. SmartScreen may warn once more for the new version.

### Removing it from Windows

Delete the `LinguaSRS` folder. That leaves lessons and progress in `%APPDATA%\cc.polv\lingua.srs`, so a later copy finds them again; delete that folder too to remove everything, after a backup if you may want them back.

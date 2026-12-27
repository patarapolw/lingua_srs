# Installing and updating

LinguaSRS is on [GitHub Releases](https://github.com/patarapolw/lingua_srs/releases/latest), as an
APK for Android and a zip for Windows.

## On Android

1. Download the APK from the release's page.
2. Open it, from the browser's download notice or the file manager. The first time, Android asks to
   allow that app to install unknown apps: allow it.
3. Google Play Protect warns that it doesn't know the app, and may warn twice: tap *More details*,
   then *Install anyway*.

On a Samsung phone with Auto Blocker on (Settings, Security and privacy), the install is blocked
until Auto Blocker is turned off.

### Updating on Android

Download the new APK and open it: Android offers *Update*, without the Play Protect warning, and
lessons and progress are kept. Don't uninstall first; that deletes them.

If you build the app yourself, an APK that isn't signed with the release key can't update a released
app ([the release key](release.md#the-release-key)).

## On Windows

Windows 10 or 11, 64-bit. The lesson reader uses the WebView2 runtime, which Windows 11 and an
up-to-date Windows 10 have.

1. Download `LinguaSRS-<version>-windows-x64.zip` from the release's page.
2. Unzip it: right-click, *Extract All*. The app doesn't run from inside the zip. Put the
   `LinguaSRS` folder where you keep apps, such as `%LOCALAPPDATA%\Programs`.
3. Start `lingua_srs.exe` in it. The first time, SmartScreen says *Windows protected your PC*: click
   *More info*, then *Run anyway*. Pin it to the Start menu or taskbar from its right-click menu, if
   you like.

### Updating on Windows

Close the app, then replace the `LinguaSRS` folder with the new zip's. SmartScreen may warn once
more for the new version.

Lessons and progress are kept: they aren't in that folder, but in `%APPDATA%\cc.polv\lingua.srs`,
with caches such as downloaded speech under `%LOCALAPPDATA%`.

### Removing it from Windows

Delete the `LinguaSRS` folder. That leaves lessons and progress in `%APPDATA%\cc.polv\lingua.srs`,
so a later copy finds them again. Delete that folder too to remove everything, after a backup if you
may want them back.

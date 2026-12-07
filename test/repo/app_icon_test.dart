import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

/// The app icon is LinguaSRS's own, not Flutter's, on every platform, and
/// tool/app_icon/generate.py makes every file of it. These tests read the
/// files, which they cannot draw.
///
/// - Android: an adaptive icon (Android 8+) with a monochrome layer, so
///   Android 13+ can tint it as a themed icon, and bitmaps for older
///   launchers.
/// - iOS and macOS: a PNG of the right size for each slot of the asset
///   catalogue; iOS ones have no alpha channel, which the App Store refuses.
/// - Windows: an .ico that holds every size up to 256 px.

/// A PNG's width, height and colour type, from its IHDR chunk.
({int width, int height, int colorType}) _png(String path) {
  final data = ByteData.sublistView(File(path).readAsBytesSync());
  return (
    width: data.getUint32(16),
    height: data.getUint32(20),
    colorType: data.getUint8(25),
  );
}

/// Each file an Xcode AppIcon.appiconset lists, with its size in pixels.
Map<String, int> _assetCatalog(String folder) {
  final contents = jsonDecode(
    File('$folder/Contents.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  return {
    for (final image in (contents['images'] as List).cast<Map>())
      if (image['filename'] != null)
        image['filename'] as String:
            (double.parse((image['size'] as String).split('x').first) *
                    int.parse((image['scale'] as String).replaceAll('x', '')))
                .round(),
  };
}

void main() {
  group('Android', () {
    const res = 'android/app/src/main/res';

    test('the manifest uses the launcher icon', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      expect(manifest, contains('android:icon="@mipmap/ic_launcher"'));
    });

    test('the launcher icon is adaptive, with a monochrome layer', () {
      final icon = File('$res/mipmap-anydpi-v26/ic_launcher.xml')
          .readAsStringSync();
      expect(icon, contains('<adaptive-icon'));
      expect(
        icon,
        contains(
          '<background android:drawable="@color/ic_launcher_background"',
        ),
      );
      expect(
        icon,
        contains(
          '<foreground android:drawable="@drawable/ic_launcher_foreground"',
        ),
      );
      expect(
        icon,
        contains(
          '<monochrome android:drawable="@drawable/ic_launcher_monochrome"',
        ),
      );
      for (final layer in [
        'ic_launcher_foreground',
        'ic_launcher_monochrome',
      ]) {
        final vector = File('$res/drawable/$layer.xml').readAsStringSync();
        expect(vector, contains('android:viewportWidth="108"'), reason: layer);
        expect(vector, contains('android:pathData="M'), reason: layer);
      }
      expect(
        File('$res/values/ic_launcher_background.xml').readAsStringSync(),
        contains('<color name="ic_launcher_background">'),
      );
    });

    test('older launchers get a bitmap at every density', () {
      const sizes = {
        'mdpi': 48,
        'hdpi': 72,
        'xhdpi': 96,
        'xxhdpi': 144,
        'xxxhdpi': 192,
      };
      for (final MapEntry(key: density, value: size) in sizes.entries) {
        final png = _png('$res/mipmap-$density/ic_launcher.png');
        expect((png.width, png.height), (size, size), reason: density);
      }
    });
  });

  test('iOS has every icon size, with no alpha channel', () {
    const folder = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
    final files = _assetCatalog(folder);
    expect(files, isNotEmpty);
    for (final MapEntry(key: name, value: size) in files.entries) {
      final png = _png('$folder/$name');
      expect((png.width, png.height), (size, size), reason: name);
      // Colour type 2 is RGB; 6, RGBA, would be refused.
      expect(png.colorType, 2, reason: name);
    }
  });

  test('macOS has every icon size', () {
    const folder = 'macos/Runner/Assets.xcassets/AppIcon.appiconset';
    final files = _assetCatalog(folder);
    expect(files, isNotEmpty);
    for (final MapEntry(key: name, value: size) in files.entries) {
      final png = _png('$folder/$name');
      expect((png.width, png.height), (size, size), reason: name);
    }
  });

  test('the Windows icon holds every size up to 256 px', () {
    final data = ByteData.sublistView(
      File('windows/runner/resources/app_icon.ico').readAsBytesSync(),
    );
    // ICONDIR, then a 16-byte entry per image; a width byte of 0 means 256.
    final sizes = {
      for (var i = 0; i < data.getUint16(4, Endian.little); i++)
        data.getUint8(6 + 16 * i) == 0 ? 256 : data.getUint8(6 + 16 * i),
    };
    expect(sizes, containsAll([16, 24, 32, 48, 64, 128, 256]));
  });
}

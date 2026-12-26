@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/typeface_cache_web.dart';

@JS('window.flutterCanvasKit')
external JSObject? get _canvasKit;

void main() {
  late int decoded;
  late int cloned;
  late bool readable;

  JSObject typeface() {
    final object = JSObject();
    object['clone'] = () {
      cloned++;
      return typeface();
    }.toJS;
    return object;
  }

  JSObject factory() {
    final object = JSObject();
    final decode = (JSObject file) {
      decoded++;
      return readable ? typeface() : null;
    }.toJS;
    object['MakeTypefaceFromData'] = decode;
    object['MakeFreeTypeFaceFromData'] = decode;
    return object;
  }

  JSObject? make(JSObject factory, String name, JSAny file) =>
      factory.callMethod<JSObject?>(name.toJS, file);

  setUp(() {
    decoded = 0;
    cloned = 0;
    readable = true;
  });

  test('a font file is decoded once, however often it is registered', () {
    final fonts = factory();
    cacheTypefacesOf(fonts);
    final file = Uint8List(8);
    final handles = [
      // As the engine does: from the buffer first, then from the bytes.
      make(fonts, 'MakeFreeTypeFaceFromData', file.buffer.toJS),
      make(fonts, 'MakeTypefaceFromData', file.toJS),
      make(fonts, 'MakeTypefaceFromData', file.toJS),
    ];
    expect(decoded, 1);
    // One handle kept, and one for each later caller to delete.
    expect(cloned, 3);
    expect(handles, everyElement(isNotNull));

    make(fonts, 'MakeTypefaceFromData', Uint8List(8).toJS);
    expect(decoded, 2, reason: 'another file');
  });

  test('parts of one buffer are not taken for each other', () {
    final fonts = factory();
    cacheTypefacesOf(fonts);
    final files = Uint8List(8);
    make(
      fonts,
      'MakeTypefaceFromData',
      Uint8List.sublistView(files, 0, 4).toJS,
    );
    make(fonts, 'MakeTypefaceFromData', Uint8List.sublistView(files, 4).toJS);
    expect(decoded, 2);
  });

  test('a file that is no font is not kept', () {
    readable = false;
    final fonts = factory();
    cacheTypefacesOf(fonts);
    final file = Uint8List(8).toJS;
    expect(make(fonts, 'MakeTypefaceFromData', file), isNull);
    expect(make(fonts, 'MakeTypefaceFromData', file), isNull);
    expect(decoded, 2);
  });

  test('leaves a CanvasKit without these functions alone', () {
    final other = JSObject();
    cacheTypefacesOf(other);
    expect(other.has('MakeTypefaceFromData'), isFalse);
  });

  // Fails when a Flutter update renames what this replaces: without it the
  // demo would only get slow again.
  test("replaces the functions of Flutter's own CanvasKit", () {
    JSAny? decoder() =>
        (_canvasKit!['Typeface'] as JSObject)['MakeTypefaceFromData'];
    final before = decoder();
    expect(before.isA<JSFunction>(), isTrue);
    installTypefaceCache();
    expect(decoder().strictEquals(before).toDart, isFalse);
  });
}

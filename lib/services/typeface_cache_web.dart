import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';

/// Has CanvasKit, which draws the page, keep each font it decodes.
///
/// Whenever a font is added, Flutter's web engine registers every font it has
/// from the start, and CanvasKit decompresses each file again to do so. The
/// demo adds some fifty slices of the Noto fonts (`HanFonts`), one by one, so
/// that was over a thousand decodings, more than a second of every page load.
/// Here a file already decoded gives another handle to the same typeface.
///
/// It replaces two functions of CanvasKit's, which are not Flutter's API: if
/// a later version hasn't got them, it does nothing, and fonts load as slowly
/// as before.
void installTypefaceCache() {
  try {
    final factory = _canvasKit?['Typeface'];
    if (factory == null) return;
    cacheTypefacesOf(factory as JSObject);
  } catch (error) {
    debugPrint('Could not keep decoded fonts: $error');
  }
}

@JS('window.flutterCanvasKit')
external JSObject? get _canvasKit;

/// CanvasKit's functions that decode a font file: the engine calls the
/// second itself, and the first through `registerFont`.
const _decoders = ['MakeTypefaceFromData', 'MakeFreeTypeFaceFromData'];

/// Makes the decoders of [factory] (`CanvasKit.Typeface`) share what they
/// decoded, by the buffer the file is in. The buffers are the engine's own,
/// kept as long as the font is, and held weakly here.
@visibleForTesting
void cacheTypefacesOf(JSObject factory) {
  final decode = factory[_decoders.first];
  if (!decode.isA<JSFunction>() ||
      _decoders.any((name) => !factory[name].isA<JSFunction>())) {
    return;
  }
  final decoded = _WeakMap();

  JSObject? cached(JSObject file) {
    final buffer = _wholeBufferOf(file);
    final known = buffer == null ? null : decoded.get(buffer);
    // The caller deletes its handle when done, so it gets one of its own.
    if (known != null) return known.callMethod<JSObject>('clone'.toJS);
    final typeface = (decode as JSFunction).callAsFunction(factory, file);
    if (typeface == null) return null;
    final handle = typeface as JSObject;
    if (buffer != null && handle.has('clone')) {
      decoded.set(buffer, handle.callMethod<JSObject>('clone'.toJS));
    }
    return handle;
  }

  final replacement = cached.toJS;
  for (final name in _decoders) {
    factory[name] = replacement;
  }
}

/// The buffer [file] is, or fills as a `Uint8Array`; null for a view of part
/// of one, which the buffer doesn't tell from its other parts.
JSObject? _wholeBufferOf(JSObject file) {
  if (file.isA<JSArrayBuffer>()) return file;
  if (!file.isA<JSUint8Array>()) return null;
  final buffer = file['buffer'] as JSObject;
  final whole =
      (file['byteLength'] as JSNumber).toDartInt ==
      (buffer['byteLength'] as JSNumber).toDartInt;
  return whole ? buffer : null;
}

@JS('WeakMap')
extension type _WeakMap._(JSObject _) implements JSObject {
  external factory _WeakMap();
  external JSObject? get(JSObject key);
  external void set(JSObject key, JSObject value);
}

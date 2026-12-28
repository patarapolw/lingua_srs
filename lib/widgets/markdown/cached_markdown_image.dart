import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/http/lesson_media_url.dart';
import '../../services/storage/image_cache_service.dart';

/// A saved image, or the address of one that isn't saved, or neither when it
/// can't be reached.
typedef _Image = ({File? file, String? address});

/// An online image in Markdown, kept on disk by [ImageCacheService].
///
/// The saved copy is shown when there is one, the image is downloaded and
/// saved when there is not, and when that is not possible (offline, not a
/// picture, a URL the cache does not handle) it is shown from the network
/// like any other image. Either way it is fetched over HTTPS, also when the
/// URL says `http://` or its server redirects there.
class CachedMarkdownImage extends StatefulWidget {
  final String url;

  /// When set, the image fills the space it is given and is fitted this way,
  /// and the loading and broken states are centered in it.
  final BoxFit? fit;

  const CachedMarkdownImage({super.key, required this.url, this.fit});

  @override
  State<CachedMarkdownImage> createState() => _CachedMarkdownImageState();
}

class _CachedMarkdownImageState extends State<CachedMarkdownImage> {
  Future<_Image>? _image;

  /// The saved copy, else the address to show it from.
  static Future<_Image> _load(String url) async {
    final cache = ImageCacheService.instance;
    final file = await cache.fetch(url);
    if (file != null) return (file: file, address: null);
    return (file: null, address: await cache.networkAddress(url));
  }

  bool get _useCache => !kIsWeb && ImageCacheService.isCacheable(widget.url);

  @override
  void initState() {
    super.initState();
    _image = _useCache ? _load(widget.url) : null;
  }

  @override
  void didUpdateWidget(CachedMarkdownImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _image = _useCache ? _load(widget.url) : null;
    }
  }

  Widget _centered(Widget child) =>
      widget.fit == null ? child : Center(child: child);

  Widget _brokenImage() =>
      _centered(const Icon(Icons.broken_image_outlined, color: Colors.grey));

  Widget _fromNetwork(String url) => Image.network(
    url,
    // On the web, an image from a site that does not allow CORS cannot be
    // read by the app's renderer; the browser can still show it in an
    // <img> element.
    webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
    fit: widget.fit,
    width: widget.fit == null ? null : double.infinity,
    height: widget.fit == null ? null : double.infinity,
    errorBuilder: (context, error, stackTrace) => _brokenImage(),
  );

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) return _fromNetwork(lessonMediaUrl(widget.url));
    return FutureBuilder<_Image>(
      future: image,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _centered(
            const Padding(
              padding: EdgeInsets.all(8),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        final address = snapshot.data?.address;
        if (address != null) return _fromNetwork(address);
        final saved = snapshot.data?.file;
        if (saved == null) return _brokenImage();
        return Image.file(
          saved,
          fit: widget.fit,
          width: widget.fit == null ? null : double.infinity,
          height: widget.fit == null ? null : double.infinity,
          errorBuilder: (context, error, stackTrace) {
            // A saved copy that does not decode would stay broken forever.
            unawaited(ImageCacheService.instance.evict(widget.url));
            return _brokenImage();
          },
        );
      },
    );
  }
}

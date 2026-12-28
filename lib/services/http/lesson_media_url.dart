/// The address to fetch a lesson's audio or image [url] from: `https://` in
/// place of `http://`, so the file is never asked for unencrypted (#643).
/// Anything else (`https://`, `assets/…`, a path) is returned as it is.
///
/// A server without HTTPS isn't asked again over `http://`, a local one
/// included: its media fails to load. Use this only where a file is fetched.
/// The lesson keeps the link as written, and the caches keep files under it,
/// so copies saved from an `http://` link are still found.
String lessonMediaUrl(String url) {
  final trimmed = url.trim();
  final match = _http.firstMatch(trimmed);
  if (match == null) return url;
  // Port 80 is http's own; https has another (443), used when none is given.
  return 'https://${match[1]}${trimmed.substring(match.end)}';
}

/// `http://` and the host after it, without a `:80`.
final _http = RegExp(
  r'^http://([^/?#]*?)(?::80)?(?=[/?#]|$)',
  caseSensitive: false,
);

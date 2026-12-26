import 'package:web/web.dart' as web;

/// Shows [address], on the same site, in place of the page's own, without
/// loading it or adding a step to Back. Flutter's own history state is kept.
void replacePageAddress(Uri address) => web.window.history.replaceState(
  web.window.history.state,
  '',
  address.toString(),
);

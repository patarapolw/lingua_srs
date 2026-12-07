/// The web demo's card on the lesson list that links to the Android app
/// (#447), until it is closed.
library;

import 'package:material_ui/material_ui.dart';

import '../../services/web_demo.dart';

class WebDemoAppBanner extends StatefulWidget {
  const WebDemoAppBanner({super.key});

  @override
  State<WebDemoAppBanner> createState() => _WebDemoAppBannerState();
}

class _WebDemoAppBannerState extends State<WebDemoAppBanner> {
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    WebDemo.showAppLink().then((shown) {
      if (mounted && shown) setState(() => _shown = true);
    });
  }

  Future<void> _close() async {
    setState(() => _shown = false);
    await WebDemo.closeAppLink();
  }

  @override
  Widget build(BuildContext context) {
    if (!_shown) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Card(
        key: const ValueKey('web-demo-app-link'),
        margin: EdgeInsets.zero,
        color: colors.secondaryContainer,
        child: ListTile(
          contentPadding: const EdgeInsets.only(left: 16, right: 4),
          leading: Icon(Icons.android, color: colors.onSecondaryContainer),
          title: const Text(WebDemo.appLinkLabel),
          subtitle: const Text(WebDemo.appLinkDetail),
          onTap: WebDemo.openAndroidApp,
          trailing: IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Close',
            onPressed: _close,
          ),
        ),
      ),
    );
  }
}

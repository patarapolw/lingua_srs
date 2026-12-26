/// App entry point, MultiProvider, adaptive theming.
library;

import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'providers/app_provider.dart';
import 'services/audio/audio_service.dart';
import 'services/http/app_http_client.dart';
import 'services/monospace_font.dart';
import 'services/perf_log.dart';
import 'services/storage/coalescing_preferences_store.dart';
import 'services/storage/timed_preferences_store.dart';
import 'services/sync/sync_account_service.dart';
import 'services/sync/sync_pairing.dart';
import 'services/storage/web_preferences_store.dart';
import 'services/typeface_cache.dart';
import 'views/sync/pairing_confirmation.dart';
import 'widgets/adaptive_scaffold.dart';
import 'widgets/auto_backup_scheduler.dart';
import 'widgets/han_language_scope.dart';
import 'widgets/sync_scheduler.dart';

// The whole of main runs in runWithAppHttpClient's zone, so that Flutter's
// binding and runApp share it.
void main() => runWithAppHttpClient(_main);

void _main() {
  final started = Stopwatch()..start();
  WidgetsFlutterBinding.ensureInitialized();
  PerfLog.install(started);
  // Before anything reads preferences.
  CoalescingPreferencesStore.install();
  installWebPreferencesStore();
  // In front of the others, so it times them.
  TimedPreferencesStore.install();
  // Before any font is added after the app's own.
  installTypefaceCache();
  // Not waited for: code is drawn again when it arrives.
  unawaited(MonospaceFont.load());
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppProvider()),
        ChangeNotifierProvider(create: (_) => AudioService()),
      ],
      child: const LinguaSrsApp(),
    ),
  );
}

class LinguaSrsApp extends StatefulWidget {
  const LinguaSrsApp({super.key});

  @override
  State<LinguaSrsApp> createState() => _LinguaSrsAppState();
}

class _LinguaSrsAppState extends State<LinguaSrsApp> {
  ThemeMode _themeMode = ThemeMode.system;
  final _scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();
  final _navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<Uri>? _uriSubscription;
  String? _lastPairingLink;

  @override
  void initState() {
    super.initState();
    final appLinks = AppLinks();
    _uriSubscription = appLinks.uriLinkStream.listen(
      _handleIncomingUri,
      onError: (Object _) {},
    );
  }

  Future<void> _handleIncomingUri(Uri uri) async {
    if (uri.scheme != SyncPairing.scheme || uri.host != 'pair') return;
    final link = uri.toString();
    if (_lastPairingLink == link) return;
    _lastPairingLink = link;
    try {
      // The dialog needs the navigator, which is not there before the first
      // frame when the app was opened by the link.
      if (_navigatorKey.currentContext == null) {
        await WidgetsBinding.instance.endOfFrame;
      }
      final pairing = await SyncAccountService().redeemPairingLink(link);
      if (!mounted) return;
      final provider = context.read<AppProvider>();
      final dialogContext = _navigatorKey.currentContext;
      if (dialogContext == null || !dialogContext.mounted) return;
      final agreed = await confirmPairing(
        dialogContext,
        pairing,
        replacing: provider.syncPairing,
      );
      if (!agreed) {
        _scaffoldMessengerKey.currentState?.showSnackBar(
          const SnackBar(content: Text('Pairing cancelled.')),
        );
        return;
      }
      await provider.setSyncPairing(pairing);
      _scaffoldMessengerKey.currentState?.showSnackBar(
        const SnackBar(content: Text('Signed in to sync.')),
      );
    } catch (error) {
      _lastPairingLink = null;
      if (!mounted) return;
      _scaffoldMessengerKey.currentState?.showSnackBar(
        SnackBar(content: Text('Could not use pairing link: $error')),
      );
    }
  }

  @override
  void dispose() {
    _uriSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const seedColor = Color(0xFF3F51B5); // Indigo accent

    return MaterialApp(
      scaffoldMessengerKey: _scaffoldMessengerKey,
      navigatorKey: _navigatorKey,
      title: 'LinguaSRS - Language Learning Flashcards',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      // The language shown draws its Han characters with its own shapes,
      // on every screen and dialog (#474).
      builder: (context, child) => HanLanguageScope(
        language: context.select<AppProvider, String?>(
          (provider) => provider.activeLanguage,
        ),
        child: child!,
      ),
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seedColor,
          brightness: Brightness.light,
        ),
        cardTheme: CardThemeData(
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seedColor,
          brightness: Brightness.dark,
        ),
        cardTheme: CardThemeData(
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
        ),
      ),
      home: Builder(
        builder: (context) {
          final isDark = _isDark(context);
          final provider = context.read<AppProvider>();
          return SyncScheduler(
            changes: provider,
            canSync: () => !provider.isLoading && provider.syncPairing != null,
            hasChanges: () async =>
                (await provider.trackSyncChanges()).isNotEmpty,
            sync: provider.syncNow,
            shouldRetry: () => provider.syncShouldRetry,
            child: AutoBackupScheduler(
              changes: provider,
              isLoaded: () => !provider.isLoading,
              backup: provider.autoBackup,
              child: AdaptiveScaffold(
                isDarkMode: isDark,
                onToggleTheme: () => setState(() {
                  _themeMode = isDark ? ThemeMode.light : ThemeMode.dark;
                }),
              ),
            ),
          );
        },
      ),
    );
  }

  // In system mode, the effective brightness follows the device setting.
  bool _isDark(BuildContext context) => switch (_themeMode) {
    ThemeMode.dark => true,
    ThemeMode.light => false,
    ThemeMode.system =>
      MediaQuery.platformBrightnessOf(context) == Brightness.dark,
  };
}

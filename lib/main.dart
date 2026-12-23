import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'core/router/app_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/database/artha_local_db.dart';
import 'core/security/secure_storage_service.dart';
import 'core/services/offline_cache_service.dart';
import 'features/auth/widgets/biometric_lock_overlay.dart';
import 'features/auth/widgets/app_switcher_privacy_veil.dart';
import 'core/services/notification_service.dart';
import 'core/services/recurring_processor_service.dart';
import 'core/widgets/auto_logout_overlay.dart';
import 'core/services/shortcuts_service.dart';
import 'core/services/entitlement_service.dart';
import 'core/services/sentry_service.dart';
import 'core/services/widget_service.dart';
import 'core/services/widget_sync_helper.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load .env file first
  try {
    await dotenv.load(fileName: '.env');
  } catch (_) {
    // Fall back to dart-define if .env is not found
  }

  // Clean up variables (dart-define-from-file leaves literal quotes in the string)
  final bool isEnvLoaded = dotenv.isInitialized;
  final supabaseUrl = ((isEnvLoaded ? dotenv.env['SUPABASE_URL'] : null) ?? const String.fromEnvironment('SUPABASE_URL')).replaceAll('"', '').trim();
  final supabaseAnonKey = ((isEnvLoaded ? dotenv.env['SUPABASE_ANON_KEY'] : null) ?? const String.fromEnvironment('SUPABASE_ANON_KEY')).replaceAll('"', '').trim();
  final sentryDsn = ((isEnvLoaded ? dotenv.env['SENTRY_DSN'] : null) ?? const String.fromEnvironment('SENTRY_DSN')).replaceAll('"', '').trim();

  final prefs = await SharedPreferences.getInstance();

  // Store Supabase session in Keystore/Keychain, migrating existing session
  // from SharedPreferences so users stay signed in across the upgrade.
  final projectRef = Uri.tryParse(supabaseUrl)?.host.split('.').first ?? 'artha';
  final sessionKey = 'sb-$projectRef-auth-token';
  final secureSessionStorage = SecureSupabaseLocalStorage(
    persistSessionKey: sessionKey,
    legacyPrefs: prefs,
  );

  // Initialise Supabase
  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabaseAnonKey,
    authOptions: FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce, // recommended for mobile
      localStorage: secureSessionStorage,
    ),
  );

  // Initialize notifications
  await NotificationService().init();

  // Initialize entitlement service (scaffolding)
  await EntitlementService().init(Supabase.instance.client);

  // Open SQLCipher-encrypted local DB on Android/iOS with Keystore/Keychain key
  final ArthaLocalDb localDb;
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    final dbKey = await const SecureDatabaseKeyStore().getOrCreateKey();
    localDb = await ArthaLocalDb.openEncrypted(password: dbKey);
  } else {
    localDb = await ArthaLocalDb.open();
  }
  final offlineCache = OfflineCacheService(prefs, localDb);
  await offlineCache.initAndWarm(
    Supabase.instance.client.auth.currentUser?.id,
  );

  if (sentryDsn.isNotEmpty) {
    await SentryFlutter.init(
      (options) {
        options.dsn = sentryDsn;
        options.tracesSampleRate = 0.1; // 10% of transactions for performance
        options.beforeSend = SentryService.beforeSend;
        // Never capture screenshots or view hierarchies (may show financial data)
        options.attachScreenshot = false;
      },
      appRunner: () => _runApp(prefs, localDb, offlineCache),
    );
  } else {
    // Sentry disabled — run app directly
    _runApp(prefs, localDb, offlineCache);
  }
}

void _runApp(
  SharedPreferences prefs,
  ArthaLocalDb localDb,
  OfflineCacheService offlineCache,
) {
  // Fallback to Sentryless run if disabled or missing DSN
  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        arthaLocalDbProvider.overrideWithValue(localDb),
        offlineCacheServiceProvider.overrideWithValue(offlineCache),
      ],
      child: const ArthaApp(),
    ),
  );
}

class ArthaApp extends ConsumerStatefulWidget {
  const ArthaApp({super.key});

  @override
  ConsumerState<ArthaApp> createState() => _ArthaAppState();
}

class _ArthaAppState extends ConsumerState<ArthaApp> {
  late final StreamSubscription<AuthState> _authSub;

  @override
  void initState() {
    super.initState();
    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      if (data.event == AuthChangeEvent.passwordRecovery) {
        ref.read(appRouterProvider).go('/update-password');
      } else if (data.event == AuthChangeEvent.signedIn || data.event == AuthChangeEvent.initialSession) {
        if (data.session != null) {
          unawaited(ref.read(offlineCacheServiceProvider).initAndWarm(data.session!.user.id));
          ref.read(recurringProcessorProvider).processAll();
          unawaited(refreshWidgetsFromRepo(ref));
        }
      }
    });

    // Initialize app shortcuts & home screen widget actions
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ShortcutsService.init(ref.read(appRouterProvider));
      WidgetService.init((uri) {
        if (uri == null) return;
        final router = ref.read(appRouterProvider);
        final uriStr = uri.toString();
        if (uri.scheme == 'artha' || uriStr.contains('add-expense') || uriStr.contains('insights') || uriStr.contains('ledger')) {
          if (uri.host == 'add-expense' || uriStr.contains('add-expense')) {
            router.push(AppRoutes.addExpense);
          } else if (uri.host == 'insights' || uriStr.contains('insights')) {
            router.go(AppRoutes.analytics);
          } else if (uriStr.contains('add-entry')) {
            router.push(AppRoutes.ledgerAddEntry);
          } else if (uri.host == 'ledger' || uriStr.contains('ledger')) {
            router.push(AppRoutes.ledger);
          } else {
            router.go(AppRoutes.home);
          }
        }
      });
      NotificationService().checkColdStartDeepLink(ref);
      NotificationService().calculateAndScheduleWeeklyDigest(ref);
      NotificationService().rescheduleAll(ref);
    });
  }

  @override
  void dispose() {
    _authSub.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: 'Artha',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.buildTheme(brightness: Brightness.light),
      darkTheme: AppTheme.buildTheme(
        brightness: Brightness.dark,
        isOled: ref.watch(oledModeProvider),
      ),
      themeMode: ref.watch(themeProvider),
      routerConfig: router,
      builder: (context, child) {
        return AppSwitcherPrivacyVeil(
          child: AutoLogoutOverlay(
            child: BiometricLockOverlay(
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
      },
    );
  }
}

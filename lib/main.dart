import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'core/bootstrap/startup_guard.dart';
import 'core/errors/app_error.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'core/router/app_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/database/artha_local_db.dart';
import 'core/providers/app_lock_provider.dart';
import 'core/providers/locale_provider.dart';
import 'core/security/secure_storage_service.dart';
import 'core/services/offline_cache_service.dart';
import 'core/services/share_inbox_service.dart';
import 'features/auth/widgets/biometric_lock_overlay.dart';
import 'features/auth/widgets/app_switcher_privacy_veil.dart';
import 'features/demo/demo_mode_service.dart';
import 'features/demo/widgets/demo_mode_banner.dart';
import 'l10n/app_localizations.dart';
import 'core/services/notification_service.dart';
import 'core/services/recurring_processor_service.dart';
import 'core/widgets/auto_logout_overlay.dart';
import 'core/services/shortcuts_service.dart';
import 'core/services/entitlement_service.dart';
import 'core/services/sentry_service.dart';
import 'core/services/widget_service.dart';
import 'core/services/widget_sync_helper.dart';

bool _supabaseInitialized = false;
bool _sentryInitialized = false;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _bootstrapAndRun();
}

Future<void> _bootstrapAndRun() async {
  // Load .env file first
  try {
    await dotenv.load(fileName: '.env');
  } catch (e, st) {
    // Fall back to dart-define if .env is not found
    reportNonFatal(e, st, 'startup.dotenv');
  }

  // Clean up variables (dart-define-from-file leaves literal quotes in the string)
  final bool isEnvLoaded = dotenv.isInitialized;
  final supabaseUrl = ((isEnvLoaded ? dotenv.env['SUPABASE_URL'] : null) ??
          const String.fromEnvironment('SUPABASE_URL'))
      .replaceAll('"', '')
      .trim();
  final supabaseAnonKey =
      ((isEnvLoaded ? dotenv.env['SUPABASE_ANON_KEY'] : null) ??
              const String.fromEnvironment('SUPABASE_ANON_KEY'))
          .replaceAll('"', '')
          .trim();
  final sentryDsn = ((isEnvLoaded ? dotenv.env['SENTRY_DSN'] : null) ??
          const String.fromEnvironment('SENTRY_DSN'))
      .replaceAll('"', '')
      .trim();

  late final ({
    SharedPreferences prefs,
    ArthaLocalDb localDb,
    OfflineCacheService offlineCache,
  }) store;

  try {
    store = await runStartupSequence(
      supabaseUrl: supabaseUrl,
      supabaseAnonKey: supabaseAnonKey,
      initializeSupabase: () async {
        if (_supabaseInitialized) return;
        final prefs = await SharedPreferences.getInstance();
        // Store Supabase session in Keystore/Keychain, migrating existing session
        // from SharedPreferences so users stay signed in across the upgrade.
        final projectRef =
            Uri.tryParse(supabaseUrl)?.host.split('.').first ?? 'artha';
        final sessionKey = 'sb-$projectRef-auth-token';
        final secureSessionStorage = SecureSupabaseLocalStorage(
          persistSessionKey: sessionKey,
          legacyPrefs: prefs,
        );

        await Supabase.initialize(
          url: supabaseUrl,
          publishableKey: supabaseAnonKey,
          authOptions: FlutterAuthClientOptions(
            authFlowType: AuthFlowType.pkce, // recommended for mobile
            localStorage: secureSessionStorage,
          ),
        );
        _supabaseInitialized = true;
      },
      initializeNotifications: () => NotificationService().init(),
      initializeEntitlements: () =>
          EntitlementService().init(Supabase.instance.client),
      openLocalStore: () async {
        final prefs = await SharedPreferences.getInstance();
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
        return (
          prefs: prefs,
          localDb: localDb,
          offlineCache: offlineCache,
        );
      },
      onNonFatal: reportNonFatal,
    );
  } on StartupFailure catch (failure) {
    runApp(
      StartupErrorApp(
        failure: failure,
        onRetry: _bootstrapAndRun,
      ),
    );
    return;
  }

  if (sentryDsn.isNotEmpty && !_sentryInitialized) {
    _sentryInitialized = true;
    await SentryFlutter.init(
      (options) {
        options.dsn = sentryDsn;
        options.tracesSampleRate = 0.1; // 10% of transactions for performance
        options.beforeSend = SentryService.beforeSend;
        // Never capture screenshots or view hierarchies (may show financial data)
        options.attachScreenshot = false;
      },
      appRunner: () => _runApp(store.prefs, store.localDb, store.offlineCache),
    );
  } else {
    // Sentry disabled — run app directly
    _runApp(store.prefs, store.localDb, store.offlineCache);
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
        if (data.session != null && !ref.read(demoModeActiveProvider)) {
          final mfaLevel = Supabase.instance.client.auth.mfa
              .getAuthenticatorAssuranceLevel();
          final requiresMfa =
              mfaLevel.nextLevel == AuthenticatorAssuranceLevels.aal2 &&
                  mfaLevel.currentLevel != AuthenticatorAssuranceLevels.aal2;
          if (!requiresMfa) {
            unawaited(ref.read(offlineCacheServiceProvider).initAndWarm(data.session!.user.id));
            ref.read(recurringProcessorProvider).processAll();
            unawaited(refreshWidgetsFromRepo(ref));
            _flushPendingSharedItem();
          }
        }
      }
    });

    ref.listenManual<bool>(appLockedProvider, (prev, locked) {
      if (prev == true && !locked) {
        _flushPendingSharedItem();
      }
    });

    // Initialize app shortcuts, Share-to-Artha & home screen widget actions
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        ShortcutsService.init(ref.read(appRouterProvider));
      } catch (e, st) {
        reportNonFatal(e, st, 'startup.shortcuts');
      }
      ShareInboxService.init(_handleIncomingShare);
      WidgetService.init((uri) {
        if (uri == null || ref.read(demoModeActiveProvider)) return;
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
      if (!ref.read(demoModeActiveProvider)) {
        NotificationService().checkColdStartDeepLink(ref);
        NotificationService().calculateAndScheduleWeeklyDigest(ref);
        NotificationService().rescheduleAll(ref);
      }
    });
  }

  void _handleIncomingShare(SharedInboxItem item) {
    final isLocked = ref.read(appLockedProvider);
    final hasSession = Supabase.instance.client.auth.currentSession != null;
    final isDemo = ref.read(demoModeActiveProvider);
    if (isLocked || (!hasSession && !isDemo)) {
      ref.read(pendingSharedItemProvider.notifier).state = item;
      return;
    }
    ref.read(appRouterProvider).push(AppRoutes.shareReview, extra: item);
  }

  void _flushPendingSharedItem() {
    final pending = ref.read(pendingSharedItemProvider);
    if (pending == null) return;
    if (ref.read(appLockedProvider)) return;
    final hasSession = Supabase.instance.client.auth.currentSession != null;
    if (!hasSession && !ref.read(demoModeActiveProvider)) return;
    ref.read(pendingSharedItemProvider.notifier).state = null;
    ref.read(appRouterProvider).push(AppRoutes.shareReview, extra: pending);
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
      locale: ref.watch(localeProvider),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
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
              child: Column(
                children: [
                  const DemoModeBanner(),
                  Expanded(child: child ?? const SizedBox.shrink()),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

import 'package:flutter/material.dart';

/// User-safe error raised when a required startup step fails before the main
/// app widget tree can be mounted.
class StartupFailure implements Exception {
  final String stage;
  final String title;
  final String message;

  const StartupFailure({
    required this.stage,
    required this.title,
    required this.message,
  });

  @override
  String toString() => 'StartupFailure($stage): $title';
}

typedef NonFatalStartupHandler = void Function(
  Object error,
  StackTrace stackTrace,
  String context,
);

/// Validates Supabase connection config without echoing any URL or key value.
void validateSupabaseConfig({
  required String url,
  required String anonKey,
}) {
  final trimmedUrl = url.trim();
  final trimmedKey = anonKey.trim();
  final uri = Uri.tryParse(trimmedUrl);
  final hasValidScheme = uri != null &&
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host.isNotEmpty;

  if (!hasValidScheme || trimmedKey.isEmpty) {
    throw const StartupFailure(
      stage: 'config',
      title: 'App Configuration Missing',
      message:
          'Artha could not load its server configuration. '
          'Please reinstall the latest build or contact support.',
    );
  }
}

/// Executes startup initialization steps in order so missing configuration,
/// notification plugin issues, or database/storage failures never cause an
/// unhandled crash-loop before `runApp()`.
///
/// Notification and entitlement errors degrade gracefully via [onNonFatal].
Future<T> runStartupSequence<T>({
  required String supabaseUrl,
  required String supabaseAnonKey,
  required Future<void> Function() initializeSupabase,
  required Future<void> Function() initializeNotifications,
  required Future<void> Function() initializeEntitlements,
  required Future<T> Function() openLocalStore,
  required NonFatalStartupHandler onNonFatal,
}) async {
  validateSupabaseConfig(url: supabaseUrl, anonKey: supabaseAnonKey);

  try {
    await initializeSupabase();
  } catch (e, st) {
    onNonFatal(e, st, 'startup.supabase');
    throw const StartupFailure(
      stage: 'supabase',
      title: 'Unable to Initialize Service',
      message:
          'Artha could not finish initializing authentication services. '
          'Please try again.',
    );
  }

  try {
    await initializeNotifications();
  } catch (e, st) {
    onNonFatal(e, st, 'startup.notifications');
  }

  try {
    await initializeEntitlements();
  } catch (e, st) {
    onNonFatal(e, st, 'startup.entitlements');
  }

  try {
    return await openLocalStore();
  } catch (e, st) {
    onNonFatal(e, st, 'startup.local_store');
    throw const StartupFailure(
      stage: 'local_store',
      title: 'Unable to Open Local Storage',
      message:
          'Artha could not open your encrypted local database. '
          'Your saved data has not been deleted. Please tap Retry.',
    );
  }
}

/// Self-contained fallback UI displayed if startup initialization fails before
/// the main app can mount. Requires no Riverpod, database, or theme extensions.
class StartupErrorApp extends StatefulWidget {
  final StartupFailure failure;
  final Future<void> Function() onRetry;

  const StartupErrorApp({
    super.key,
    required this.failure,
    required this.onRetry,
  });

  @override
  State<StartupErrorApp> createState() => _StartupErrorAppState();
}

class _StartupErrorAppState extends State<StartupErrorApp> {
  bool _retrying = false;

  Future<void> _handleRetry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    try {
      await widget.onRetry();
    } finally {
      if (mounted) {
        setState(() => _retrying = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Artha',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: Scaffold(
        backgroundColor: const Color(0xFF0E0D16),
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 56,
                      color: Color(0xFFFF8A80),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      widget.failure.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      widget.failure.message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 15,
                        height: 1.45,
                        color: Color(0xFFC4C2D4),
                      ),
                    ),
                    const SizedBox(height: 28),
                    FilledButton.icon(
                      onPressed: _retrying ? null : _handleRetry,
                      icon: _retrying
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded),
                      label: Text(_retrying ? 'Retrying...' : 'Retry'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

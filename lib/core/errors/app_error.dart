import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/offline_cache_service.dart';
import '../services/sentry_service.dart';
import '../services/sync_helpers.dart';

/// Consistent error hierarchy separating transient network issues, auth
/// failures, storage errors, conflicts, and unexpected bugs.
sealed class AppError implements Exception {
  final String userMessage;
  final Object? cause;
  final bool shouldReport;

  const AppError(
    this.userMessage, {
    this.cause,
    this.shouldReport = false,
  });

  @override
  String toString() => userMessage;
}

final class NetworkError extends AppError {
  const NetworkError([
    super.userMessage =
        'No internet connection. Your changes stay safely saved on this device.',
    Object? cause,
  ]) : super(cause: cause, shouldReport: false);
}

final class AuthError extends AppError {
  const AuthError([
    super.userMessage = 'Your session expired. Please sign in again.',
    Object? cause,
  ]) : super(cause: cause, shouldReport: false);
}

final class StorageError extends AppError {
  const StorageError([
    super.userMessage =
        'Could not save data on this device. Please free storage and try again.',
    Object? cause,
  ]) : super(cause: cause, shouldReport: true);
}

final class ConflictError extends AppError {
  const ConflictError(
    super.userMessage, {
    super.cause,
  }) : super(shouldReport: false);
}

final class ValidationError extends AppError {
  const ValidationError(super.userMessage) : super(shouldReport: false);
}

final class UnexpectedError extends AppError {
  const UnexpectedError([
    super.userMessage = 'Something went wrong. Please try again.',
    Object? cause,
  ]) : super(cause: cause, shouldReport: true);
}

/// Converts any thrown exception into a typed [AppError] with a safe
/// user-facing message (never exposing raw SQL, stack traces, or tokens).
AppError classifyAppError(Object error) {
  if (error is AppError) return error;
  if (error is OfflineQueueException) {
    return StorageError(error.message, error);
  }
  if (error is SyncConflictException) {
    return ConflictError(error.message, cause: error);
  }
  if (error is SocketException ||
      error is TimeoutException ||
      isNetworkError(error)) {
    return NetworkError(
      'No internet connection. Your changes stay safely saved on this device.',
      error,
    );
  }
  if (isAuthExpiredError(error)) {
    return AuthError(
      'Your session expired. Please sign in again.',
      error,
    );
  }
  if (error is AuthException) {
    return AuthError('Authentication failed. Please sign in again.', error);
  }
  if (error is FormatException) {
    return ValidationError(error.message);
  }
  return UnexpectedError('Something went wrong. Please try again.', error);
}

/// Classifies [error] and forwards reportable failures to scrubbed Sentry
/// reporting. Never logs raw financial payloads, notes, or tokens.
Future<AppError> handleAndReportError(
  Object error,
  StackTrace? stackTrace, {
  String? context,
}) async {
  final classified = classifyAppError(error);
  if (classified.shouldReport) {
    await SentryService.captureException(
      error,
      stackTrace,
      hint: context,
    );
  }
  return classified;
}

/// Logs a non-fatal diagnostic without sensitive data and reports it in release
/// builds via scrubbed Sentry reporting.
void reportNonFatal(
  Object error,
  StackTrace? stackTrace,
  String context,
) {
  debugPrint('[$context] ${error.runtimeType}');
  unawaited(
    SentryService.captureException(error, stackTrace, hint: context),
  );
}

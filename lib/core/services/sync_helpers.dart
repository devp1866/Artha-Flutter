import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Conflict categories surfaced when two devices edit or delete the same row.
enum SyncConflictKind {
  staleEdit,
  deletedRemotely,
}

class SyncConflictException implements Exception {
  final SyncConflictKind kind;
  final String message;

  const SyncConflictException(this.kind, this.message);

  @override
  String toString() => message;
}

String conflictUserMessage(SyncConflictKind kind) => switch (kind) {
      SyncConflictKind.staleEdit =>
        'Edited on another device — kept the newer server version for review.',
      SyncConflictKind.deletedRemotely =>
        'Deleted on another device — your local edit was saved for review instead of re-adding it.',
    };

/// Returns true when [error] represents a transient connectivity or timeout issue
/// (items stay in the pending queue rather than moving to Failed).
bool isNetworkError(Object error) {
  if (error is SocketException || error is TimeoutException) return true;
  final msg = error.toString().toLowerCase();
  return msg.contains('socket') ||
      msg.contains('clientexception') ||
      msg.contains('failed host lookup') ||
      msg.contains('connection reset') ||
      msg.contains('network is unreachable') ||
      msg.contains('timeout');
}

/// Returns true when [error] indicates an expired or missing JWT session that
/// should trigger a single `refreshSession()` retry rather than failing the item.
bool isAuthExpiredError(Object error) {
  if (error is AuthException) {
    final lower = error.message.toLowerCase();
    return lower.contains('jwt') ||
        lower.contains('expired') ||
        lower.contains('invalid token') ||
        lower.contains('unauthorized');
  }
  if (error is PostgrestException) {
    final code = error.code?.toUpperCase() ?? '';
    final msg = error.message.toLowerCase();
    return code == 'PGRST301' ||
        code == '401' ||
        msg.contains('jwt expired') ||
        msg.contains('invalid jwt') ||
        msg.contains('not_authenticated');
  }
  final msg = error.toString().toLowerCase();
  return msg.contains('jwt expired') ||
      msg.contains('pgrst301') ||
      msg.contains('invalid jwt');
}

/// Returns true when a Postgres RPC function has not been deployed yet so
/// callers can fall back safely during phased rollouts.
bool isRpcMissingError(Object error) {
  if (error is PostgrestException) {
    final code = error.code?.toUpperCase() ?? '';
    final msg = error.message.toLowerCase();
    return code == 'PGRST202' ||
        code == '42883' ||
        (msg.contains('could not find the function') &&
            msg.contains('save_expense_with_tags'));
  }
  return false;
}

/// Maps a server-side conflict error into a [SyncConflictKind], or `null`.
SyncConflictKind? classifySyncConflict(Object error) {
  if (error is SyncConflictException) return error.kind;
  if (error is PostgrestException) {
    final code = error.code?.toUpperCase() ?? '';
    final msg = error.message.toUpperCase();
    if (code == '40001' || msg.contains('CONFLICT_STALE')) {
      return SyncConflictKind.staleEdit;
    }
    if (code == 'P0002' || msg.contains('CONFLICT_DELETED')) {
      return SyncConflictKind.deletedRemotely;
    }
  }
  return null;
}

/// Compares a server `updated_at` ISO timestamp against a queued edit's
/// `base_updated_at` timestamp. Returns `true` when the server row is newer.
bool isServerRowNewer({
  required String? serverUpdatedAt,
  required String? baseUpdatedAt,
}) {
  if (serverUpdatedAt == null || baseUpdatedAt == null) return false;
  final serverTs = DateTime.tryParse(serverUpdatedAt)?.toUtc();
  final baseTs = DateTime.tryParse(baseUpdatedAt)?.toUtc();
  if (serverTs == null || baseTs == null) {
    return serverUpdatedAt.compareTo(baseUpdatedAt) > 0;
  }
  return serverTs.isAfter(baseTs);
}

/// Converts a raw dynamic tag list from a queued expense payload into UUID strings.
List<String> extractTagIdsFromPayload(Map<String, dynamic> payload) {
  final tags = payload['tags'] as List?;
  if (tags == null || tags.isEmpty) return const [];
  final ids = <String>[];
  for (final t in tags) {
    if (t is Map && t['id'] is String) {
      final id = (t['id'] as String).trim();
      if (id.isNotEmpty) ids.add(id);
    } else if (t is String && t.trim().isNotEmpty) {
      ids.add(t.trim());
    }
  }
  return ids.toSet().toList();
}

part of 'offline_cache_service.dart';

({List<OfflineMutation> queue, List<String> removedIds}) _coalesceOfflineQueue(
  List<OfflineMutation> existing,
  OfflineMutation incoming,
) {
  final removedIds = <String>[];
  final next = <OfflineMutation>[];
  var effective = incoming;

  String? entityId(OfflineMutation m) => m.payload['id'] as String?;

  bool sameUser(OfflineMutation m) => m.userId == incoming.userId;

  Map<String, dynamic> preserveBaseUpdatedAt(
    Map<String, dynamic> prev,
    Map<String, dynamic> curr,
  ) {
    final merged = Map<String, dynamic>.from(curr);
    if (prev.containsKey('base_updated_at') && prev['base_updated_at'] != null) {
      merged['base_updated_at'] = prev['base_updated_at'];
    } else if (prev.containsKey('updated_at') &&
        prev['updated_at'] != null &&
        !merged.containsKey('base_updated_at')) {
      merged['base_updated_at'] = prev['updated_at'];
    }
    return merged;
  }

  final incomingId = entityId(incoming);
  final incomingPersonId = incoming.payload['personId'] as String?;

  for (final m in existing) {
    if (!sameUser(m) || m.id == incoming.id) {
      if (m.id == incoming.id) {
        removedIds.add(m.id);
        continue;
      }
      next.add(m);
      continue;
    }

    final mId = entityId(m);
    var drop = false;

    switch (incoming.action) {
      case OfflineAction.deleteExpense:
        if (incomingId != null &&
            mId == incomingId &&
            (m.action == OfflineAction.insertExpense ||
                m.action == OfflineAction.updateExpense ||
                m.action == OfflineAction.deleteExpense)) {
          drop = true;
        }
        break;
      case OfflineAction.updateExpense:
        if (incomingId != null && mId == incomingId) {
          if (m.action == OfflineAction.insertExpense) {
            effective = OfflineMutation(
              id: incoming.id,
              userId: incoming.userId,
              action: OfflineAction.insertExpense,
              payload: Map<String, dynamic>.from(incoming.payload)
                ..remove('base_updated_at'),
              createdAt: m.createdAt,
            );
            drop = true;
          } else if (m.action == OfflineAction.updateExpense) {
            effective = OfflineMutation(
              id: incoming.id,
              userId: incoming.userId,
              action: OfflineAction.updateExpense,
              payload: preserveBaseUpdatedAt(m.payload, effective.payload),
              createdAt: incoming.createdAt,
            );
            drop = true;
          }
        }
        break;
      case OfflineAction.insertExpense:
        if (incomingId != null &&
            mId == incomingId &&
            (m.action == OfflineAction.insertExpense ||
                m.action == OfflineAction.updateExpense)) {
          drop = true;
        }
        break;

      case OfflineAction.deleteLedgerEntry:
        if (incomingId != null &&
            mId == incomingId &&
            (m.action == OfflineAction.insertLedgerEntry ||
                m.action == OfflineAction.updateLedgerEntry ||
                m.action == OfflineAction.settleLedgerEntry ||
                m.action == OfflineAction.deleteLedgerEntry)) {
          drop = true;
        }
        break;
      case OfflineAction.updateLedgerEntry:
        if (incomingId != null && mId == incomingId) {
          if (m.action == OfflineAction.insertLedgerEntry) {
            effective = OfflineMutation(
              id: incoming.id,
              userId: incoming.userId,
              action: OfflineAction.insertLedgerEntry,
              payload: Map<String, dynamic>.from(incoming.payload)
                ..remove('base_updated_at'),
              createdAt: m.createdAt,
            );
            drop = true;
          } else if (m.action == OfflineAction.updateLedgerEntry) {
            effective = OfflineMutation(
              id: incoming.id,
              userId: incoming.userId,
              action: OfflineAction.updateLedgerEntry,
              payload: preserveBaseUpdatedAt(m.payload, effective.payload),
              createdAt: incoming.createdAt,
            );
            drop = true;
          } else if (m.action == OfflineAction.settleLedgerEntry) {
            drop = true;
          }
        }
        break;
      case OfflineAction.settleLedgerEntry:
        if (incomingId != null && mId == incomingId) {
          final isSettled = incoming.payload['isSettled'] as bool? ?? true;
          if (m.action == OfflineAction.insertLedgerEntry ||
              m.action == OfflineAction.updateLedgerEntry) {
            final mergedPayload = Map<String, dynamic>.from(m.payload)
              ..['is_settled'] = isSettled;
            effective = OfflineMutation(
              id: incoming.id,
              userId: incoming.userId,
              action: m.action,
              payload: mergedPayload,
              createdAt: m.createdAt,
            );
            drop = true;
          } else if (m.action == OfflineAction.settleLedgerEntry) {
            effective = OfflineMutation(
              id: incoming.id,
              userId: incoming.userId,
              action: OfflineAction.settleLedgerEntry,
              payload: preserveBaseUpdatedAt(m.payload, effective.payload),
              createdAt: incoming.createdAt,
            );
            drop = true;
          }
        }
        break;
      case OfflineAction.settleAllLedgerEntriesForPerson:
        if (incomingPersonId != null &&
            m.action == OfflineAction.settleAllLedgerEntriesForPerson &&
            m.payload['personId'] == incomingPersonId) {
          drop = true;
        }
        break;
      case OfflineAction.insertLedgerEntry:
        if (incomingId != null &&
            mId == incomingId &&
            (m.action == OfflineAction.insertLedgerEntry ||
                m.action == OfflineAction.updateLedgerEntry)) {
          drop = true;
        }
        break;

      case OfflineAction.deleteLedgerPerson:
        if (incomingId != null &&
            mId == incomingId &&
            (m.action == OfflineAction.insertLedgerPerson ||
                m.action == OfflineAction.updateLedgerPerson ||
                m.action == OfflineAction.deleteLedgerPerson)) {
          drop = true;
        }
        break;
      case OfflineAction.updateLedgerPerson:
        if (incomingId != null && mId == incomingId) {
          if (m.action == OfflineAction.insertLedgerPerson) {
            effective = OfflineMutation(
              id: incoming.id,
              userId: incoming.userId,
              action: OfflineAction.insertLedgerPerson,
              payload: Map<String, dynamic>.from(incoming.payload)
                ..remove('base_updated_at'),
              createdAt: m.createdAt,
            );
            drop = true;
          } else if (m.action == OfflineAction.updateLedgerPerson) {
            effective = OfflineMutation(
              id: incoming.id,
              userId: incoming.userId,
              action: OfflineAction.updateLedgerPerson,
              payload: preserveBaseUpdatedAt(m.payload, effective.payload),
              createdAt: incoming.createdAt,
            );
            drop = true;
          }
        }
        break;
      case OfflineAction.insertLedgerPerson:
        if (incomingId != null &&
            mId == incomingId &&
            (m.action == OfflineAction.insertLedgerPerson ||
                m.action == OfflineAction.updateLedgerPerson)) {
          drop = true;
        }
        break;

      case OfflineAction.deleteCategory:
        if (incomingId != null &&
            mId == incomingId &&
            (m.action == OfflineAction.insertCategory ||
                m.action == OfflineAction.deleteCategory)) {
          drop = true;
        }
        break;
      case OfflineAction.insertCategory:
        if (incomingId != null &&
            mId == incomingId &&
            m.action == OfflineAction.insertCategory) {
          drop = true;
        }
        break;

      case OfflineAction.deleteTag:
        if (incomingId != null &&
            mId == incomingId &&
            (m.action == OfflineAction.insertTag ||
                m.action == OfflineAction.deleteTag)) {
          drop = true;
        }
        break;
      case OfflineAction.insertTag:
        if (incomingId != null &&
            mId == incomingId &&
            m.action == OfflineAction.insertTag) {
          drop = true;
        }
        break;

      case OfflineAction.insertAccount:
        if (incomingId != null &&
            mId == incomingId &&
            (m.action == OfflineAction.insertAccount ||
                m.action == OfflineAction.updateAccount)) {
          drop = true;
        }
        break;
      case OfflineAction.updateAccount:
        if (incomingId != null && mId == incomingId) {
          if (m.action == OfflineAction.insertAccount) {
            effective = OfflineMutation(
              id: incoming.id,
              userId: incoming.userId,
              action: OfflineAction.insertAccount,
              payload: Map<String, dynamic>.from(incoming.payload)
                ..remove('base_updated_at'),
              createdAt: m.createdAt,
            );
            drop = true;
          } else if (m.action == OfflineAction.updateAccount) {
            effective = OfflineMutation(
              id: incoming.id,
              userId: incoming.userId,
              action: OfflineAction.updateAccount,
              payload: preserveBaseUpdatedAt(m.payload, effective.payload),
              createdAt: incoming.createdAt,
            );
            drop = true;
          }
        }
        break;
      case OfflineAction.archiveAccount:
        if (incomingId != null && mId == incomingId) {
          final isArchived = incoming.payload['is_archived'] as bool? ?? true;
          if (m.action == OfflineAction.insertAccount ||
              m.action == OfflineAction.updateAccount) {
            effective = OfflineMutation(
              id: incoming.id,
              userId: incoming.userId,
              action: m.action,
              payload: Map<String, dynamic>.from(m.payload)
                ..['is_archived'] = isArchived,
              createdAt: m.createdAt,
            );
            drop = true;
          } else if (m.action == OfflineAction.archiveAccount) {
            drop = true;
          }
        }
        break;

      case OfflineAction.deleteIncome:
        if (incomingId != null &&
            mId == incomingId &&
            (m.action == OfflineAction.insertIncome ||
                m.action == OfflineAction.updateIncome ||
                m.action == OfflineAction.deleteIncome)) {
          drop = true;
        }
        break;
      case OfflineAction.updateIncome:
        if (incomingId != null && mId == incomingId) {
          if (m.action == OfflineAction.insertIncome) {
            effective = OfflineMutation(
              id: incoming.id,
              userId: incoming.userId,
              action: OfflineAction.insertIncome,
              payload: Map<String, dynamic>.from(incoming.payload)
                ..remove('base_updated_at'),
              createdAt: m.createdAt,
            );
            drop = true;
          } else if (m.action == OfflineAction.updateIncome) {
            effective = OfflineMutation(
              id: incoming.id,
              userId: incoming.userId,
              action: OfflineAction.updateIncome,
              payload: preserveBaseUpdatedAt(m.payload, effective.payload),
              createdAt: incoming.createdAt,
            );
            drop = true;
          }
        }
        break;
      case OfflineAction.insertIncome:
        if (incomingId != null &&
            mId == incomingId &&
            (m.action == OfflineAction.insertIncome ||
                m.action == OfflineAction.updateIncome)) {
          drop = true;
        }
        break;
    }

    if (drop) {
      removedIds.add(m.id);
    } else {
      next.add(m);
    }
  }

  next.add(effective);
  next.sort((a, b) => a.createdAt.compareTo(b.createdAt));
  return (queue: next, removedIds: removedIds);
}

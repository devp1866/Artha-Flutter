import 'dart:io';

import 'package:artha/core/database/artha_local_db.dart';
import 'package:artha/core/services/offline_cache_service.dart';
import 'package:artha/core/services/offline_sync_service.dart';
import 'package:artha/core/utils/money.dart';
import 'package:artha/features/expenses/models/expense.dart';
import 'package:artha/features/tags/models/tag.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSyncRemoteAdapter implements SyncRemoteAdapter {
  @override
  final String? currentUserId;
  bool isOnline;
  final List<OfflineMutation> syncedMutations = [];

  _FakeSyncRemoteAdapter({
    required this.currentUserId,
    required this.isOnline,
  });

  @override
  Future<void> refreshSession() async {}

  @override
  Future<void> executeMutation(OfflineMutation mutation) async {
    if (!isOnline) {
      throw const SocketException('Simulated offline network');
    }
    syncedMutations.add(mutation);
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'offline expense with tag survives reconnect and syncs once without duplicates',
    (tester) async {
      final tempDir = Directory.systemTemp.createTempSync('artha_it_sync_');
      final dbPath = p.join(tempDir.path, 'artha_it.db');
      final db = await ArthaLocalDb.open(pathOverride: dbPath);

      try {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        const userId = 'it-user-1';

        final cache = OfflineCacheService(prefs, db);
        await cache.initAndWarm(userId);

        final remote = _FakeSyncRemoteAdapter(
          currentUserId: userId,
          isOnline: false,
        );
        final syncService = OfflineSyncService(cache, remote);

        final tag = Tag(id: 'tag-1', userId: userId, name: 'travel');
        final expense = Expense(
          id: 'exp-1',
          userId: userId,
          categoryId: 'transport',
          amount: const Money.fromMinorUnits(42550),
          date: DateTime(2026, 12, 23),
          note: 'Metro card top-up',
          createdAt: DateTime(2026, 12, 23, 10, 30),
          tags: [tag],
        );

        await cache.saveLocalExpense(expense);
        await cache.enqueueMutation(
          OfflineMutation(
            id: 'mut-1',
            userId: userId,
            action: OfflineAction.insertExpense,
            payload: expense.toMap(),
            createdAt: expense.createdAt,
          ),
        );

        // Attempt sync while offline — item must stay queued.
        final offlineSynced = await syncService.syncPendingMutations();
        expect(offlineSynced, 0);
        expect(cache.getPendingCount(userId), 1);
        expect(remote.syncedMutations, isEmpty);

        // Reconnect and flush queue.
        remote.isOnline = true;
        final onlineSynced = await syncService.syncPendingMutations();
        expect(onlineSynced, 1);
        expect(cache.getPendingCount(userId), 0);
        expect(remote.syncedMutations, hasLength(1));

        final syncedPayload = remote.syncedMutations.single.payload;
        expect(syncedPayload['amount_paise'], 42550);
        expect((syncedPayload['tags'] as List).length, 1);

        // Re-running sync produces zero duplicates.
        final repeatSynced = await syncService.syncPendingMutations();
        expect(repeatSynced, 0);
        expect(remote.syncedMutations, hasLength(1));
      } finally {
        await db.close();
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      }
    },
  );
}

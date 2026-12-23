import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:artha/core/database/artha_local_db.dart';
import 'package:artha/core/services/offline_cache_service.dart';
import 'package:artha/core/services/offline_sync_service.dart';
import 'package:artha/core/services/sync_helpers.dart';
import 'package:artha/core/supabase/supabase_paging.dart';
import 'package:artha/core/utils/money.dart';
import 'package:artha/features/auth/providers/auth_provider.dart';
import 'package:artha/features/expenses/models/expense.dart';
import 'package:artha/features/ledger/models/ledger_entry.dart';
import 'package:artha/features/tags/models/tag.dart';

class _FakeSyncRemoteAdapter implements SyncRemoteAdapter {
  @override
  String? currentUserId;

  int refreshCalls = 0;
  int activeCalls = 0;
  int maxConcurrent = 0;
  final List<OfflineMutation> executed = [];
  Future<void> Function(OfflineMutation mutation)? onExecute;
  Future<void> Function()? onRefresh;

  _FakeSyncRemoteAdapter() : currentUserId = 'u1';

  @override
  Future<void> refreshSession() async {
    refreshCalls++;
    if (onRefresh != null) {
      await onRefresh!();
    }
  }

  @override
  Future<void> executeMutation(OfflineMutation mutation) async {
    activeCalls++;
    if (activeCalls > maxConcurrent) maxConcurrent = activeCalls;
    try {
      if (onExecute != null) {
        await onExecute!(mutation);
      }
      executed.add(mutation);
    } finally {
      activeCalls--;
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  group('fetchAllPaged - eliminates 1,000-row truncation', () {
    test('pages through 2,500 rows with zero gaps or duplicates', () async {
      final allRows = List.generate(
        2500,
        (i) => (id: 'row-${i.toString().padLeft(4, '0')}', value: i),
      );
      final calls = <(int, int)>[];

      final fetched = await fetchAllPaged<({String id, int value})>(
        pageSize: 1000,
        idOf: (r) => r.id,
        fetchPage: (from, to) async {
          calls.add((from, to));
          if (from >= allRows.length) return [];
          final end = (to + 1 < allRows.length) ? to + 1 : allRows.length;
          return allRows.sublist(from, end);
        },
      );

      expect(calls, equals([(0, 999), (1000, 1999), (2000, 2999)]));
      expect(fetched.length, equals(2500));
      expect(fetched.first.id, equals('row-0000'));
      expect(fetched.last.id, equals('row-2499'));
      expect(fetched.map((e) => e.id).toSet().length, equals(2500));
    });

    test('stops cleanly on exact multiple of pageSize and deduplicates overlaps', () async {
      final rows = List.generate(2000, (i) => 'id-$i');
      var pageCalls = 0;

      final fetched = await fetchAllPaged<String>(
        pageSize: 1000,
        idOf: (id) => id,
        fetchPage: (from, to) async {
          pageCalls++;
          if (from == 0) return rows.sublist(0, 1000);
          if (from == 1000) {
            // Simulate one shifted row overlapping from page 0.
            return ['id-999', ...rows.sublist(1000, 1999)];
          }
          return [];
        },
      );

      expect(pageCalls, equals(3));
      expect(fetched.length, equals(1999));
      expect(fetched.toSet().length, equals(1999));
    });
  });

  group('OfflineCacheService queue coalescing & error visibility', () {
    late Directory tempDir;
    late String dbPath;
    late ArthaLocalDb db;
    late SharedPreferences prefs;
    late OfflineCacheService cache;

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('artha_phase2_queue_');
      dbPath = p.join(tempDir.path, 'artha_q.db');
      db = await ArthaLocalDb.open(
        pathOverride: dbPath,
        factory: databaseFactoryFfi,
      );
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      cache = OfflineCacheService(prefs, db);
      await cache.initAndWarm('u1');
    });

    tearDown(() async {
      if (db.rawDb.isOpen) await db.close();
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    test('offline add -> edit (with tag swap) -> coalesces to single insert with final tags', () async {
      final t1 = Tag(id: 'tag-1', userId: 'u1', name: 'coffee');
      final t2 = Tag(id: 'tag-2', userId: 'u1', name: 'work');
      final base = Expense(
        id: 'e1',
        userId: 'u1',
        categoryId: 'food',
        amount: Money.fromMajor(100),
        date: DateTime(2026, 12, 1),
        createdAt: DateTime(2026, 12, 1, 9),
        tags: [t1],
      );
      final edited = base.copyWith(amount: Money.fromMajor(150), tags: [t2]);

      await cache.enqueueMutation(OfflineMutation(
        id: 'm1',
        userId: 'u1',
        action: OfflineAction.insertExpense,
        payload: base.toMap(),
        createdAt: DateTime(2026, 12, 1, 9),
      ));
      await cache.enqueueMutation(OfflineMutation(
        id: 'm2',
        userId: 'u1',
        action: OfflineAction.updateExpense,
        payload: edited.toMap(),
        createdAt: DateTime(2026, 12, 1, 9, 5),
      ));

      final queue = cache.getPendingMutations('u1');
      expect(queue.length, equals(1));
      expect(queue.first.action, equals(OfflineAction.insertExpense));
      expect(Money.fromMap(queue.first.payload), equals(Money.fromMajor(150)));
      expect(extractTagIdsFromPayload(queue.first.payload), equals(['tag-2']));
    });

    test('offline add -> edit -> delete supersedes prior mutations so deleted row never returns', () async {
      await cache.enqueueMutation(OfflineMutation(
        id: 'm1',
        userId: 'u1',
        action: OfflineAction.insertExpense,
        payload: {'id': 'e1', 'amount_paise': 10000},
        createdAt: DateTime(2026, 12, 1, 9),
      ));
      await cache.enqueueMutation(OfflineMutation(
        id: 'm2',
        userId: 'u1',
        action: OfflineAction.updateExpense,
        payload: {'id': 'e1', 'amount_paise': 20000},
        createdAt: DateTime(2026, 12, 1, 9, 2),
      ));
      await cache.enqueueMutation(OfflineMutation(
        id: 'm3',
        userId: 'u1',
        action: OfflineAction.deleteExpense,
        payload: {'id': 'e1'},
        createdAt: DateTime(2026, 12, 1, 9, 4),
      ));

      final queue = cache.getPendingMutations('u1');
      expect(queue.length, equals(1));
      expect(queue.first.action, equals(OfflineAction.deleteExpense));

      // Verify persisted SQLite queue matches in-memory mirror.
      final rows = await db.getAllQueueRows();
      expect(rows.length, equals(1));
      expect(rows.first['action'], equals('deleteExpense'));
    });

    test('multiple offline edits preserve earliest base_updated_at for conflict detection', () async {
      await cache.enqueueMutation(OfflineMutation(
        id: 'm1',
        userId: 'u1',
        action: OfflineAction.updateExpense,
        payload: {
          'id': 'e-existing',
          'amount_paise': 5000,
          'base_updated_at': '2026-12-01T10:00:00.000000Z',
        },
        createdAt: DateTime(2026, 12, 1, 10, 5),
      ));
      await cache.enqueueMutation(OfflineMutation(
        id: 'm2',
        userId: 'u1',
        action: OfflineAction.updateExpense,
        payload: {
          'id': 'e-existing',
          'amount_paise': 7500,
          'base_updated_at': '2026-12-01T10:06:00.000000Z',
        },
        createdAt: DateTime(2026, 12, 1, 10, 10),
      ));

      final queue = cache.getPendingMutations('u1');
      expect(queue.length, equals(1));
      expect(queue.first.payload['amount_paise'], equals(7500));
      expect(
        queue.first.payload['base_updated_at'],
        equals('2026-12-01T10:00:00.000000Z'),
      );
    });

    test('ledger entry insert -> settle merges into insert with is_settled=true, then delete supersedes', () async {
      final entry = LedgerEntry(
        id: 'l1',
        userId: 'u1',
        personId: 'p1',
        amount: Money.fromMajor(500),
        direction: LedgerDirection.owedToMe,
        date: DateTime(2026, 12, 1),
        isSettled: false,
        createdAt: DateTime(2026, 12, 1),
      );
      await cache.enqueueMutation(OfflineMutation(
        id: 'l-m1',
        userId: 'u1',
        action: OfflineAction.insertLedgerEntry,
        payload: entry.toMap(),
        createdAt: DateTime(2026, 12, 1, 10),
      ));
      await cache.enqueueMutation(OfflineMutation(
        id: 'l-m2',
        userId: 'u1',
        action: OfflineAction.settleLedgerEntry,
        payload: {'id': 'l1', 'isSettled': true},
        createdAt: DateTime(2026, 12, 1, 10, 5),
      ));

      var queue = cache.getPendingMutations('u1');
      expect(queue.length, equals(1));
      expect(queue.first.action, equals(OfflineAction.insertLedgerEntry));
      expect(queue.first.payload['is_settled'], isTrue);

      await cache.enqueueMutation(OfflineMutation(
        id: 'l-m3',
        userId: 'u1',
        action: OfflineAction.deleteLedgerEntry,
        payload: {'id': 'l1'},
        createdAt: DateTime(2026, 12, 1, 10, 10),
      ));

      queue = cache.getPendingMutations('u1');
      expect(queue.length, equals(1));
      expect(queue.first.action, equals(OfflineAction.deleteLedgerEntry));
    });

    test('throws OfflineQueueException instead of swallowing queue write failures', () async {
      await db.close();

      await expectLater(
        () => cache.enqueueMutation(OfflineMutation(
          id: 'fail-q',
          userId: 'u1',
          action: OfflineAction.insertExpense,
          payload: {'id': 'e-fail', 'amount_paise': 100},
          createdAt: DateTime(2026, 12, 1),
        )),
        throwsA(isA<OfflineQueueException>()),
      );
      // In-memory mirror must remain consistent with failed DB write.
      expect(cache.getPendingCount('u1'), equals(0));
    });
  });

  group('OfflineSyncService concurrency, session refresh & conflict handling', () {
    late SharedPreferences prefs;
    late OfflineCacheService cache;
    late _FakeSyncRemoteAdapter remote;
    late OfflineSyncService sync;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      cache = OfflineCacheService(prefs);
      remote = _FakeSyncRemoteAdapter();
      sync = OfflineSyncService(cache, remote);
    });

    test('prevents concurrent sync runs and drains items queued mid-sync', () async {
      final gate = Completer<void>();
      var firstStarted = false;

      await cache.enqueueMutation(OfflineMutation(
        id: 'm1',
        userId: 'u1',
        action: OfflineAction.insertExpense,
        payload: {'id': 'e1', 'amount_paise': 100},
        createdAt: DateTime(2026, 12, 1, 10),
      ));

      remote.onExecute = (m) async {
        if (m.id == 'm1' && !firstStarted) {
          firstStarted = true;
          await gate.future;
        }
        await Future<void>.delayed(const Duration(milliseconds: 10));
      };

      final f1 = sync.syncPendingMutations();
      final f2 = sync.syncPendingMutations();

      // Queue another item while sync #1 is in flight.
      await cache.enqueueMutation(OfflineMutation(
        id: 'm2',
        userId: 'u1',
        action: OfflineAction.insertExpense,
        payload: {'id': 'e2', 'amount_paise': 200},
        createdAt: DateTime(2026, 12, 1, 10, 1),
      ));
      gate.complete();

      final counts = await Future.wait([f1, f2]);
      expect(remote.maxConcurrent, equals(1));
      expect(counts[0], equals(2));
      expect(counts[1], equals(2));
      expect(cache.getPendingCount('u1'), equals(0));
      expect(remote.executed.map((m) => m.id).toList(), equals(['m1', 'm2']));
    });

    test('refreshes expired JWT session and retries without moving item to failed', () async {
      await cache.enqueueMutation(OfflineMutation(
        id: 'm-jwt',
        userId: 'u1',
        action: OfflineAction.insertExpense,
        payload: {'id': 'e1', 'amount_paise': 1000},
        createdAt: DateTime(2026, 12, 1),
      ));

      var attempts = 0;
      remote.onExecute = (m) async {
        attempts++;
        if (attempts == 1) {
          throw const PostgrestException(
            message: 'JWT expired',
            code: 'PGRST301',
          );
        }
      };

      final synced = await sync.syncPendingMutations();
      expect(synced, equals(1));
      expect(remote.refreshCalls, equals(1));
      expect(cache.getPendingCount('u1'), equals(0));
      expect(cache.getFailedCount('u1'), equals(0));
      expect(sync.state.lastError, isNull);
    });

    test('keeps item queued if session refresh fails instead of marking failed', () async {
      await cache.enqueueMutation(OfflineMutation(
        id: 'm-auth-fail',
        userId: 'u1',
        action: OfflineAction.insertExpense,
        payload: {'id': 'e1', 'amount_paise': 1000},
        createdAt: DateTime(2026, 12, 1),
      ));

      remote.onExecute = (_) async {
        throw const PostgrestException(message: 'JWT expired', code: 'PGRST301');
      };
      remote.onRefresh = () async {
        throw const AuthException('Refresh token expired');
      };

      final synced = await sync.syncPendingMutations();
      expect(synced, equals(0));
      expect(remote.refreshCalls, equals(1));
      expect(cache.getPendingCount('u1'), equals(1));
      expect(cache.getFailedCount('u1'), equals(0));
      expect(sync.state.lastError, contains('session expired'));
    });

    test('pauses on network error and keeps items queued', () async {
      await cache.enqueueMutation(OfflineMutation(
        id: 'm-net',
        userId: 'u1',
        action: OfflineAction.insertExpense,
        payload: {'id': 'e1', 'amount_paise': 1000},
        createdAt: DateTime(2026, 12, 1),
      ));

      remote.onExecute = (_) async {
        throw const SocketException('No internet');
      };

      final synced = await sync.syncPendingMutations();
      expect(synced, equals(0));
      expect(cache.getPendingCount('u1'), equals(1));
      expect(cache.getFailedCount('u1'), equals(0));
    });

    test('records stale edit and remote delete conflicts without silent overwrite', () async {
      await cache.enqueueMutation(OfflineMutation(
        id: 'm-stale',
        userId: 'u1',
        action: OfflineAction.updateExpense,
        payload: {'id': 'e-stale', 'amount_paise': 5000},
        createdAt: DateTime(2026, 12, 1, 10),
      ));
      await cache.enqueueMutation(OfflineMutation(
        id: 'm-del',
        userId: 'u1',
        action: OfflineAction.updateExpense,
        payload: {'id': 'e-deleted', 'amount_paise': 6000},
        createdAt: DateTime(2026, 12, 1, 10, 1),
      ));

      remote.onExecute = (m) async {
        if (m.id == 'm-stale') {
          throw const PostgrestException(
            message: 'CONFLICT_STALE',
            code: '40001',
          );
        }
        throw const PostgrestException(
          message: 'CONFLICT_DELETED',
          code: 'P0002',
        );
      };

      await sync.syncPendingMutations();
      expect(cache.getPendingCount('u1'), equals(0));
      final failed = cache.getFailedMutations('u1');
      expect(failed.length, equals(2));
      final msgs = failed.map((f) => f.errorMessage).toList();
      expect(msgs.any((m) => m.contains('Edited on another device')), isTrue);
      expect(msgs.any((m) => m.contains('Deleted on another device')), isTrue);
    });

    test('isServerRowNewer detects newer server updated_at accurately', () {
      expect(
        isServerRowNewer(
          serverUpdatedAt: '2026-12-23T12:00:01.000000Z',
          baseUpdatedAt: '2026-12-23T12:00:00.000000Z',
        ),
        isTrue,
      );
      expect(
        isServerRowNewer(
          serverUpdatedAt: '2026-12-23T12:00:00.000000Z',
          baseUpdatedAt: '2026-12-23T12:00:00.000000Z',
        ),
        isFalse,
      );
      expect(
        isServerRowNewer(
          serverUpdatedAt: '2026-12-23T11:59:59.000000Z',
          baseUpdatedAt: '2026-12-23T12:00:00.000000Z',
        ),
        isFalse,
      );
      expect(
        isServerRowNewer(
          serverUpdatedAt: '2026-12-23T12:00:00.000000Z',
          baseUpdatedAt: null,
        ),
        isFalse,
      );
    });
  });

  group('SQLite v2 -> v3 updated_at upgrade', () {
    test('adds nullable updated_at to all 7 entity tables preserving existing rows', () async {
      final tempDir = Directory.systemTemp.createTempSync('artha_v2_v3_');
      final v2Path = p.join(tempDir.path, 'artha_v2.db');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      final v2Db = await databaseFactoryFfi.openDatabase(
        v2Path,
        options: OpenDatabaseOptions(
          version: 2,
          onCreate: (d, _) async {
            await d.execute('''
              CREATE TABLE expenses (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                category_id TEXT NOT NULL,
                amount INTEGER NOT NULL,
                expense_date TEXT NOT NULL,
                year_month TEXT NOT NULL,
                note TEXT,
                import_job_id TEXT,
                created_at TEXT NOT NULL,
                tags_json TEXT NOT NULL
              )
            ''');
            await d.execute('''
              CREATE TABLE ledger_people (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                name TEXT NOT NULL,
                created_at TEXT NOT NULL
              )
            ''');
            await d.execute('''
              CREATE TABLE ledger_entries (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                person_id TEXT NOT NULL,
                amount INTEGER NOT NULL,
                direction TEXT NOT NULL,
                note TEXT,
                entry_date TEXT NOT NULL,
                is_settled INTEGER NOT NULL,
                created_at TEXT NOT NULL
              )
            ''');
            await d.execute('''
              CREATE TABLE custom_categories (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                name TEXT NOT NULL,
                icon TEXT,
                color TEXT,
                created_at TEXT NOT NULL
              )
            ''');
            await d.execute('''
              CREATE TABLE tags (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                name TEXT NOT NULL,
                color TEXT
              )
            ''');
            await d.execute('''
              CREATE TABLE recurring_expenses (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                name TEXT NOT NULL,
                category_id TEXT,
                amount INTEGER NOT NULL,
                frequency TEXT NOT NULL,
                next_date TEXT NOT NULL,
                is_active INTEGER NOT NULL DEFAULT 1,
                created_at TEXT NOT NULL
              )
            ''');
            await d.execute('''
              CREATE TABLE subscriptions (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                name TEXT NOT NULL,
                amount INTEGER NOT NULL,
                category_id TEXT NOT NULL,
                billing_cycle TEXT NOT NULL,
                next_renewal_date TEXT NOT NULL,
                is_active INTEGER NOT NULL,
                previous_amount INTEGER,
                amount_changed_at TEXT
              )
            ''');
            await d.execute('''
              CREATE TABLE offline_queue (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                action TEXT NOT NULL,
                payload_json TEXT NOT NULL,
                created_at TEXT NOT NULL
              )
            ''');
            await d.execute('''
              CREATE TABLE failed_mutations (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                action TEXT NOT NULL,
                payload_json TEXT NOT NULL,
                created_at TEXT NOT NULL,
                error_message TEXT NOT NULL,
                failed_at TEXT NOT NULL
              )
            ''');
            await d.execute('''
              CREATE TABLE sync_meta (
                user_id TEXT NOT NULL,
                meta_key TEXT NOT NULL,
                meta_value TEXT NOT NULL,
                PRIMARY KEY (user_id, meta_key)
              )
            ''');
          },
        ),
      );
      await v2Db.insert('expenses', {
        'id': 'v2-e1',
        'user_id': 'u1',
        'category_id': 'food',
        'amount': 12345,
        'expense_date': '2026-12-01T00:00:00.000',
        'year_month': '2026-12',
        'note': 'Preserved',
        'import_job_id': null,
        'created_at': '2026-12-01T09:00:00.000',
        'tags_json': '[]',
      });
      await v2Db.close();

      final v3Db = await ArthaLocalDb.open(
        pathOverride: v2Path,
        factory: databaseFactoryFfi,
      );
      addTearDown(() => v3Db.close());

      for (final table in [
        'expenses',
        'ledger_people',
        'ledger_entries',
        'custom_categories',
        'tags',
        'recurring_expenses',
        'subscriptions',
      ]) {
        final cols = await v3Db.rawDb.rawQuery('PRAGMA table_info($table)');
        expect(
          cols.any((c) => c['name'] == 'updated_at'),
          isTrue,
          reason: '$table must have updated_at after v2 -> v3 upgrade',
        );
      }

      final expenses = await v3Db.getAllExpenses('u1');
      expect(expenses.length, equals(1));
      expect(expenses.first.amount.minorUnits, equals(12345));
      expect(expenses.first.updatedAt, isNull);

      final withTimestamp = expenses.first.copyWith(
        updatedAt: '2026-12-23T12:00:00.123456Z',
      );
      await v3Db.upsertExpense(withTimestamp);
      final reloaded = await v3Db.getAllExpenses('u1');
      expect(reloaded.first.updatedAt, equals('2026-12-23T12:00:00.123456Z'));
    });
  });

  group('executeServerAccountDeletion - never wipes local data on failure', () {
    test('keeps local cache and session when server returns 500 or non-success JSON', () async {
      var cleared = false;
      var signedOut = false;

      await expectLater(
        () => executeServerAccountDeletion(
          invokeEdgeFunction: () async =>
              (status: 500, data: {'error': 'Storage cleanup failed'}),
          clearLocalCache: () async => cleared = true,
          signOutUser: () async => signedOut = true,
        ),
        throwsException,
      );
      expect(cleared, isFalse);
      expect(signedOut, isFalse);

      await expectLater(
        () => executeServerAccountDeletion(
          invokeEdgeFunction: () async => (status: 200, data: {'success': false}),
          clearLocalCache: () async => cleared = true,
          signOutUser: () async => signedOut = true,
        ),
        throwsException,
      );
      expect(cleared, isFalse);
      expect(signedOut, isFalse);
    });

    test('surfaces clear re-auth message on 403 REAUTH_REQUIRED and keeps data', () async {
      var cleared = false;
      var signedOut = false;

      await expectLater(
        () => executeServerAccountDeletion(
          invokeEdgeFunction: () async => (
            status: 403,
            data: {'code': 'REAUTH_REQUIRED', 'error': 'stale'},
          ),
          clearLocalCache: () async => cleared = true,
          signOutUser: () async => signedOut = true,
        ),
        throwsA(predicate((e) => e.toString().contains('sign out, sign back in'))),
      );
      expect(cleared, isFalse);
      expect(signedOut, isFalse);
    });

    test('clears local cache then signs out only after 200 { success: true }', () async {
      final order = <String>[];

      await executeServerAccountDeletion(
        invokeEdgeFunction: () async {
          order.add('server');
          return (status: 200, data: {'success': true});
        },
        clearLocalCache: () async => order.add('clear_cache'),
        signOutUser: () async => order.add('sign_out'),
      );

      expect(order, equals(['server', 'clear_cache', 'sign_out']));
    });
  });
}

import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../errors/app_error.dart';
import '../supabase/supabase_provider.dart';
import '../services/offline_cache_service.dart';
import '../utils/backup_crypto.dart';
import '../../features/expenses/models/expense.dart';
import '../../features/expenses/providers/expense_provider.dart';
import '../../features/categories/models/category.dart';
import '../../features/categories/providers/category_provider.dart';
import '../../features/categories/providers/category_repository.dart';
import '../../features/tags/models/tag.dart';
import '../../features/tags/providers/tag_provider.dart';
import '../../features/ledger/models/ledger_person.dart';
import '../../features/ledger/models/ledger_entry.dart';
import '../../features/ledger/providers/ledger_provider.dart';
import '../../features/settings/models/recurring_expense.dart';
import '../../features/settings/providers/recurring_expense_provider.dart';
import '../../features/subscriptions/models/subscription.dart';
import '../../features/subscriptions/providers/subscription_provider.dart';
import '../../features/accounts/models/account.dart';
import '../../features/accounts/providers/account_provider.dart';
import '../../features/accounts/repositories/account_repository.dart';
import '../../features/analytics/models/budget.dart';
import '../../features/analytics/providers/budget_provider.dart';
import '../../features/incomes/models/income.dart';
import '../../features/incomes/providers/income_provider.dart';
import '../../features/incomes/repositories/income_repository.dart';

final backupServiceProvider = Provider<BackupService>((ref) => BackupService(ref));

class BackupCounts {
  final int expenses;
  final int categories;
  final int tags;
  final int ledgerPeople;
  final int ledgerEntries;
  final int recurringExpenses;
  final int subscriptions;
  final int budgets;
  final int accounts;
  final int incomes;

  const BackupCounts({
    required this.expenses,
    required this.categories,
    required this.tags,
    required this.ledgerPeople,
    required this.ledgerEntries,
    required this.recurringExpenses,
    required this.subscriptions,
    required this.budgets,
    this.accounts = 0,
    this.incomes = 0,
  });

  int get totalRecords =>
      expenses +
      categories +
      tags +
      ledgerPeople +
      ledgerEntries +
      recurringExpenses +
      subscriptions +
      budgets +
      accounts +
      incomes;

  Map<String, int> toMap() => {
        'expenses': expenses,
        'categories': categories,
        'tags': tags,
        'ledger_people': ledgerPeople,
        'ledger_entries': ledgerEntries,
        'recurring_expenses': recurringExpenses,
        'subscriptions': subscriptions,
        'budgets': budgets,
        'accounts': accounts,
        'incomes': incomes,
      };

  factory BackupCounts.fromMap(Map<String, dynamic> map) => BackupCounts(
        expenses: (map['expenses'] as num?)?.toInt() ?? 0,
        categories: (map['categories'] as num?)?.toInt() ?? 0,
        tags: (map['tags'] as num?)?.toInt() ?? 0,
        ledgerPeople: (map['ledger_people'] as num?)?.toInt() ?? 0,
        ledgerEntries: (map['ledger_entries'] as num?)?.toInt() ?? 0,
        recurringExpenses: (map['recurring_expenses'] as num?)?.toInt() ?? 0,
        subscriptions: (map['subscriptions'] as num?)?.toInt() ?? 0,
        budgets: (map['budgets'] as num?)?.toInt() ?? 0,
        accounts: (map['accounts'] as num?)?.toInt() ?? 0,
        incomes: (map['incomes'] as num?)?.toInt() ?? 0,
      );
}

class BackupPackage {
  final DateTime exportedAt;
  final String? userId;
  final BackupCounts counts;
  final List<Expense> expenses;
  final List<CustomCategory> categories;
  final List<Tag> tags;
  final List<LedgerPerson> ledgerPeople;
  final List<LedgerEntry> ledgerEntries;
  final List<RecurringExpense> recurringExpenses;
  final List<Subscription> subscriptions;
  final List<Budget> budgets;
  final List<Account> accounts;
  final List<Income> incomes;

  const BackupPackage({
    required this.exportedAt,
    this.userId,
    required this.counts,
    required this.expenses,
    required this.categories,
    required this.tags,
    required this.ledgerPeople,
    required this.ledgerEntries,
    required this.recurringExpenses,
    required this.subscriptions,
    required this.budgets,
    this.accounts = const [],
    this.incomes = const [],
  });
}

class BackupService {
  final Ref _ref;

  BackupService(this._ref);

  /// Generates a full portable JSON backup file and opens system share dialog
  Future<({String filePath, BackupCounts counts})> exportFullBackup({
    String? passphrase,
  }) async {
    final client = _ref.read(supabaseClientProvider);
    final userId = client.auth.currentUser?.id;
    if (userId == null) throw Exception('Must be signed in to export data');

    final cache = _ref.read(offlineCacheServiceProvider);
    final expenseRepo = _ref.read(expenseRepositoryProvider);
    final categoryRepo = _ref.read(categoryRepositoryProvider);
    final ledgerRepo = _ref.read(ledgerRepositoryProvider);
    final recurringRepo = _ref.read(recurringExpenseRepositoryProvider);
    final subRepo = _ref.read(subscriptionRepositoryProvider);
    final budgetRepo = _ref.read(budgetRepositoryProvider);

    // 1. Gather Expenses (remote with offline cache fallback)
    List<Expense> expenses;
    try {
      expenses = await expenseRepo.fetchAll(userId: userId);
    } catch (_) {
      expenses = cache.getAllLocallyCachedExpenses(userId);
    }

    // 2. Gather Custom Categories
    List<CustomCategory> categories;
    try {
      categories = await categoryRepo.fetchAll(userId);
    } catch (_) {
      categories = cache.getCachedCustomCategories(userId) ?? [];
    }

    // 3. Gather Tags
    final tags = _ref.read(tagsProvider).valueOrNull ?? [];

    // 4. Gather Ledger People & Entries
    final ledgerPeople = await ledgerRepo.fetchPeople(userId);
    final ledgerEntries = await ledgerRepo.fetchAllEntries(userId);

    // 5. Gather Recurring Expenses & Subscriptions
    final recurring = await recurringRepo.fetchAll(userId);
    final subscriptions = await subRepo.fetchAll(userId);

    // 6. Gather Budgets, Accounts & Incomes
    final budgets = await budgetRepo.fetchAll(userId);
    final accountRepo = _ref.read(accountRepositoryProvider);
    final incomeRepo = _ref.read(incomeRepositoryProvider);
    final accounts = await accountRepo.fetchAll(userId);
    final incomes = await incomeRepo.fetchAll(userId: userId);

    final counts = BackupCounts(
      expenses: expenses.length,
      categories: categories.length,
      tags: tags.length,
      ledgerPeople: ledgerPeople.length,
      ledgerEntries: ledgerEntries.length,
      recurringExpenses: recurring.length,
      subscriptions: subscriptions.length,
      budgets: budgets.length,
      accounts: accounts.length,
      incomes: incomes.length,
    );

    final now = DateTime.now();
    final jsonMap = {
      'app': 'Artha',
      'version': 2,
      'money_unit': 'minor_units',
      'exported_at': now.toIso8601String(),
      'user_id': userId,
      'counts': counts.toMap(),
      'data': {
        'expenses': expenses.map((e) => e.toMap()).toList(),
        'categories': categories.map((c) => c.toMap()).toList(),
        'tags': tags.map((t) => t.toMap()).toList(),
        'ledger_people': ledgerPeople.map((p) => p.toMap()).toList(),
        'ledger_entries': ledgerEntries.map((e) => e.toMap()).toList(),
        'recurring_expenses': recurring.map((r) => r.toMap()).toList(),
        'subscriptions': subscriptions.map((s) => s.toMap()).toList(),
        'budgets': budgets.map((b) => b.toMap()).toList(),
        'accounts': accounts.map((a) => a.toMap()).toList(),
        'incomes': incomes.map((i) => i.toMap()).toList(),
      },
    };

    final jsonString = const JsonEncoder.withIndent('  ').convert(jsonMap);
    final hasPassphrase = passphrase != null && passphrase.isNotEmpty;
    final payloadString = hasPassphrase
        ? await encryptBackupJsonAsync(jsonString, passphrase)
        : jsonString;
    final dir = await getTemporaryDirectory();
    final dateStr = DateFormat('yyyyMMdd_HHmmss').format(now);
    final fileName = hasPassphrase
        ? 'artha_backup_encrypted_$dateStr.json'
        : 'artha_backup_$dateStr.json';
    final file = File('${dir.path}/$fileName');

    await file.writeAsString(payloadString);
    await Share.shareXFiles(
      [XFile(file.path)],
      text: hasPassphrase
          ? 'Artha Encrypted Data Backup'
          : 'Artha Complete Data Backup',
    );

    return (filePath: file.path, counts: counts);
  }

  /// Lets user pick a .json backup file and returns its raw text contents.
  Future<String?> pickBackupFileRaw() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
      allowMultiple: false,
    );

    if (result == null || result.files.isEmpty) return null;

    final file = result.files.first;
    final bytes = file.bytes ?? await File(file.path!).readAsBytes();
    return utf8.decode(bytes);
  }

  /// Parses plain JSON backup text synchronously (use [parseBackupPackageAsync]
  /// for encrypted backups so PBKDF2-HMAC-SHA256 runs off the UI thread).
  BackupPackage parseBackupPackage(String rawText) {
    if (isEncryptedBackupEnvelope(rawText)) {
      throw const FormatException(
        'Encrypted backups must be opened asynchronously via parseBackupPackageAsync.',
      );
    }
    return _decodeBackupJson(rawText);
  }

  /// Parses raw backup text (plain JSON or encrypted v1/v2 Artha envelope)
  /// off the UI thread.
  Future<BackupPackage> parseBackupPackageAsync(
    String rawText, {
    String? passphrase,
  }) async {
    final jsonStr = isEncryptedBackupEnvelope(rawText)
        ? await decryptBackupEnvelopeAsync(rawText, passphrase ?? '')
        : rawText;
    return _decodeBackupJson(jsonStr);
  }

  BackupPackage _decodeBackupJson(String jsonStr) {

    final dynamic decoded = json.decode(jsonStr);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid backup file: Root must be a JSON object');
    }

    if (decoded['app'] != 'Artha' && !decoded.containsKey('data')) {
      throw const FormatException('File is not a valid Artha backup package');
    }

    final dataMap = decoded['data'] as Map<String, dynamic>? ?? {};
    final rawCounts = decoded['counts'] as Map<String, dynamic>? ?? {};

    // Parse sub-lists
    final expenses = (dataMap['expenses'] as List?)
            ?.map((e) => Expense.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList() ??
        [];

    final categories = (dataMap['categories'] as List?)
            ?.map((c) => CustomCategory.fromMap(Map<String, dynamic>.from(c as Map)))
            .toList() ??
        [];

    final tags = (dataMap['tags'] as List?)
            ?.map((t) => Tag.fromMap(Map<String, dynamic>.from(t as Map)))
            .toList() ??
        [];

    final ledgerPeople = (dataMap['ledger_people'] as List?)
            ?.map((p) => LedgerPerson.fromMap(Map<String, dynamic>.from(p as Map)))
            .toList() ??
        [];

    final ledgerEntries = (dataMap['ledger_entries'] as List?)
            ?.map((e) => LedgerEntry.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList() ??
        [];

    final recurring = (dataMap['recurring_expenses'] as List?)
            ?.map((r) => RecurringExpense.fromMap(Map<String, dynamic>.from(r as Map)))
            .toList() ??
        [];

    final subscriptions = (dataMap['subscriptions'] as List?)
            ?.map((s) => Subscription.fromMap(Map<String, dynamic>.from(s as Map)))
            .toList() ??
        [];

    final budgets = (dataMap['budgets'] as List?)
            ?.map((b) => Budget.fromMap(Map<String, dynamic>.from(b as Map)))
            .toList() ??
        [];

    final accounts = (dataMap['accounts'] as List?)
            ?.map((a) => Account.fromMap(Map<String, dynamic>.from(a as Map)))
            .toList() ??
        [];

    final incomes = (dataMap['incomes'] as List?)
            ?.map((i) => Income.fromMap(Map<String, dynamic>.from(i as Map)))
            .toList() ??
        [];

    final counts = rawCounts.isNotEmpty
        ? BackupCounts.fromMap(rawCounts)
        : BackupCounts(
            expenses: expenses.length,
            categories: categories.length,
            tags: tags.length,
            ledgerPeople: ledgerPeople.length,
            ledgerEntries: ledgerEntries.length,
            recurringExpenses: recurring.length,
            subscriptions: subscriptions.length,
            budgets: budgets.length,
            accounts: accounts.length,
            incomes: incomes.length,
          );

    final exportedAtStr = decoded['exported_at'] as String?;
    final exportedAt = exportedAtStr != null
        ? DateTime.tryParse(exportedAtStr) ?? DateTime.now()
        : DateTime.now();

    return BackupPackage(
      exportedAt: exportedAt,
      userId: decoded['user_id'] as String?,
      counts: counts,
      expenses: expenses,
      categories: categories,
      tags: tags,
      ledgerPeople: ledgerPeople,
      ledgerEntries: ledgerEntries,
      recurringExpenses: recurring,
      subscriptions: subscriptions,
      budgets: budgets,
      accounts: accounts,
      incomes: incomes,
    );
  }

  /// Lets user pick a .json backup file and returns parsed package preview
  Future<BackupPackage?> pickAndPreviewBackup({String? passphrase}) async {
    final raw = await pickBackupFileRaw();
    if (raw == null) return null;
    return parseBackupPackageAsync(raw, passphrase: passphrase);
  }

  /// Restores all entities with idempotent upserts and offline cache synchronization
  Future<void> restoreBackup(
    BackupPackage package, {
    void Function(double progress, String status)? onProgress,
  }) async {
    final client = _ref.read(supabaseClientProvider);
    final userId = client.auth.currentUser?.id;
    if (userId == null) throw Exception('Must be signed in to restore data');

    final cache = _ref.read(offlineCacheServiceProvider);
    final expenseRepo = _ref.read(expenseRepositoryProvider);
    final categoryNotifier = _ref.read(categoryProvider.notifier);
    final tagNotifier = _ref.read(tagsProvider.notifier);
    final ledgerRepo = _ref.read(ledgerRepositoryProvider);
    final recurringRepo = _ref.read(recurringExpenseRepositoryProvider);
    final subRepo = _ref.read(subscriptionRepositoryProvider);
    final budgetRepo = _ref.read(budgetRepositoryProvider);

    // 1. Restore Custom Categories (0% - 15%)
    onProgress?.call(0.05, 'Restoring custom categories...');
    for (final c in package.categories) {
      final effectiveCategory = c.copyWith(userId: userId);
      await cache.saveLocalCustomCategory(effectiveCategory);
      final iconData = c.icon != null && int.tryParse(c.icon!) != null
          // ignore: non_const_argument_for_const_parameter
          ? IconData(int.parse(c.icon!), fontFamily: 'MaterialIcons')
          : Icons.category_rounded;
      final colorData = c.color != null && int.tryParse(c.color!) != null
          ? Color(int.parse(c.color!))
          : const Color(0xFF6366F1);
      try {
        await categoryNotifier.createCustomCategory(
          c.name,
          iconData,
          colorData,
        );
      } catch (e, st) {
        reportNonFatal(e, st, 'backup.restore.category');
      }
    }

    // 2. Restore Tags (15% - 25%)
    onProgress?.call(0.15, 'Restoring tags...');
    final existingTags = _ref.read(tagsProvider).valueOrNull ?? [];
    for (final t in package.tags) {
      if (!existingTags.any((et) => et.name.toLowerCase() == t.name.toLowerCase())) {
        try {
          await tagNotifier.addTag(t.name);
        } catch (e, st) {
          reportNonFatal(e, st, 'backup.restore.tag');
        }
      }
    }

    // 3. Restore Ledger People (25% - 40%)
    onProgress?.call(0.25, 'Restoring ledger contacts...');
    final existingPeople = await ledgerRepo.fetchPeople(userId);
    final Map<String, String> personIdMap = {};

    for (final p in package.ledgerPeople) {
      final match = existingPeople.where((ep) => ep.name.toLowerCase() == p.name.toLowerCase()).firstOrNull;
      if (match != null) {
        personIdMap[p.id] = match.id;
      } else {
        final inserted = await ledgerRepo.insertPerson(p.copyWith(userId: userId));
        personIdMap[p.id] = inserted.id;
      }
    }

    // 4. Restore Ledger Entries (40% - 60%)
    onProgress?.call(0.40, 'Restoring ledger debts and history...');
    for (final e in package.ledgerEntries) {
      final remappedPersonId = personIdMap[e.personId] ?? e.personId;
      final entry = e.copyWith(userId: userId, personId: remappedPersonId);
      await ledgerRepo.insertEntry(entry);
    }

    // 5. Restore Recurring Expenses & Subscriptions (60% - 75%)
    onProgress?.call(0.60, 'Restoring recurring bills & subscriptions...');
    for (final r in package.recurringExpenses) {
      await recurringRepo.insert(r.userId != userId ? RecurringExpense(
        id: '',
        userId: userId,
        name: r.name,
        categoryId: r.categoryId,
        amount: r.amount,
        frequency: r.frequency,
        nextDate: r.nextDate,
        createdAt: r.createdAt,
      ) : r);
    }

    for (final s in package.subscriptions) {
      await subRepo.insert(s.userId != userId ? Subscription(
        id: '',
        userId: userId,
        name: s.name,
        amount: s.amount,
        categoryId: s.categoryId,
        billingCycle: s.billingCycle,
        nextRenewalDate: s.nextRenewalDate,
        isActive: s.isActive,
      ) : s);
    }

    // 6. Restore Budgets (75% - 85%)
    onProgress?.call(0.75, 'Restoring budgets...');
    for (final b in package.budgets) {
      try {
        await budgetRepo.insertBudget(b.copyWith(userId: userId));
      } catch (e, st) {
        // Duplicate budget scope is safe to ignore on idempotent restore.
        reportNonFatal(e, st, 'backup.restore.budget');
      }
    }

    // 6b. Restore Accounts (keep deterministic ID mapping for expenses/incomes)
    final accountRepo = _ref.read(accountRepositoryProvider);
    final existingAccounts = await accountRepo.fetchAll(userId);
    final Map<String, String> accountIdMap = {};
    for (final a in package.accounts) {
      final match = existingAccounts
          .where((ea) => ea.name.toLowerCase() == a.name.toLowerCase())
          .firstOrNull;
      if (match != null) {
        accountIdMap[a.id] = match.id;
      } else {
        final inserted = await accountRepo.insert(a.copyWith(userId: userId, id: ''));
        accountIdMap[a.id] = inserted.id;
      }
    }

    // 6c. Restore Incomes
    final incomeRepo = _ref.read(incomeRepositoryProvider);
    for (final inc in package.incomes) {
      final remappedAccountId =
          inc.accountId != null ? accountIdMap[inc.accountId] : null;
      await incomeRepo.insert(
        inc.copyWith(
          id: '',
          userId: userId,
          accountId: remappedAccountId,
          clearAccountId: remappedAccountId == null,
        ),
      );
    }

    // 7. Restore Expenses (85% - 100%)
    onProgress?.call(0.85, 'Restoring ${package.expenses.length} expenses...');
    final remappedExpenses = package.expenses.map((e) {
      return Expense(
        id: '',
        userId: userId,
        categoryId: e.categoryId,
        amount: e.amount,
        date: e.date,
        note: e.note,
        accountId: e.accountId != null ? accountIdMap[e.accountId] : null,
        createdAt: e.createdAt,
        tags: e.tags,
      );
    }).toList();

    if (remappedExpenses.isNotEmpty) {
      await expenseRepo.bulkInsert(remappedExpenses);
    }

    onProgress?.call(1.0, 'Finalizing sync...');

    // Invalidate Riverpod states
    _ref.read(expenseDataVersionProvider.notifier).state++;
    _ref.read(incomeDataVersionProvider.notifier).state++;
    _ref.invalidate(accountsProvider);
    _ref.invalidate(allIncomesProvider);
    _ref.invalidate(monthlyIncomesProvider);
    _ref.invalidate(allExpensesProvider);
    _ref.invalidate(monthlyExpensesProvider);
    _ref.invalidate(ledgerPeopleProvider);
    _ref.invalidate(tagsProvider);
    _ref.invalidate(categoryProvider);
    _ref.invalidate(homeBudgetsProvider);
    _ref.invalidate(monthlyBudgetsProvider);
    _ref.invalidate(recurringExpensesProvider);
    _ref.invalidate(subscriptionsProvider);
  }
}

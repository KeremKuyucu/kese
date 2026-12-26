import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_finance_tracker/data/local/app_database.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_account_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_budget_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_cpi_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_expense_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_income_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_merchant_logo_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_subscription_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_transfer_repository.dart';
import 'package:flutter_finance_tracker/data/remote/remote_table.dart';
import 'package:flutter_finance_tracker/data/remote/supabase_remote_datasource.dart';
import 'package:flutter_finance_tracker/data/sync/sync_service.dart';
import 'package:flutter_finance_tracker/domain/models/account.dart';
import 'package:flutter_finance_tracker/domain/models/budget.dart';
import 'package:flutter_finance_tracker/domain/models/cpi_index.dart';
import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/income.dart';
import 'package:flutter_finance_tracker/domain/models/merchant_logo.dart';
import 'package:flutter_finance_tracker/domain/models/subscription.dart';
import 'package:flutter_finance_tracker/domain/models/transfer.dart';
import 'package:flutter_finance_tracker/domain/models/sync_record.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// Server stand-in. Like the real one it stamps every write with its own time
/// and keeps deleted records, marked as such.
class _FakeRemoteDataSource implements RemoteDataSource {
  final Map<String, Map<String, SyncRecord>> _tables = {};
  final List<CpiIndex> cpiIndices = [];
  DateTime serverTime = DateTime.utc(2026, 12, 21, 10);
  bool shouldFail = false;

  /// Runs while an upsert is on its way, before its answer arrives.
  Future<void> Function()? duringUpsert;
  bool Function(SyncRecord record) isBad = (_) => false;

  final List<int> upsertSizes = [];
  final List<DateTime?> expenseFetches = [];
  int cpiFetches = 0;
  int purges = 0;

  Map<String, SyncRecord> _table(RemoteTable<SyncRecord> table) =>
      _tables.putIfAbsent(table.name, () => {});

  Map<String, T> _alive<T extends SyncRecord>(RemoteTable<T> table) => {
    for (final MapEntry(:key, :value) in _table(table).entries)
      if (value.deletedAt == null) key: value as T,
  };

  Map<String, Expense> get expenses => _alive(RemoteTables.expenses);
  Map<String, Income> get incomes => _alive(RemoteTables.incomes);
  Map<String, Account> get accounts => _alive(RemoteTables.accounts);
  Map<String, Transfer> get transfers => _alive(RemoteTables.transfers);
  Map<String, Budget> get budgets => _alive(RemoteTables.budgets);

  /// A write by another device.
  void put<T extends SyncRecord>(RemoteTable<T> table, T record) {
    _table(table)[record.id] = table.fromJson({
      ...jsonDecode(jsonEncode(table.toJson(record))) as Map<String, dynamic>,
      'updated_at': serverTime.toIso8601String(),
    });
  }

  /// A row removed directly in the database, without a trace.
  void removeRow(RemoteTable<SyncRecord> table, String id) =>
      _table(table).remove(id);

  void _connect() {
    if (shouldFail) throw Exception('SocketException: offline');
  }

  @override
  Future<List<T>> fetch<T extends SyncRecord>(
    RemoteTable<T> table, {
    DateTime? changedSince,
  }) async {
    _connect();
    if (table.name == 'expenses') expenseFetches.add(changedSince);
    return [
      for (final record in _table(table).values)
        if (changedSince == null
            ? record.deletedAt == null
            : !record.updatedAt.isBefore(changedSince))
          record as T,
    ];
  }

  @override
  Future<void> upsert<T extends SyncRecord>(
    RemoteTable<T> table,
    List<T> records,
  ) async {
    _connect();
    upsertSizes.add(records.length);
    if (records.any(isBad)) throw const RecordRejectedException('bad amount');
    for (final record in records) {
      put(table, record);
    }
    final during = duringUpsert;
    duringUpsert = null;
    await during?.call();
  }

  @override
  Future<void> markDeleted<T extends SyncRecord>(
    RemoteTable<T> table,
    T record,
  ) async {
    _connect();
    if (_table(table).containsKey(record.id)) put(table, record);
  }

  @override
  Future<void> purgeOldDeletions() async => purges++;

  @override
  Future<List<CpiIndex>> fetchCpiIndices() async {
    _connect();
    cpiFetches++;
    return List<CpiIndex>.from(cpiIndices);
  }
}

void main() {
  final now = DateTime(2026, 12, 21, 10, 0);

  late AppDatabase db;
  late DriftExpenseRepository expenseRepo;
  late DriftIncomeRepository incomeRepo;
  late DriftAccountRepository accountRepo;
  late DriftTransferRepository transferRepo;
  late DriftSubscriptionRepository subRepo;
  late DriftCpiRepository cpiRepo;
  late DriftBudgetRepository budgetRepo;
  late _FakeRemoteDataSource remote;
  late SyncService syncService;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    expenseRepo = DriftExpenseRepository(db: db, clock: () => now);
    incomeRepo = DriftIncomeRepository(db: db, clock: () => now);
    accountRepo = DriftAccountRepository(db: db, clock: () => now);
    transferRepo = DriftTransferRepository(db: db, clock: () => now);
    subRepo = DriftSubscriptionRepository(db: db, clock: () => now);
    cpiRepo = DriftCpiRepository(db: db);
    budgetRepo = DriftBudgetRepository(db: db, clock: () => now);
    remote = _FakeRemoteDataSource();
    syncService = SyncService(
      expenseRepository: expenseRepo,
      incomeRepository: incomeRepo,
      accountRepository: accountRepo,
      transferRepository: transferRepo,
      subscriptionRepository: subRepo,
      budgetRepository: budgetRepo,
      cpiRepository: cpiRepo,
      remoteDataSource: remote,
      isAuthenticated: () => true,
      clock: () => now,
    );
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'Drift repositories support CRUD, soft-delete, and budget persistence',
    () async {
      final expense = Expense(
        id: 'exp-1',
        date: DateTime(2026, 12, 20),
        description: 'Market',
        amount: 320.50,
        category: 'Market',
        createdAt: now,
        updatedAt: now,
      );
      await expenseRepo.addExpense(expense);
      expect((await expenseRepo.getExpenses()).length, 1);

      await expenseRepo.softDeleteExpense('exp-1');
      expect(await expenseRepo.getExpenses(), isEmpty);
      expect((await expenseRepo.synced.getUnsynced()).length, 1);

      final sub = Subscription(
        id: 'sub-1',
        name: 'Spotify',
        category: 'Medya & Eğlence',
        price: 59.99,
        billingCycle: BillingCycle.monthly,
        renewalDate: DateTime(2026, 12, 22),
        status: SubscriptionStatus.cancelled,
        createdAt: now,
        updatedAt: now,
      );
      await subRepo.addSubscription(sub);
      await subRepo.reactivateSubscription('sub-1');
      expect(
        (await subRepo.getSubscriptionById('sub-1'))?.status,
        SubscriptionStatus.active,
      );
      await subRepo.markAsPaid('sub-1');
      expect(
        (await subRepo.getSubscriptionById('sub-1'))?.renewalDate,
        DateTime(2027, 1, 22),
      );

      final budget = Budget(
        id: 'bud-1',
        name: 'Genel Bütçe',
        budgetType: BudgetType.expense,
        amountLimit: 15000,
        periodType: BudgetPeriodType.monthly,
        startDate: DateTime(2026, 12, 1),
        categoryFilterMode: CategoryFilterMode.include,
        categories: const ['Yeme-İçme'],
        createdAt: now,
        updatedAt: now,
      );
      await budgetRepo.addBudget(budget);
      final loadedBudgets = await budgetRepo.getBudgets();
      expect(loadedBudgets.length, 1);
      expect(
        loadedBudgets.first.categoryFilterMode,
        CategoryFilterMode.include,
      );
      expect(loadedBudgets.first.categories, ['Yeme-İçme']);
    },
  );

  test(
    'SyncService pushes local changes, pulls remote, and handles deletes',
    () async {
      // Seed remote data
      remote.put(
        RemoteTables.expenses,
        Expense(
          id: 'rem-exp-1',
          date: DateTime(2026, 12, 15),
          description: 'Remote Harcama',
          amount: 100,
          category: 'Diğer',
          createdAt: now,
          updatedAt: now,
          isSynced: true,
        ),
      );
      remote.cpiIndices.add(
        const CpiIndex(period: '2026-12', indexValue: 2680.5),
      );

      // Local unsynced expense
      await expenseRepo.addExpense(
        Expense(
          id: 'loc-exp-1',
          date: DateTime(2026, 12, 21),
          description: 'Local Kahve',
          amount: 95,
          category: 'Yeme-İçme',
          createdAt: now,
          updatedAt: now,
        ),
      );

      final result = await syncService.synchronize();
      expect(result.succeeded, isTrue);

      // Local was pushed to remote
      expect(remote.expenses.containsKey('loc-exp-1'), isTrue);
      // Remote was pulled into local Drift
      final localExpenses = await expenseRepo.getExpenses();
      expect(localExpenses.map((e) => e.id).toSet(), {
        'rem-exp-1',
        'loc-exp-1',
      });
      expect(localExpenses.every((e) => e.isSynced), isTrue);
      // CPI was pulled
      expect((await cpiRepo.getCpiIndices()).length, 1);

      // Soft delete locally -> pushes delete and purges tombstone
      await expenseRepo.softDeleteExpense('loc-exp-1');
      // Remote deletes rem-exp-1 -> reconciles local removal
      remote.removeRow(RemoteTables.expenses, 'rem-exp-1');

      final result2 = await syncService.synchronize();
      expect(result2.succeeded, isTrue);
      expect(remote.expenses, isEmpty);
      expect(await expenseRepo.getExpenses(), isEmpty);
      expect(await expenseRepo.synced.getUnsynced(), isEmpty);
    },
  );

  test(
    'SyncService syncs budgets two-way including soft-delete tombstones',
    () async {
      remote.put(
        RemoteTables.budgets,
        Budget(
          id: 'rem-bud-1',
          name: 'Uzak Bütçe',
          budgetType: BudgetType.expense,
          amountLimit: 9000,
          periodType: BudgetPeriodType.monthly,
          startDate: DateTime(2026, 12, 1),
          createdAt: now,
          updatedAt: now,
          isSynced: true,
        ),
      );

      final localBudget = Budget(
        id: 'loc-bud-1',
        name: 'Yerel Tasarruf',
        budgetType: BudgetType.savings,
        amountLimit: 20000,
        periodType: BudgetPeriodType.yearly,
        startDate: DateTime(2026, 12, 1),
        categoryFilterMode: CategoryFilterMode.exclude,
        categories: const ['Fatura'],
        createdAt: now,
        updatedAt: now,
      );
      await budgetRepo.addBudget(localBudget);

      final res1 = await syncService.synchronize();
      expect(res1.succeeded, isTrue);
      expect(remote.budgets.containsKey('loc-bud-1'), isTrue);
      expect((await budgetRepo.getBudgets()).length, 2);

      // Soft-delete locally -> pushes deleted_at tombstone to Supabase
      await budgetRepo.softDeleteBudget('loc-bud-1');
      final res2 = await syncService.synchronize();
      expect(res2.succeeded, isTrue);
      expect(remote.budgets.keys, ['rem-bud-1']);
      expect((await budgetRepo.getBudgets()).map((b) => b.id).toList(), [
        'rem-bud-1',
      ]);
      expect(await budgetRepo.synced.getUnsynced(), isEmpty);
    },
  );

  test('SyncService preserves unsynced local writes while offline', () async {
    remote.shouldFail = true;
    await expenseRepo.addExpense(
      Expense(
        id: 'offline-exp-1',
        date: DateTime(2026, 12, 21),
        description: 'Offline Alışveriş',
        amount: 450,
        category: 'Alışveriş',
        createdAt: now,
        updatedAt: now,
      ),
    );

    final result = await syncService.synchronize();
    expect(result.succeeded, isFalse);
    expect(result.pendingChanges, 1);
    expect((await expenseRepo.getExpenses()).length, 1);
    expect((await expenseRepo.synced.getUnsynced()).length, 1);
  });

  test('SyncService syncs incomes and expense subscription links', () async {
    final income = Income(
      id: 'inc-1',
      date: DateTime(2026, 12, 1),
      description: 'Maaş',
      amount: 50000,
      category: 'Maaş',
      createdAt: now,
      updatedAt: now,
    );
    await incomeRepo.saveIncome(income);
    await expenseRepo.addExpense(
      Expense(
        id: 'exp-linked',
        date: DateTime(2026, 12, 20),
        description: 'Spotify',
        amount: 60,
        category: 'Abonelik',
        subcategory: 'Müzik',
        bankDescription: 'SPOTIFY P1 4016',
        subscriptionId: 'sub-1',
        createdAt: now,
        updatedAt: now,
      ),
    );
    expect(await syncService.countPending(), 2);

    expect((await syncService.synchronize()).succeeded, isTrue);
    expect(await syncService.countPending(), 0);
    expect(remote.incomes['inc-1']?.amount, 50000);
    expect(remote.expenses['exp-linked']?.subscriptionId, 'sub-1');
    final linked = await expenseRepo.getExpenseById('exp-linked');
    expect(linked?.subcategory, 'Müzik');
    expect(linked?.bankDescription, 'SPOTIFY P1 4016');
    expect(
      (await expenseRepo.getExpenseById('exp-linked'))?.subscriptionId,
      'sub-1',
    );

    await incomeRepo.softDeleteIncome('inc-1');
    expect(await incomeRepo.getIncomes(), isEmpty);
    await syncService.synchronize();
    expect(remote.incomes, isEmpty);
    expect(await incomeRepo.synced.getUnsynced(), isEmpty);
  });

  test('countPending counts changes that could not be uploaded', () async {
    remote.shouldFail = true;
    await incomeRepo.saveIncome(
      Income(
        id: 'inc-offline',
        date: now,
        description: 'Burs',
        amount: 1000,
        category: 'Burs',
        createdAt: now,
        updatedAt: now,
      ),
    );
    final result = await syncService.synchronize();
    expect(result.succeeded, isFalse);
    expect(result.pendingChanges, 1);
    expect((await incomeRepo.getIncomes()).single.id, 'inc-offline');
  });

  test('accounts and the records paid from them are synced', () async {
    final account = Account(
      id: 'acc',
      name: 'Enpara Yatırım',
      kind: AccountKind.investment,
      bank: 'Enpara',
      ibanLast4: '1234',
      balance: 1500.5,
      balanceDate: DateTime(2026, 12, 20),
      balanceSetAt: now,
      isFromStatement: true,
      countedDayMoves: 100,
      createdAt: now,
      updatedAt: now,
    );
    await accountRepo.saveAccounts([account]);
    await expenseRepo.addExpense(
      Expense(
        id: 'paid',
        date: DateTime(2026, 12, 20),
        description: 'Kafe',
        amount: 60,
        category: 'Yeme-İçme',
        accountId: 'acc',
        createdAt: now,
        updatedAt: now,
      ),
    );
    expect(await syncService.countPending(), 2);
    expect((await syncService.synchronize()).succeeded, isTrue);
    expect(remote.expenses['paid']?.accountId, 'acc');

    final saved = (await accountRepo.getAccounts()).single;
    expect(
      (saved.kind, saved.bank, saved.ibanLast4, saved.balance),
      (AccountKind.investment, 'Enpara', '1234', 1500.5),
    );
    expect((saved.balanceDate, saved.balanceSetAt), (account.balanceDate, now));
    expect((saved.isFromStatement, saved.countedDayMoves), (true, 100));

    await accountRepo.softDeleteAccount('acc');
    await syncService.synchronize();
    expect(remote.accounts, isEmpty);
    expect(await syncService.countPending(), 0);
  });

  test('transfers are synced with an account left open', () async {
    final transfer = Transfer(
      id: 't',
      date: DateTime(2026, 12, 20),
      amount: 700,
      fromAccountId: 'acc',
      note: 'NAYS',
      createdAt: now,
      updatedAt: now,
    );
    await transferRepo.saveTransfer(transfer);
    expect(await syncService.countPending(), 1);
    expect((await syncService.synchronize()).succeeded, isTrue);
    expect(await syncService.countPending(), 0);
    final saved = (await transferRepo.getTransfers()).single;
    expect(
      (saved.date, saved.amount, saved.note, saved.createdAt),
      (transfer.date, 700, 'NAYS', now),
    );
    expect((saved.fromAccountId, saved.toAccountId), ('acc', null));

    await transferRepo.softDeleteTransfer('t');
    await syncService.synchronize();
    expect(remote.transfers, isEmpty);
    expect(await transferRepo.getTransfers(), isEmpty);
  });

  Expense expense(String id, {double amount = 10, String name = 'Market'}) =>
      Expense(
        id: id,
        date: DateTime(2026, 12, 20),
        description: name,
        amount: amount,
        category: 'Market',
        createdAt: now,
        updatedAt: now,
      );

  Future<double?> localAmount(String id) async =>
      (await expenseRepo.getExpenseById(id))?.amount;

  group('changes made while a sync is running', () {
    test('an edit is sent too instead of being lost', () async {
      await expenseRepo.addExpense(expense('e'));
      remote.duringUpsert = () =>
          expenseRepo.updateExpense(expense('e', amount: 25));
      await syncService.synchronize(scope: SyncScope.push);
      expect(remote.expenses['e']?.amount, 10);
      expect(await syncService.countPending(), 1);

      await syncService.synchronize();
      expect(remote.expenses['e']?.amount, 25);
      expect(await localAmount('e'), 25);
    });

    test('undoing a deletion brings the record back', () async {
      await expenseRepo.addExpense(expense('e'));
      await syncService.synchronize();
      await expenseRepo.softDeleteExpense('e');
      remote.duringUpsert = () => expenseRepo.addExpense(expense('e'));
      await syncService.synchronize();
      await syncService.synchronize();
      expect(remote.expenses.keys, ['e']);
      expect(await localAmount('e'), 10);
    });

    test('a request joins the running sync and widens it', () async {
      await expenseRepo.addExpense(expense('e'));
      remote.put(RemoteTables.expenses, expense('other'));
      final first = syncService.synchronize(scope: SyncScope.push);
      final second = syncService.synchronize();
      expect((await second).succeeded, isTrue);
      await first;
      expect(await localAmount('other'), 10);
    });
  });

  group('records the server refuses', () {
    setUp(() => remote.isBad = (r) => r is Expense && r.amount < 0);

    test('do not hold up the others', () async {
      for (var i = 0; i < 9; i++) {
        await expenseRepo.addExpense(expense('e$i'));
      }
      await expenseRepo.addExpense(expense('bad', amount: -1, name: 'Bozuk'));
      await budgetRepo.addBudget(
        Budget(
          id: 'b',
          name: 'Bütçe',
          budgetType: BudgetType.expense,
          amountLimit: 100,
          periodType: BudgetPeriodType.monthly,
          startDate: now,
          createdAt: now,
          updatedAt: now,
        ),
      );
      remote.put(RemoteTables.expenses, expense('other'));

      final result = await syncService.synchronize();
      expect(result.succeeded, isTrue);
      expect(result.rejectedMessage, '1 kayıt gönderilemedi: Bozuk');
      expect(remote.expenses, hasLength(10));
      expect(remote.budgets.keys, ['b']);
      expect(await localAmount('other'), 10);
      expect(await localAmount('bad'), -1);

      // Not sent again and again in the background.
      remote.upsertSizes.clear();
      await syncService.synchronize(scope: SyncScope.push);
      expect(remote.upsertSizes, isEmpty);

      await expenseRepo.updateExpense(expense('bad', amount: 5));
      final fixed = await syncService.synchronize(scope: SyncScope.push);
      expect(fixed.rejected, isEmpty);
      expect(remote.expenses['bad']?.amount, 5);
    });

    test('can still be deleted', () async {
      await expenseRepo.addExpense(expense('bad', amount: -1));
      await syncService.synchronize();
      await expenseRepo.softDeleteExpense('bad');
      final result = await syncService.synchronize(scope: SyncScope.push);
      expect(result.rejected, isEmpty);
      expect(await syncService.countPending(), 0);
    });

    test('are told apart from connection and server problems', () {
      bool isRejection(String code, [String message = '']) =>
          isRecordRejection(PostgrestException(message: message, code: code));
      expect(isRejection('23514'), isTrue);
      expect(isRejection('22P02'), isTrue);
      expect(isRejection('42501', 'violates row-level security'), isTrue);
      expect(isRejection('42501', 'permission denied for table'), isFalse);
      expect(isRejection('PGRST301'), isFalse);
      expect(isRejection('503'), isFalse);
    });
  });

  group('only what changed is transferred', () {
    test('a local change is sent without downloading', () async {
      await syncService.synchronize();
      remote.expenseFetches.clear();
      for (var i = 0; i < 450; i++) {
        await expenseRepo.addExpense(expense('e$i'));
      }
      remote.upsertSizes.clear();
      await syncService.synchronize(scope: SyncScope.push);
      expect(remote.upsertSizes, [200, 200, 50]);
      expect(remote.expenses, hasLength(450));
      expect(remote.expenseFetches, isEmpty);
    });

    test('edits and deletions of another device arrive', () async {
      for (final id in ['a', 'b', 'c']) {
        remote.put(RemoteTables.expenses, expense(id));
      }
      await syncService.synchronize(scope: SyncScope.changes);
      expect(remote.expenseFetches, [null]);

      remote.serverTime = DateTime.utc(2026, 12, 21, 12);
      remote.put(RemoteTables.expenses, expense('a', amount: 99));
      remote.put(RemoteTables.expenses, expense('b').copyWith(deletedAt: now));
      await syncService.synchronize(scope: SyncScope.changes);
      expect(
        remote.expenseFetches.last?.toUtc(),
        DateTime.utc(2026, 12, 21, 9, 58),
      );
      expect(await localAmount('a'), 99);
      expect(await localAmount('b'), isNull);
      expect(await localAmount('c'), 10);
    });

    test('a row removed in the database goes with a full sync', () async {
      remote.put(RemoteTables.expenses, expense('a'));
      await syncService.synchronize();
      remote.removeRow(RemoteTables.expenses, 'a');
      await syncService.synchronize(scope: SyncScope.changes);
      expect(await localAmount('a'), 10);
      await syncService.synchronize();
      expect(await localAmount('a'), isNull);
      expect(remote.purges, 2);
    });

    test('everything is compared after a long absence', () async {
      var today = now;
      final service = SyncService(
        expenseRepository: expenseRepo,
        incomeRepository: incomeRepo,
        accountRepository: accountRepo,
        transferRepository: transferRepo,
        subscriptionRepository: subRepo,
        budgetRepository: budgetRepo,
        cpiRepository: cpiRepo,
        remoteDataSource: remote,
        isAuthenticated: () => true,
        clock: () => today,
      );
      remote.put(RemoteTables.expenses, expense('a'));
      await service.synchronize(scope: SyncScope.changes);
      await service.synchronize(scope: SyncScope.changes);
      expect(remote.expenseFetches.last, isNotNull);
      expect(remote.cpiFetches, 1);

      // The deletion mark itself is already gone from the server.
      remote.removeRow(RemoteTables.expenses, 'a');
      today = now.add(const Duration(days: 81));
      await service.synchronize(scope: SyncScope.changes);
      expect(remote.expenseFetches.last, isNull);
      expect(await localAmount('a'), isNull);
      expect(remote.cpiFetches, 2);
    });

    test('a local edit wins over an older one on the server', () async {
      remote.put(RemoteTables.expenses, expense('a'));
      await syncService.synchronize();
      remote.put(RemoteTables.expenses, expense('a', amount: 20));
      await expenseRepo.updateExpense(expense('a', amount: 30));
      await syncService.synchronize(scope: SyncScope.changes);
      expect(remote.expenses['a']?.amount, 30);
      expect(await localAmount('a'), 30);
    });

    test('an interrupted download is repeated in full', () async {
      remote.put(RemoteTables.expenses, expense('a'));
      remote.shouldFail = true;
      final failed = await syncService.synchronize(scope: SyncScope.changes);
      expect(failed.succeeded, isFalse);
      remote.shouldFail = false;
      await syncService.synchronize(scope: SyncScope.changes);
      expect(remote.expenseFetches, [null]);
      expect(await localAmount('a'), 10);
    });
  });

  test('every table keeps its fields through the server format', () async {
    final sub = Subscription(
      id: 's',
      name: 'Spotify',
      category: 'Medya',
      price: 60,
      billingCycle: BillingCycle.monthly,
      renewalDate: DateTime(2026, 12, 22),
      status: SubscriptionStatus.active,
      createdAt: now,
      updatedAt: now,
    );
    await subRepo.addSubscription(sub);
    await syncService.synchronize();
    remote.serverTime = DateTime.utc(2026, 12, 21, 12);
    remote.put(RemoteTables.subscriptions, sub.copyWith(price: 75));
    await syncService.synchronize(scope: SyncScope.changes);
    expect((await subRepo.getSubscriptions()).single.price, 75);
    await subRepo.softDeleteSubscription('s');
    await syncService.synchronize();
    expect(await subRepo.getSubscriptions(), isEmpty);
    for (final table in <RemoteTable<SyncRecord>>[
      RemoteTables.expenses,
      RemoteTables.incomes,
      RemoteTables.accounts,
      RemoteTables.transfers,
      RemoteTables.subscriptions,
      RemoteTables.budgets,
    ]) {
      expect(table.columns, contains('updated_at, deleted_at'));
    }
  });

  /// Back to the shape before version 7.
  Future<void> dropAccounts(AppDatabase db) async {
    await db.customStatement('DROP TABLE sync_checkpoints');
    await db.customStatement('DROP TABLE account_entries');
    await db.customStatement('DROP TABLE transfer_entries');
    for (final table in ['expense_entries', 'income_entries']) {
      await db.customStatement('ALTER TABLE $table DROP COLUMN account_id');
    }
  }

  test('Upgrading a version 6 database adds accounts', () async {
    final dir = await Directory.systemTemp.createTemp('kese_migration');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/kese.sqlite');
    final old = AppDatabase(NativeDatabase(file));
    await dropAccounts(old);
    await old.customStatement('PRAGMA user_version = 6');
    await old.close();

    final upgraded = AppDatabase(NativeDatabase(file));
    addTearDown(upgraded.close);
    expect(await DriftAccountRepository(db: upgraded).getAccounts(), isEmpty);
    expect(await DriftTransferRepository(db: upgraded).getTransfers(), isEmpty);
    expect(await DriftExpenseRepository(db: upgraded).getExpenses(), isEmpty);
    expect(await DriftIncomeRepository(db: upgraded).getIncomes(), isEmpty);
  });

  test('Upgrading a version 3 database keeps existing expenses', () async {
    final dir = await Directory.systemTemp.createTemp('kese_migration');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/kese.sqlite');

    final old = AppDatabase(NativeDatabase(file));
    await DriftExpenseRepository(db: old, clock: () => now).addExpense(
      Expense(
        id: 'old-exp',
        date: DateTime(2026, 12, 20),
        description: 'Market',
        amount: 320.5,
        category: 'Market',
        createdAt: now,
        updatedAt: now,
      ),
    );
    // Recreate the shape of the version 3 schema.
    await old.customStatement('DROP TABLE income_entries');
    await old.customStatement(
      'ALTER TABLE expense_entries DROP COLUMN subscription_id',
    );
    await old.customStatement('DROP TABLE account_entries');
    await old.customStatement('DROP TABLE transfer_entries');
    await old.customStatement('DROP TABLE sync_checkpoints');
    for (final column in ['bank_description', 'subcategory', 'account_id']) {
      await old.customStatement(
        'ALTER TABLE expense_entries DROP COLUMN $column',
      );
    }
    await old.customStatement('PRAGMA user_version = 3');
    await old.close();

    final upgraded = AppDatabase(NativeDatabase(file));
    addTearDown(upgraded.close);
    final expense = (await DriftExpenseRepository(
      db: upgraded,
    ).getExpenses()).single;
    expect(expense.id, 'old-exp');
    expect(expense.amount, 320.5);
    expect(expense.subscriptionId, isNull);
    expect(await DriftIncomeRepository(db: upgraded).getIncomes(), isEmpty);
  });

  test('Upgrading a version 4 database keeps incomes', () async {
    final dir = await Directory.systemTemp.createTemp('kese_migration');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/kese.sqlite');
    final income = Income(
      id: 'old-income',
      date: DateTime(2026, 12, 6),
      description: 'KYK',
      amount: 4000,
      category: 'Maaş',
      createdAt: now,
      updatedAt: now,
    );

    final old = AppDatabase(NativeDatabase(file));
    await DriftIncomeRepository(db: old).saveIncome(income);
    await old.customStatement(
      'ALTER TABLE income_entries DROP COLUMN repeat_day',
    );
    await dropAccounts(old);
    for (final column in [
      'income_entries DROP COLUMN bank_description',
      'expense_entries DROP COLUMN bank_description',
      'expense_entries DROP COLUMN subcategory',
    ]) {
      await old.customStatement('ALTER TABLE $column');
    }
    await old.customStatement('PRAGMA user_version = 4');
    await old.close();

    final upgraded = AppDatabase(NativeDatabase(file));
    addTearDown(upgraded.close);
    final repo = DriftIncomeRepository(db: upgraded);
    expect((await repo.getIncomes()).single.amount, 4000);
    await repo.saveIncome(income.copyWith(repeatDay: 6));
    expect((await repo.getIncomes()).single.repeatDay, 6);
  });

  test('Upgrading a version 5 database keeps records', () async {
    final dir = await Directory.systemTemp.createTemp('kese_migration');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/kese.sqlite');
    final expense = Expense(
      id: 'e',
      date: DateTime(2026, 12, 6),
      description: 'Market',
      amount: 40,
      category: 'Market',
      createdAt: now,
      updatedAt: now,
    );
    final old = AppDatabase(NativeDatabase(file));
    await DriftExpenseRepository(db: old).addExpense(expense);
    await dropAccounts(old);
    for (final column in [
      'income_entries DROP COLUMN bank_description',
      'expense_entries DROP COLUMN bank_description',
      'expense_entries DROP COLUMN subcategory',
    ]) {
      await old.customStatement('ALTER TABLE $column');
    }
    await old.customStatement('PRAGMA user_version = 5');
    await old.close();

    final upgraded = AppDatabase(NativeDatabase(file));
    addTearDown(upgraded.close);
    final repo = DriftExpenseRepository(db: upgraded);
    expect((await repo.getExpenses()).single.amount, 40);
    await repo.updateExpense(expense.copyWith(bankDescription: 'X 1517'));
    expect((await repo.getExpenses()).single.bankDescription, 'X 1517');
    expect(await DriftIncomeRepository(db: upgraded).getIncomes(), isEmpty);
  });

  test(
    'Expense/Subscription/CpiIndex parse numeric strings from PostgREST',
    () {
      final expense = Expense.fromJson({
        'id': 'e-str',
        'date': '2026-12-21',
        'description': 'String Numeric',
        'amount': '1250.50',
        'currency': 'TRY',
        'category': 'Diğer',
        'installment': null,
        'created_at': '2026-12-21T10:00:00Z',
      });
      expect(expense.amount, 1250.50);

      final sub = Subscription.fromJson({
        'id': 's-str',
        'name': 'Test',
        'price': '217.99',
        'renewal_date': '2026-12-22',
        'created_at': '2026-12-21T10:00:00Z',
        'updated_at': '2026-12-21T10:00:00Z',
      });
      expect(sub.price, 217.99);

      final cpi = CpiIndex.fromJson({
        'period': '2026-12',
        'index_value': '2684.50',
      });
      expect(cpi.indexValue, 2684.50);
    },
  );

  test(
    'DriftMerchantLogoRepository supports upsert, getByKey, and searchCached',
    () async {
      final logoRepo = DriftMerchantLogoRepository(db: db);

      await logoRepo.upsert(
        MerchantLogo(
          normalizedKey: 'turkish coffee co',
          displayName: 'Turkish Coffee Co',
          domain: 'turkishcoffee.com',
          logoUrl:
              'https://cdn.brandfetch.io/domain/turkishcoffee.com/icon.png',
          fallbackLogoUrl: 'https://www.google.com/s2/favicons?domain=turkishcoffee.com&sz=128',
          source: MerchantLogoSource.brandfetchSearch,
          notFound: false,
          updatedAt: now,
        ),
      );
      await logoRepo.upsert(
        MerchantLogo(
          normalizedKey: 'mahalle kasabi',
          source: MerchantLogoSource.notFound,
          notFound: true,
          updatedAt: now,
        ),
      );

      final hit = await logoRepo.getByKey('turkish coffee co');
      expect(hit, isNotNull);
      expect(hit!.domain, 'turkishcoffee.com');
      expect(hit.source, MerchantLogoSource.brandfetchSearch);
      expect(hit.notFound, isFalse);

      final miss = await logoRepo.getByKey('mahalle kasabi');
      expect(miss, isNotNull);
      expect(miss!.notFound, isTrue);

      final searchHits = await logoRepo.searchCached('coffee');
      expect(searchHits.length, 1);
      expect(searchHits.first.domain, 'turkishcoffee.com');

      // Negative cache entries must not appear in autocomplete searchCached.
      expect(await logoRepo.searchCached('mahalle'), isEmpty);
    },
  );
}

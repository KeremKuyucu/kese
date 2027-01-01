import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_finance_tracker/core/telemetry/telemetry_service.dart';
import 'package:flutter_finance_tracker/data/local/app_database.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_account_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_budget_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_cpi_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_expense_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_fund_lot_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_fund_price_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_income_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_merchant_logo_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_statement_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_subscription_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_transfer_repository.dart';
import 'package:flutter_finance_tracker/data/remote/remote_table.dart';
import 'package:flutter_finance_tracker/data/remote/supabase_remote_datasource.dart';
import 'package:flutter_finance_tracker/data/sync/sync_service.dart';
import 'package:flutter_finance_tracker/domain/models/account.dart';
import 'package:flutter_finance_tracker/domain/models/budget.dart';
import 'package:flutter_finance_tracker/domain/models/cpi_index.dart';
import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/fund_lot.dart';
import 'package:flutter_finance_tracker/domain/models/fund_price.dart';
import 'package:flutter_finance_tracker/domain/models/income.dart';
import 'package:flutter_finance_tracker/domain/models/merchant_logo.dart';
import 'package:flutter_finance_tracker/domain/models/subscription.dart';
import 'package:flutter_finance_tracker/domain/models/transfer.dart';
import 'package:flutter_finance_tracker/domain/models/sync_record.dart';
import 'package:flutter_finance_tracker/features/incomes/recurring_incomes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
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

  /// Runs while a download is on its way, before its answer arrives.
  Future<void> Function()? duringFetch;

  /// Runs while records about to be sent are compared with the server's.
  Future<void> Function()? duringCheck;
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
    final answer = [
      for (final record in _table(table).values)
        if (changedSince == null
            ? record.deletedAt == null
            : !record.updatedAt.isBefore(changedSince))
          record as T,
    ];
    final during = duringFetch;
    duringFetch = null;
    await during?.call();
    return answer;
  }

  @override
  Future<List<T>> fetchByIds<T extends SyncRecord>(
    RemoteTable<T> table,
    List<String> ids,
  ) async {
    _connect();
    final answer = [for (final id in ids) ?_table(table)[id] as T?];
    final during = duringCheck;
    duringCheck = null;
    await during?.call();
    return answer;
  }

  @override
  Future<Map<String, DateTime>> upsert<T extends SyncRecord>(
    RemoteTable<T> table,
    List<T> records,
  ) async {
    _connect();
    upsertSizes.add(records.length);
    if (records.any(isBad)) throw const RecordRejectedException('bad amount');
    for (final record in records) {
      put(table, record);
    }
    final written = {
      for (final record in records)
        record.id: _table(table)[record.id]!.updatedAt,
    };
    final during = duringUpsert;
    duringUpsert = null;
    await during?.call();
    return written;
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
  late DriftFundLotRepository lotRepo;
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
    lotRepo = DriftFundLotRepository(db: db, clock: () => now);
    subRepo = DriftSubscriptionRepository(db: db, clock: () => now);
    cpiRepo = DriftCpiRepository(db: db);
    budgetRepo = DriftBudgetRepository(db: db, clock: () => now);
    remote = _FakeRemoteDataSource();
    syncService = SyncService(
      expenseRepository: expenseRepo,
      incomeRepository: incomeRepo,
      accountRepository: accountRepo,
      transferRepository: transferRepo,
      fundLotRepository: lotRepo,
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

  test('SyncService reports unexpected errors by type only', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final sent = <String>[];
    void configure({required bool enabled}) => TelemetryService.configure(
      app: 'test_app',
      isEnabled: () => enabled,
      userId: () => 'user-id',
      sendErrorText: false,
      client: MockClient((request) async {
        sent.add(request.body);
        return http.Response('{}', 201);
      }),
    );
    configure(enabled: true);
    addTearDown(() => configure(enabled: false));
    TelemetryService.start();

    remote.shouldFail = true;
    await syncService.synchronize();
    remote.shouldFail = false;
    for (final error in [
      http.ClientException('Connection closed'),
      TimeoutException('slow'),
    ]) {
      remote.duringFetch = () async => throw error;
      await syncService.synchronize();
    }
    await pumpEventQueue();
    expect(sent, isEmpty);

    remote.duringFetch = () async =>
        throw const FormatException('Migros 123,45 TL');
    expect((await syncService.synchronize()).succeeded, isFalse);
    await pumpEventQueue();
    final body = jsonDecode(sent.single) as Map<String, dynamic>;
    expect(body['event'], 'sync_failed');
    expect(body['message'], 'FormatException');
    expect(sent.single, isNot(contains('Migros')));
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

  test('which statements a balance contains stays on this device', () async {
    final counted = CountedStatements(
      balance: 1500.5,
      setAt: now,
      since: DateTime(2026, 12, 10),
      accounts: {'bank': (until: DateTime(2026, 12, 20), dayMoves: -300)},
    );
    final account = Account(
      id: 'acc',
      name: 'Enpara Yatırım',
      kind: AccountKind.investment,
      bank: 'Enpara',
      balance: 1500.5,
      balanceDate: DateTime(2026, 12, 20),
      balanceSetAt: now,
      isFromStatement: true,
      countedStatements: counted,
      createdAt: now,
      updatedAt: now,
    );
    await accountRepo.saveAccounts([account]);
    // The server does not have it and sends the record back without it.
    expect((await syncService.synchronize()).succeeded, isTrue);
    expect(remote.accounts['acc']!.countedStatements, isNull);
    final saved = (await accountRepo.getAccounts()).single;
    expect(saved.isSynced, isTrue);
    expect(saved.countedStatements, counted);
    expect(saved.countedStatements!.isFor(saved), isTrue);

    // A balance set elsewhere is not the one it was noted for.
    remote.serverTime = remote.serverTime.add(const Duration(hours: 1));
    remote.put(
      RemoteTables.accounts,
      account.withBalance(
        1700,
        date: DateTime(2026, 12, 21),
        setAt: now.add(const Duration(hours: 1)),
        isFromStatement: true,
      ),
    );
    await syncService.synchronize();
    final changed = (await accountRepo.getAccounts()).single;
    expect(changed.balance, 1700);
    expect(changed.countedStatements!.isFor(changed), isFalse);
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

  test('days stay the same in another time zone', () async {
    final day = DateTime(2026, 12, 20);
    final createdAt = DateTime(2026, 12, 20, 9);
    await expenseRepo.addExpense(expense('r'));
    await incomeRepo.saveIncome(
      Income(
        id: 'r',
        date: day,
        description: 'Maaş',
        amount: 1,
        category: 'Maaş',
        createdAt: createdAt,
        updatedAt: createdAt,
      ),
    );
    await accountRepo.saveAccounts([
      Account(
        id: 'r',
        name: 'Enpara',
        balance: 1,
        balanceDate: day,
        balanceSetAt: createdAt,
        createdAt: createdAt,
        updatedAt: createdAt,
      ),
    ]);
    await transferRepo.saveTransfer(
      Transfer(
        id: 'r',
        date: day,
        amount: 1,
        createdAt: createdAt,
        updatedAt: createdAt,
      ),
    );
    await subRepo.addSubscription(
      Subscription(
        id: 'r',
        name: 'Spotify',
        renewalDate: day,
        createdAt: createdAt,
        updatedAt: createdAt,
      ),
    );
    await budgetRepo.addBudget(
      Budget(
        id: 'r',
        name: 'Bütçe',
        budgetType: BudgetType.expense,
        amountLimit: 1,
        periodType: BudgetPeriodType.custom,
        startDate: day,
        endDate: day,
        createdAt: createdAt,
        updatedAt: createdAt,
      ),
    );

    // Midnight where the record was saved is another hour of the day here.
    for (final hours in [-11, -9.5, -3, -2, -0.25, 0, 1, 5.75, 11]) {
      final stored =
          day
              .add(Duration(minutes: (hours * 60).round()))
              .millisecondsSinceEpoch ~/
          1000;
      for (final column in [
        'expense_entries SET date',
        'income_entries SET date',
        'account_entries SET balance_date',
        'transfer_entries SET date',
        'subscription_entries SET renewal_date',
        'budget_entries SET start_date',
        'budget_entries SET end_date',
      ]) {
        await db.customStatement('UPDATE $column = $stored');
      }
      final budget = (await budgetRepo.getBudgets()).single;
      expect(
        [
          (await expenseRepo.getExpenses()).single.date,
          (await incomeRepo.getIncomes()).single.date,
          (await accountRepo.getAccounts()).single.balanceDate,
          (await transferRepo.getTransfers()).single.date,
          (await subRepo.getSubscriptions()).single.renewalDate,
          budget.startDate,
          budget.endDate,
        ],
        everyElement(day),
        reason: '$hours hours',
      );
    }
  });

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

  group('when two devices change the same record', () {
    late DateTime time;
    late DriftExpenseRepository phone;

    setUp(() async {
      phone = DriftExpenseRepository(db: db, clock: () => time);
      remote.serverTime = DateTime.utc(2026, 12, 21, 10);
      remote.put(RemoteTables.expenses, expense('a'));
      await syncService.synchronize();
    });

    /// What the other device did, which the server heard about right away.
    void elsewhere(DateTime at, {double amount = 10, bool isDeleted = false}) {
      remote.serverTime = at;
      remote.put(
        RemoteTables.expenses,
        expense('a', amount: amount).copyWith(deletedAt: isDeleted ? at : null),
      );
    }

    Future<(double?, double?, int)> afterSync() async {
      remote.serverTime = DateTime.utc(2026, 12, 21, 18);
      final result = await syncService.synchronize(scope: SyncScope.changes);
      expect(result.succeeded, isTrue);
      return (
        remote.expenses['a']?.amount,
        await localAmount('a'),
        await syncService.countPending(),
      );
    }

    test('an old offline edit does not undo a deletion', () async {
      time = DateTime.utc(2026, 12, 21, 11);
      await phone.updateExpense(expense('a', amount: 30));
      elsewhere(DateTime.utc(2026, 12, 21, 12), isDeleted: true);
      expect(await afterSync(), (null, null, 0));
    });

    test('an edit made after the deletion brings the record back', () async {
      elsewhere(DateTime.utc(2026, 12, 21, 12), isDeleted: true);
      time = DateTime.utc(2026, 12, 21, 13);
      await phone.updateExpense(expense('a', amount: 30));
      expect(await afterSync(), (30, 30, 0));
    });

    test('a deletion counts from when it was made, not sent', () async {
      // The other device was offline from 12:00 to 15:00.
      remote.serverTime = DateTime.utc(2026, 12, 21, 15);
      remote.put(
        RemoteTables.expenses,
        expense('a').copyWith(deletedAt: DateTime.utc(2026, 12, 21, 12)),
      );
      time = DateTime.utc(2026, 12, 21, 13);
      await phone.updateExpense(expense('a', amount: 30));
      expect(await afterSync(), (30, 30, 0));
    });

    test('the newer of two edits stays', () async {
      time = DateTime.utc(2026, 12, 21, 11);
      await phone.updateExpense(expense('a', amount: 30));
      elsewhere(DateTime.utc(2026, 12, 21, 12), amount: 20);
      expect(await afterSync(), (20, 20, 0));

      elsewhere(DateTime.utc(2026, 12, 21, 19), amount: 40);
      time = DateTime.utc(2026, 12, 21, 20);
      await phone.updateExpense(expense('a', amount: 50));
      expect(await afterSync(), (50, 50, 0));
    });

    test('an old offline deletion does not remove a newer edit', () async {
      time = DateTime.utc(2026, 12, 21, 11);
      await phone.softDeleteExpense('a');
      elsewhere(DateTime.utc(2026, 12, 21, 12), amount: 20);
      expect(await afterSync(), (20, 20, 0));
    });

    test('the record is kept when the clocks are too close to tell', () async {
      time = DateTime.utc(2026, 12, 21, 11);
      await phone.updateExpense(expense('a', amount: 30));
      elsewhere(DateTime.utc(2026, 12, 21, 11, 2), isDeleted: true);
      expect(await afterSync(), (30, 30, 0));
    });

    test('a slow phone clock does not lose edits of this phone', () async {
      // The server says 14:00 while the phone still says 9:00.
      remote.serverTime = DateTime.utc(2026, 12, 21, 14);
      time = DateTime.utc(2026, 12, 21, 9);
      await phone.updateExpense(expense('a', amount: 30));
      await syncService.synchronize(scope: SyncScope.push);
      time = DateTime.utc(2026, 12, 21, 9, 5);
      await phone.updateExpense(expense('a', amount: 31));
      expect(await afterSync(), (31, 31, 0));
    });

    test('an edit made during the comparison is not lost', () async {
      time = DateTime.utc(2026, 12, 21, 11);
      await phone.updateExpense(expense('a', amount: 30));
      elsewhere(DateTime.utc(2026, 12, 21, 12), amount: 20);
      remote.duringCheck = () async {
        time = DateTime.utc(2026, 12, 21, 13);
        await phone.updateExpense(expense('a', amount: 31));
      };
      expect((await afterSync()).$2, 31);
      expect(await afterSync(), (31, 31, 0));
    });
  });

  group('a monthly income', () {
    late DriftIncomeRepository phone;
    late Income december;
    final payday = DateTime(2027, 1, 6, 9);
    var time = payday;

    /// Another device changes [income] at this time.
    void elsewhere(Income income, DateTime at) {
      remote.serverTime = at.toUtc();
      remote.put(RemoteTables.incomes, income);
    }

    setUp(() async {
      time = payday;
      phone = DriftIncomeRepository(db: db, clock: () => time);
      december = Income(
        id: 'kyk',
        date: DateTime(2026, 12, 6),
        description: 'KYK',
        amount: 4000,
        category: 'Burs',
        repeatDay: 6,
        createdAt: DateTime(2026, 12, 6, 9),
        updatedAt: DateTime(2026, 12, 6, 9),
      );
      elsewhere(december, DateTime(2026, 12, 6, 9));
      await syncService.synchronize();
    });

    Future<void> addDue() async => phone.saveIncomes(
      planRecurringIncomes(await phone.getIncomes(), payday),
      isAutomatic: true,
    );

    Future<List<(DateTime, double, int?)>> afterSync() async {
      remote.serverTime = payday.add(const Duration(hours: 8)).toUtc();
      final result = await syncService.synchronize(scope: SyncScope.changes);
      expect(result.succeeded, isTrue);
      expect(await syncService.countPending(), 0);
      List<(DateTime, double, int?)> rows(Iterable<Income> incomes) =>
          [for (final i in incomes) (i.date, i.amount, i.repeatDay)]
            ..sort((a, b) => a.$1.compareTo(b.$1));
      final local = rows(await phone.getIncomes());
      expect(rows(remote.incomes.values), local);
      return local;
    }

    final december6 = DateTime(2026, 12, 6);
    final january6 = DateTime(2027, 1, 6);

    test('goes on from a device that was offline', () async {
      await addDue();
      expect(await afterSync(), [(december6, 4000, null), (january6, 4000, 6)]);
    });

    test('stopped elsewhere does not start again', () async {
      elsewhere(
        december.copyWith(clearRepeatDay: true),
        DateTime(2026, 12, 20),
      );
      await addDue();
      expect(await phone.getIncomes(), hasLength(2));
      expect(await afterSync(), [(december6, 4000, null)]);
      await addDue();
      expect(await phone.getIncomes(), hasLength(1));
    });

    test('deleted elsewhere does not start again', () async {
      elsewhere(
        december.copyWith(deletedAt: DateTime(2026, 12, 20)),
        DateTime(2026, 12, 20),
      );
      await addDue();
      expect(await afterSync(), isEmpty);
    });

    test('stopped elsewhere in the new month stays stopped', () async {
      final plan = planRecurringIncomes([december], payday);
      elsewhere(plan.first, payday);
      elsewhere(plan.last.copyWith(clearRepeatDay: true), payday);
      await addDue();
      expect(await afterSync(), [
        (december6, 4000, null),
        (january6, 4000, null),
      ]);
    });

    test('goes on with the amount entered elsewhere', () async {
      elsewhere(december.copyWith(amount: 5000), DateTime(2026, 12, 20));
      await addDue();
      expect(await afterSync(), [(december6, 5000, 6)]);
      await addDue();
      expect(await afterSync(), [(december6, 5000, null), (january6, 5000, 6)]);
    });

    test('is not started again by a later edit of an old record', () async {
      elsewhere(
        december.copyWith(clearRepeatDay: true),
        DateTime(2026, 12, 20),
      );
      time = DateTime(2027, 1, 3);
      await phone.saveIncome(december.copyWith(amount: 4100));
      await addDue();
      expect(await afterSync(), [(december6, 4100, null)]);
    });

    test('keeps what was typed into the new record', () async {
      elsewhere(
        december.copyWith(clearRepeatDay: true),
        DateTime(2026, 12, 20),
      );
      await addDue();
      final january = (await phone.getIncomes()).first;
      await phone.saveIncome(january.copyWith(amount: 4500));
      expect(await afterSync(), [
        (december6, 4000, null),
        (january6, 4500, null),
      ]);
    });
  });

  group('signing out while a sync is running', () {
    Future<void> signOut() async {
      syncService.endSession();
      await db.clearRemoteCachedTables();
    }

    Future<List<String>> localIds() async => [
      for (final e in await expenseRepo.getExpenses()) e.id,
    ];

    test('drops what is still being downloaded', () async {
      remote.put(RemoteTables.expenses, expense('a'));
      remote.duringFetch = signOut;
      final result = await syncService.synchronize();
      expect(result.succeeded, isFalse);
      expect(result.errorMessage, isNull);
      expect(await localIds(), isEmpty);
    });

    test('gives the next account a sync of its own', () async {
      remote.put(RemoteTables.expenses, expense('a'));
      late Future<SyncResult> next;
      remote.duringFetch = () async {
        await signOut();
        // The server now answers for the other account.
        remote.removeRow(RemoteTables.expenses, 'a');
        remote.serverTime = DateTime.utc(2026, 12, 20);
        remote.put(RemoteTables.expenses, expense('b'));
        next = syncService.synchronize(scope: SyncScope.changes);
      };
      await syncService.synchronize(scope: SyncScope.changes);
      expect((await next).succeeded, isTrue);
      expect(await localIds(), ['b']);
    });

    test('does not send the remaining records to the next account', () async {
      for (var i = 0; i < 201; i++) {
        await expenseRepo.addExpense(expense('e$i'));
      }
      remote.duringUpsert = signOut;
      await syncService.synchronize();
      expect(remote.upsertSizes, [200]);
    });
  });

  group('saving a statement', () {
    late DriftStatementRepository statements;
    var mutations = 0;

    setUp(() {
      mutations = 0;
      statements = DriftStatementRepository(
        db: db,
        expenses: expenseRepo,
        incomes: incomeRepo,
        accounts: accountRepo,
        clock: () => now,
        onLocalMutation: () => mutations++,
      );
    });

    Future<void> save() => statements.saveStatement(
      expenses: [expense('e1'), expense('e2')],
      incomes: [
        Income(
          id: 'i',
          date: now,
          description: 'Maaş',
          amount: 45000,
          category: 'Maaş',
          createdAt: now,
          updatedAt: now,
        ),
      ],
      accounts: const [],
    );

    test('stores everything and syncs once', () async {
      await save();
      expect(await expenseRepo.getExpenses(), hasLength(2));
      expect(await incomeRepo.getIncomes(), hasLength(1));
      expect(await syncService.countPending(), 3);
      expect(mutations, 1);
    });

    test('stores nothing when a part of it fails', () async {
      await db.customStatement(
        'CREATE TRIGGER full BEFORE INSERT ON income_entries '
        "BEGIN SELECT RAISE(ABORT, 'disk full'); END",
      );
      await expectLater(save(), throwsA(anything));
      expect(await expenseRepo.getExpenses(), isEmpty);
      expect(mutations, 0);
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
        fundLotRepository: lotRepo,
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
      RemoteTables.fundLots,
      RemoteTables.subscriptions,
      RemoteTables.budgets,
    ]) {
      expect(table.columns, contains('updated_at, deleted_at'));
    }
  });

  test('a subscription due on the 31st returns to it after February', () async {
    await subRepo.addSubscription(
      Subscription(
        id: 's',
        name: 'Spotify',
        renewalDate: DateTime(2027, 1, 31),
        createdAt: now,
        updatedAt: now,
      ),
    );
    Future<DateTime> pay() async {
      await subRepo.markAsPaid('s');
      // Through the server and back, as on another device.
      await syncService.synchronize();
      await db.clearRemoteCachedTables();
      await syncService.synchronize();
      return (await subRepo.getSubscriptions()).single.renewalDate;
    }

    expect(
      [await pay(), await pay(), await pay(), await pay()],
      [
        DateTime(2027, 2, 28),
        DateTime(2027, 3, 31),
        DateTime(2027, 4, 30),
        DateTime(2027, 5, 31),
      ],
    );
  });

  /// Back to the shape before version 12.
  Future<void> dropSyncVersions(AppDatabase db) =>
      db.customStatement('DROP TABLE sync_versions');

  /// Back to the shape before version 11.
  Future<void> dropCountedStatements(AppDatabase db) async {
    await dropSyncVersions(db);
    await db.customStatement(
      'ALTER TABLE account_entries DROP COLUMN counted_statements',
    );
  }

  /// Back to the shape before version 10.
  Future<void> dropRenewalDay(AppDatabase db) async {
    await dropCountedStatements(db);
    await db.customStatement(
      'ALTER TABLE subscription_entries DROP COLUMN renewal_day',
    );
  }

  /// Back to the shape before version 7.
  Future<void> dropAccounts(AppDatabase db) async {
    await dropRenewalDay(db);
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

  final lot = FundLot(
    id: 'lot',
    accountId: 'inv',
    kind: FundKind.gold,
    fundCode: 'TTA',
    units: 1029.2851,
    cost: 600,
    boughtOn: DateTime(2026, 12, 18),
    paidFromBalance: true,
    createdAt: now,
    updatedAt: now,
  );

  test('fund purchases are synced with everything they have', () async {
    await lotRepo.saveLot(lot);
    await syncService.synchronize();
    // Through the server and back, as on another device.
    await db.clearRemoteCachedTables();
    expect(await lotRepo.getLots(), isEmpty);
    await syncService.synchronize();
    final saved = (await lotRepo.getLots()).single;
    expect(
      (saved.accountId, saved.kind, saved.fundCode, saved.units, saved.cost),
      ('inv', FundKind.gold, 'TTA', 1029.2851, 600),
    );
    expect(saved.boughtOn, DateTime(2026, 12, 18));
    expect(saved.paidFromBalance, isTrue);

    await lotRepo.softDeleteLot('lot');
    await syncService.synchronize();
    expect(await lotRepo.getLots(), isEmpty);
  });

  test('the last known fund price outlives failures', () async {
    final repo = DriftFundPriceRepository(db: db);
    await repo.noteFailure('TTA', attemptedAt: now);
    expect(await repo.getPrices(), isEmpty);

    final price = FundPrice(
      code: 'TTA',
      date: DateTime(2026, 12, 18),
      price: 0.574855,
    );
    await repo.savePrice(price, fetchedAt: now);
    await repo.noteFailure(
      'TTA',
      attemptedAt: now.add(const Duration(days: 1)),
    );
    // An older answer does not take its place either.
    await repo.savePrice(
      FundPrice(code: 'TTA', date: DateTime(2026, 12, 17), price: 0.570337),
      fetchedAt: now.add(const Duration(days: 2)),
    );
    expect(await repo.getPrices(), {'TTA': price});

    await db.clearRemoteCachedTables();
    expect(await repo.getPrices(), isEmpty);
  });

  test(
    'Upgrading a version 12 database leaves every balance as it is',
    () async {
      final dir = await Directory.systemTemp.createTemp('kese_migration');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/kese.sqlite');
      final old = AppDatabase(NativeDatabase(file));
      final repo = DriftAccountRepository(db: old, clock: () => now);
      await repo.saveAccounts([
        for (final (id, kind, balance) in [
          ('inv', AccountKind.investment, 4085.53),
          ('bank', AccountKind.bank, 231.26),
        ])
          Account(
            id: id,
            name: id,
            kind: kind,
            bank: 'Enpara',
            balance: balance,
            balanceDate: DateTime(2026, 12, 20),
            balanceSetAt: now,
            createdAt: now,
            updatedAt: now,
          ),
      ]);
      final before = await repo.getAccounts();
      await old.customStatement('DROP TABLE fund_lot_entries');
      await old.customStatement('DROP TABLE fund_price_entries');
      await old.customStatement('PRAGMA user_version = 12');
      await old.close();

      final upgraded = AppDatabase(NativeDatabase(file));
      addTearDown(upgraded.close);
      expect(await DriftAccountRepository(db: upgraded).getAccounts(), before);
      final lots = DriftFundLotRepository(db: upgraded, clock: () => now);
      expect(await lots.getLots(), isEmpty);
      await lots.saveLot(lot);
      expect((await lots.getLots()).single.fundCode, 'TTA');
    },
  );

  test('Upgrading a version 11 database can sync', () async {
    final dir = await Directory.systemTemp.createTemp('kese_migration');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/kese.sqlite');
    final old = AppDatabase(NativeDatabase(file));
    await DriftExpenseRepository(db: old).addExpense(expense('e'));
    await dropSyncVersions(old);
    await old.customStatement('PRAGMA user_version = 11');
    await old.close();

    final upgraded = AppDatabase(NativeDatabase(file));
    addTearDown(upgraded.close);
    final synced = DriftExpenseRepository(db: upgraded).synced;
    final pending = await synced.getUnsynced();
    expect(pending.single.id, 'e');
    expect(await synced.readVersions(['e']), isEmpty);
    final time = DateTime.utc(2026, 12, 21, 10, 0, 0, 0, 7);
    await synced.confirmPushed(pending, {'e': time});
    expect(await synced.readVersions(['e']), {'e': time});
  });

  test('Upgrading a version 10 database keeps accounts', () async {
    final dir = await Directory.systemTemp.createTemp('kese_migration');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/kese.sqlite');
    final old = AppDatabase(NativeDatabase(file));
    await DriftAccountRepository(db: old).saveAccounts([
      Account(
        id: 'acc',
        name: 'Enpara',
        balance: 750,
        balanceDate: DateTime(2026, 12, 20),
        balanceSetAt: now,
        createdAt: now,
        updatedAt: now,
      ),
    ]);
    await dropCountedStatements(old);
    await old.customStatement('PRAGMA user_version = 10');
    await old.close();

    final upgraded = AppDatabase(NativeDatabase(file));
    addTearDown(upgraded.close);
    final account = (await DriftAccountRepository(
      db: upgraded,
    ).getAccounts()).single;
    expect((account.name, account.balance), ('Enpara', 750));
    expect(account.countedStatements, isNull);
  });

  test('Upgrading a version 9 database keeps subscriptions', () async {
    final dir = await Directory.systemTemp.createTemp('kese_migration');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/kese.sqlite');
    final old = AppDatabase(NativeDatabase(file));
    await DriftSubscriptionRepository(db: old).addSubscription(
      Subscription(
        id: 's',
        name: 'Spotify',
        renewalDate: DateTime(2027, 1, 31),
        createdAt: now,
        updatedAt: now,
      ),
    );
    await dropRenewalDay(old);
    await old.customStatement('PRAGMA user_version = 9');
    await old.close();

    final upgraded = AppDatabase(NativeDatabase(file));
    addTearDown(upgraded.close);
    final repo = DriftSubscriptionRepository(db: upgraded);
    await repo.markAsPaid('s');
    final sub = (await repo.getSubscriptions()).single;
    expect((sub.renewalDate, sub.renewalDay), (DateTime(2027, 2, 28), 31));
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
    await dropRenewalDay(old);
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

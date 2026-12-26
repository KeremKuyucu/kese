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
import 'package:flutter_finance_tracker/data/remote/supabase_remote_datasource.dart';
import 'package:flutter_finance_tracker/data/sync/sync_service.dart';
import 'package:flutter_finance_tracker/domain/models/account.dart';
import 'package:flutter_finance_tracker/domain/models/budget.dart';
import 'package:flutter_finance_tracker/domain/models/cpi_index.dart';
import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/income.dart';
import 'package:flutter_finance_tracker/domain/models/merchant_logo.dart';
import 'package:flutter_finance_tracker/domain/models/subscription.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeRemoteDataSource implements RemoteDataSource {
  final Map<String, Expense> expenses = {};
  final Map<String, Income> incomes = {};
  final Map<String, Account> accounts = {};
  final Map<String, Subscription> subscriptions = {};
  final Map<String, Budget> budgets = {};
  final List<CpiIndex> cpiIndices = [];
  bool shouldFail = false;

  @override
  Future<List<Expense>> fetchExpenses() async {
    if (shouldFail) throw Exception('SocketException: offline');
    return expenses.values.toList();
  }

  @override
  Future<void> upsertExpense(Expense expense) async {
    if (shouldFail) throw Exception('SocketException: offline');
    expenses[expense.id] = expense.copyWith(isSynced: true);
  }

  @override
  Future<void> deleteExpense(String id) async {
    if (shouldFail) throw Exception('SocketException: offline');
    expenses.remove(id);
  }

  @override
  Future<List<Income>> fetchIncomes() async {
    if (shouldFail) throw Exception('SocketException: offline');
    return incomes.values.toList();
  }

  @override
  Future<void> upsertIncome(Income income) async {
    if (shouldFail) throw Exception('SocketException: offline');
    incomes[income.id] = income.copyWith(isSynced: true);
  }

  @override
  Future<void> deleteIncome(String id) async {
    if (shouldFail) throw Exception('SocketException: offline');
    incomes.remove(id);
  }

  @override
  Future<List<Account>> fetchAccounts() async => accounts.values.toList();

  @override
  Future<void> upsertAccount(Account account) async {
    accounts[account.id] = account.copyWith(isSynced: true);
  }

  @override
  Future<void> deleteAccount(String id) async => accounts.remove(id);

  @override
  Future<List<Subscription>> fetchSubscriptions() async {
    if (shouldFail) throw Exception('SocketException: offline');
    return subscriptions.values.toList();
  }

  @override
  Future<void> upsertSubscription(Subscription subscription) async {
    if (shouldFail) throw Exception('SocketException: offline');
    subscriptions[subscription.id] = subscription.copyWith(isSynced: true);
  }

  @override
  Future<void> deleteSubscription(String id) async {
    if (shouldFail) throw Exception('SocketException: offline');
    subscriptions.remove(id);
  }

  @override
  Future<List<Budget>> fetchBudgets() async {
    if (shouldFail) throw Exception('SocketException: offline');
    return budgets.values.toList();
  }

  @override
  Future<void> upsertBudget(Budget budget) async {
    if (shouldFail) throw Exception('SocketException: offline');
    budgets[budget.id] = budget.copyWith(isSynced: true);
  }

  @override
  Future<List<CpiIndex>> fetchCpiIndices() async {
    if (shouldFail) throw Exception('SocketException: offline');
    return List<CpiIndex>.from(cpiIndices);
  }
}

void main() {
  final now = DateTime(2026, 12, 21, 10, 0);

  late AppDatabase db;
  late DriftExpenseRepository expenseRepo;
  late DriftIncomeRepository incomeRepo;
  late DriftAccountRepository accountRepo;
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
    subRepo = DriftSubscriptionRepository(db: db, clock: () => now);
    cpiRepo = DriftCpiRepository(db: db);
    budgetRepo = DriftBudgetRepository(db: db, clock: () => now);
    remote = _FakeRemoteDataSource();
    syncService = SyncService(
      expenseRepository: expenseRepo,
      incomeRepository: incomeRepo,
      accountRepository: accountRepo,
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

  test('Drift repositories support CRUD, soft-delete, and budget persistence', () async {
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
    expect((await expenseRepo.getUnsyncedExpenses()).length, 1);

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
    expect(loadedBudgets.first.categoryFilterMode, CategoryFilterMode.include);
    expect(loadedBudgets.first.categories, ['Yeme-İçme']);
  });

  test('SyncService pushes local changes, pulls remote, and handles deletes', () async {
    // Seed remote data
    remote.expenses['rem-exp-1'] = Expense(
      id: 'rem-exp-1',
      date: DateTime(2026, 12, 15),
      description: 'Remote Harcama',
      amount: 100,
      category: 'Diğer',
      createdAt: now,
      updatedAt: now,
      isSynced: true,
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
    expect(localExpenses.map((e) => e.id).toSet(), {'rem-exp-1', 'loc-exp-1'});
    expect(localExpenses.every((e) => e.isSynced), isTrue);
    // CPI was pulled
    expect((await cpiRepo.getCpiIndices()).length, 1);

    // Soft delete locally -> pushes delete and purges tombstone
    await expenseRepo.softDeleteExpense('loc-exp-1');
    // Remote deletes rem-exp-1 -> reconciles local removal
    remote.expenses.remove('rem-exp-1');

    final result2 = await syncService.synchronize();
    expect(result2.succeeded, isTrue);
    expect(remote.expenses, isEmpty);
    expect(await expenseRepo.getExpenses(), isEmpty);
    expect(await expenseRepo.getUnsyncedExpenses(), isEmpty);
  });

  test('SyncService syncs budgets two-way including soft-delete tombstones', () async {
    remote.budgets['rem-bud-1'] = Budget(
      id: 'rem-bud-1',
      name: 'Uzak Bütçe',
      budgetType: BudgetType.expense,
      amountLimit: 9000,
      periodType: BudgetPeriodType.monthly,
      startDate: DateTime(2026, 12, 1),
      createdAt: now,
      updatedAt: now,
      isSynced: true,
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
    expect(remote.budgets['loc-bud-1']?.deletedAt, isNotNull);
    expect((await budgetRepo.getBudgets()).map((b) => b.id).toList(), [
      'rem-bud-1',
    ]);
    expect(await budgetRepo.getUnsyncedBudgets(), isEmpty);
  });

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
    expect((await expenseRepo.getUnsyncedExpenses()).length, 1);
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
    expect(await incomeRepo.getUnsyncedIncomes(), isEmpty);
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

  /// Back to the shape before version 7.
  Future<void> dropAccounts(AppDatabase db) async {
    await db.customStatement('DROP TABLE account_entries');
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

  test('Expense/Subscription/CpiIndex parse numeric strings from PostgREST', () {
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
  });

  test('DriftMerchantLogoRepository supports upsert, getByKey, and searchCached', () async {
    final logoRepo = DriftMerchantLogoRepository(db: db);

    await logoRepo.upsert(
      MerchantLogo(
        normalizedKey: 'turkish coffee co',
        displayName: 'Turkish Coffee Co',
        domain: 'turkishcoffee.com',
        logoUrl: 'https://cdn.brandfetch.io/domain/turkishcoffee.com/icon.png',
        fallbackLogoUrl:
            'https://www.google.com/s2/favicons?domain=turkishcoffee.com&sz=128',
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
  });
}

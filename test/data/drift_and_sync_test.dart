import 'package:drift/native.dart';
import 'package:flutter_finance_tracker/data/local/app_database.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_budget_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_cpi_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_expense_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_merchant_logo_repository.dart';
import 'package:flutter_finance_tracker/data/local/repositories/drift_subscription_repository.dart';
import 'package:flutter_finance_tracker/data/remote/supabase_remote_datasource.dart';
import 'package:flutter_finance_tracker/data/sync/sync_service.dart';
import 'package:flutter_finance_tracker/domain/models/budget.dart';
import 'package:flutter_finance_tracker/domain/models/cpi_index.dart';
import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/merchant_logo.dart';
import 'package:flutter_finance_tracker/domain/models/subscription.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeRemoteDataSource implements RemoteDataSource {
  final Map<String, Expense> expenses = {};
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
  late DriftSubscriptionRepository subRepo;
  late DriftCpiRepository cpiRepo;
  late DriftBudgetRepository budgetRepo;
  late _FakeRemoteDataSource remote;
  late SyncService syncService;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    expenseRepo = DriftExpenseRepository(db: db, clock: () => now);
    subRepo = DriftSubscriptionRepository(db: db, clock: () => now);
    cpiRepo = DriftCpiRepository(db: db);
    budgetRepo = DriftBudgetRepository(db: db, clock: () => now);
    remote = _FakeRemoteDataSource();
    syncService = SyncService(
      expenseRepository: expenseRepo,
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
      category: 'Pazar / Market',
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
      categories: const ['Faturalar'],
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

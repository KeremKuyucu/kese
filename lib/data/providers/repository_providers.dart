import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/cpi_calculator.dart';
import '../../domain/models/account.dart';
import '../../domain/models/budget.dart';
import '../../domain/models/cpi_index.dart';
import '../../domain/models/expense.dart';
import '../../domain/models/fund_lot.dart';
import '../../domain/models/fund_price.dart';
import '../../domain/models/income.dart';
import '../../domain/models/subscription.dart';
import '../../domain/models/transfer.dart';
import '../../domain/repositories/account_repository.dart';
import '../../domain/repositories/budget_repository.dart';
import '../../domain/repositories/cpi_repository.dart';
import '../../domain/repositories/expense_repository.dart';
import '../../domain/repositories/fund_lot_repository.dart';
import '../../domain/repositories/fund_price_repository.dart';
import '../../domain/repositories/income_repository.dart';
import '../../domain/repositories/statement_repository.dart';
import '../../domain/repositories/subscription_repository.dart';
import '../../domain/repositories/transfer_repository.dart';
import '../../features/auth/auth_providers.dart';
import '../local/app_database.dart';
import '../local/repositories/drift_account_repository.dart';
import '../local/repositories/drift_budget_repository.dart';
import '../local/repositories/drift_cpi_repository.dart';
import '../local/repositories/drift_expense_repository.dart';
import '../local/repositories/drift_fund_lot_repository.dart';
import '../local/repositories/drift_fund_price_repository.dart';
import '../local/repositories/drift_income_repository.dart';
import '../local/repositories/drift_statement_repository.dart';
import '../local/repositories/drift_subscription_repository.dart';
import '../local/repositories/drift_transfer_repository.dart';
import '../remote/supabase_remote_datasource.dart';
import '../sync/sync_service.dart';

/// Current reference clock provider (easily overridden in tests).
final nowProvider = Provider<DateTime>((ref) => DateTime.now());

/// The time right now, for telling apart what happened within one day.
/// [nowProvider] stands still while the app is open.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Local SQLite database provider (returns `null` only if overridden in tests).
final appDatabaseProvider = Provider<AppDatabase?>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final remoteDataSourceProvider = Provider<RemoteDataSource?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return SupabaseRemoteDataSource(client);
});

final _driftExpenseRepositoryProvider = Provider<DriftExpenseRepository?>((
  ref,
) {
  final db = ref.watch(appDatabaseProvider);
  if (db == null) {
    return null;
  }
  return DriftExpenseRepository(
    db: db,
    clock: ref.watch(clockProvider),
    onLocalMutation: () => ref.read(syncControllerProvider.notifier).syncSilently(),
  );
});

final _driftIncomeRepositoryProvider = Provider<DriftIncomeRepository?>((ref) {
  final db = ref.watch(appDatabaseProvider);
  if (db == null) {
    return null;
  }
  return DriftIncomeRepository(
    db: db,
    clock: ref.watch(clockProvider),
    onLocalMutation: () =>
        ref.read(syncControllerProvider.notifier).syncSilently(),
  );
});

final _driftAccountRepositoryProvider = Provider<DriftAccountRepository?>((
  ref,
) {
  final db = ref.watch(appDatabaseProvider);
  if (db == null) {
    return null;
  }
  return DriftAccountRepository(
    db: db,
    clock: ref.watch(clockProvider),
    onLocalMutation: () =>
        ref.read(syncControllerProvider.notifier).syncSilently(),
  );
});

final _driftTransferRepositoryProvider = Provider<DriftTransferRepository?>((
  ref,
) {
  final db = ref.watch(appDatabaseProvider);
  if (db == null) {
    return null;
  }
  return DriftTransferRepository(
    db: db,
    clock: ref.watch(clockProvider),
    onLocalMutation: () =>
        ref.read(syncControllerProvider.notifier).syncSilently(),
  );
});

final _driftFundLotRepositoryProvider = Provider<DriftFundLotRepository?>((
  ref,
) {
  final db = ref.watch(appDatabaseProvider);
  if (db == null) {
    return null;
  }
  return DriftFundLotRepository(
    db: db,
    clock: ref.watch(clockProvider),
    onLocalMutation: () =>
        ref.read(syncControllerProvider.notifier).syncSilently(),
  );
});

final _driftSubscriptionRepositoryProvider =
    Provider<DriftSubscriptionRepository?>((ref) {
      final db = ref.watch(appDatabaseProvider);
      if (db == null) {
        return null;
      }
      return DriftSubscriptionRepository(
        db: db,
        clock: ref.watch(clockProvider),
        onLocalMutation: () =>
            ref.read(syncControllerProvider.notifier).syncSilently(),
      );
    });

final _driftBudgetRepositoryProvider = Provider<DriftBudgetRepository?>((ref) {
  final db = ref.watch(appDatabaseProvider);
  if (db == null) {
    return null;
  }
  return DriftBudgetRepository(
    db: db,
    clock: ref.watch(clockProvider),
    onLocalMutation: () =>
        ref.read(syncControllerProvider.notifier).syncSilently(),
  );
});

final _driftCpiRepositoryProvider = Provider<DriftCpiRepository?>((ref) {
  final db = ref.watch(appDatabaseProvider);
  if (db == null) {
    return null;
  }
  return DriftCpiRepository(db: db);
});

final syncServiceProvider = Provider<SyncService?>((ref) {
  final expenseRepo = ref.watch(_driftExpenseRepositoryProvider);
  final incomeRepo = ref.watch(_driftIncomeRepositoryProvider);
  final accountRepo = ref.watch(_driftAccountRepositoryProvider);
  final transferRepo = ref.watch(_driftTransferRepositoryProvider);
  final fundLotRepo = ref.watch(_driftFundLotRepositoryProvider);
  final subRepo = ref.watch(_driftSubscriptionRepositoryProvider);
  final budgetRepo = ref.watch(_driftBudgetRepositoryProvider);
  final cpiRepo = ref.watch(_driftCpiRepositoryProvider);
  final remote = ref.watch(remoteDataSourceProvider);
  if (expenseRepo == null ||
      incomeRepo == null ||
      accountRepo == null ||
      transferRepo == null ||
      fundLotRepo == null ||
      subRepo == null ||
      budgetRepo == null ||
      cpiRepo == null ||
      remote == null) {
    return null;
  }
  return SyncService(
    expenseRepository: expenseRepo,
    incomeRepository: incomeRepo,
    accountRepository: accountRepo,
    transferRepository: transferRepo,
    fundLotRepository: fundLotRepo,
    subscriptionRepository: subRepo,
    budgetRepository: budgetRepo,
    cpiRepository: cpiRepo,
    remoteDataSource: remote,
    isAuthenticated: () => ref.read(currentUserProvider) != null,
    clock: ref.watch(clockProvider),
  );
});

final statementRepositoryProvider = Provider<StatementRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final expenses = ref.watch(_driftExpenseRepositoryProvider);
  final incomes = ref.watch(_driftIncomeRepositoryProvider);
  final accounts = ref.watch(_driftAccountRepositoryProvider);
  if (db == null || expenses == null || incomes == null || accounts == null) {
    throw StateError('appDatabaseProvider overridden without statementRepositoryProvider');
  }
  return DriftStatementRepository(
    db: db,
    expenses: expenses,
    incomes: incomes,
    accounts: accounts,
    clock: ref.watch(clockProvider),
    onLocalMutation: () =>
        ref.read(syncControllerProvider.notifier).syncSilently(),
  );
});

final expenseRepositoryProvider = Provider<ExpenseRepository>((ref) {
  final driftRepo = ref.watch(_driftExpenseRepositoryProvider);
  if (driftRepo == null) {
    throw StateError('appDatabaseProvider overridden without expenseRepositoryProvider');
  }
  return driftRepo;
});

final incomeRepositoryProvider = Provider<IncomeRepository>((ref) {
  final driftRepo = ref.watch(_driftIncomeRepositoryProvider);
  if (driftRepo == null) {
    throw StateError('appDatabaseProvider overridden without incomeRepositoryProvider');
  }
  return driftRepo;
});

final accountRepositoryProvider = Provider<AccountRepository>((ref) {
  final driftRepo = ref.watch(_driftAccountRepositoryProvider);
  if (driftRepo == null) {
    throw StateError('appDatabaseProvider overridden without accountRepositoryProvider');
  }
  return driftRepo;
});

final transferRepositoryProvider = Provider<TransferRepository>((ref) {
  final driftRepo = ref.watch(_driftTransferRepositoryProvider);
  if (driftRepo == null) {
    throw StateError('appDatabaseProvider overridden without transferRepositoryProvider');
  }
  return driftRepo;
});

final fundLotRepositoryProvider = Provider<FundLotRepository>((ref) {
  final driftRepo = ref.watch(_driftFundLotRepositoryProvider);
  if (driftRepo == null) {
    throw StateError('appDatabaseProvider overridden without fundLotRepositoryProvider');
  }
  return driftRepo;
});

final fundPriceRepositoryProvider = Provider<FundPriceRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  if (db == null) {
    throw StateError('appDatabaseProvider overridden without fundPriceRepositoryProvider');
  }
  return DriftFundPriceRepository(db: db);
});

final subscriptionRepositoryProvider = Provider<SubscriptionRepository>((ref) {
  final driftRepo = ref.watch(_driftSubscriptionRepositoryProvider);
  if (driftRepo == null) {
    throw StateError(
      'appDatabaseProvider overridden without subscriptionRepositoryProvider',
    );
  }
  return driftRepo;
});

final cpiRepositoryProvider = Provider<CpiRepository>((ref) {
  final driftRepo = ref.watch(_driftCpiRepositoryProvider);
  if (driftRepo == null) {
    throw StateError('appDatabaseProvider overridden without cpiRepositoryProvider');
  }
  return driftRepo;
});

final budgetRepositoryProvider = Provider<BudgetRepository>((ref) {
  final driftRepo = ref.watch(_driftBudgetRepositoryProvider);
  if (driftRepo == null) {
    throw StateError('appDatabaseProvider overridden without budgetRepositoryProvider');
  }
  return driftRepo;
});

final expensesStreamProvider = StreamProvider<List<Expense>>((ref) {
  return ref.watch(expenseRepositoryProvider).watchExpenses();
});

final incomesStreamProvider = StreamProvider<List<Income>>((ref) {
  return ref.watch(incomeRepositoryProvider).watchIncomes();
});

final accountsStreamProvider = StreamProvider<List<Account>>((ref) {
  return ref.watch(accountRepositoryProvider).watchAccounts();
});

final transfersStreamProvider = StreamProvider<List<Transfer>>((ref) {
  return ref.watch(transferRepositoryProvider).watchTransfers();
});

final fundLotsStreamProvider = StreamProvider<List<FundLot>>((ref) {
  return ref.watch(fundLotRepositoryProvider).watchLots();
});

/// Last known prices by fund code.
final fundPricesStreamProvider = StreamProvider<Map<String, FundPrice>>((ref) {
  return ref.watch(fundPriceRepositoryProvider).watchPrices();
});

final subscriptionsStreamProvider = StreamProvider<List<Subscription>>((ref) {
  return ref.watch(subscriptionRepositoryProvider).watchSubscriptions();
});

final cpiIndicesStreamProvider = StreamProvider<List<CpiIndex>>((ref) {
  return ref.watch(cpiRepositoryProvider).watchCpiIndices();
});

final budgetsStreamProvider = StreamProvider<List<Budget>>((ref) {
  return ref.watch(budgetRepositoryProvider).watchBudgets();
});

final cpiCalculatorProvider = Provider<CpiCalculator>((ref) {
  final indices = ref.watch(cpiIndicesStreamProvider).value ?? const [];
  return CpiCalculator(indices);
});

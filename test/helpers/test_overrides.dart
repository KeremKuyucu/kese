import 'dart:async';

import 'package:flutter_finance_tracker/data/providers/repository_providers.dart';
import 'package:flutter_finance_tracker/data/remote/brand_logo_remote_datasource.dart';
import 'package:flutter_finance_tracker/data/remote/fund_price_source.dart';
import 'package:flutter_finance_tracker/domain/models/account.dart';
import 'package:flutter_finance_tracker/domain/models/fund_lot.dart';
import 'package:flutter_finance_tracker/domain/models/fund_price.dart';
import 'package:flutter_finance_tracker/domain/models/income.dart';
import 'package:flutter_finance_tracker/domain/models/transfer.dart';
import 'package:flutter_finance_tracker/domain/repositories/account_repository.dart';
import 'package:flutter_finance_tracker/domain/repositories/budget_repository.dart';
import 'package:flutter_finance_tracker/domain/repositories/expense_repository.dart';
import 'package:flutter_finance_tracker/domain/repositories/income_repository.dart';
import 'package:flutter_finance_tracker/domain/repositories/merchant_logo_repository.dart';
import 'package:flutter_finance_tracker/domain/repositories/statement_repository.dart';
import 'package:flutter_finance_tracker/domain/repositories/subscription_repository.dart';
import 'package:flutter_finance_tracker/features/auth/auth_providers.dart';
import 'package:flutter_finance_tracker/features/auth/auth_service.dart';
import 'package:flutter_finance_tracker/features/funds/fund_providers.dart';
import 'package:flutter_finance_tracker/features/merchants/merchant_logo_providers.dart';
import 'package:flutter_riverpod/misc.dart';

import 'in_memory_repositories.dart';
import 'test_fixtures.dart';

/// Deterministic in-memory [AuthService] for widget tests.
class FakeAuthService implements AuthService {
  FakeAuthService({AuthUser? initialUser}) : _currentUser = initialUser;

  AuthUser? _currentUser;
  final StreamController<AuthUser?> _controller =
      StreamController<AuthUser?>.broadcast();

  static const AuthUser defaultUser = AuthUser(
    id: 'test-user-id',
    email: 'kerem@kuyucu.dev',
    displayName: 'Kerem Kuyucu',
  );

  @override
  AuthUser? get currentUser => _currentUser;

  @override
  Stream<AuthUser?> watchAuthUser() {
    return Stream<AuthUser?>.multi((multi) {
      multi.add(_currentUser);
      final sub = _controller.stream.listen(
        multi.add,
        onError: multi.addError,
        onDone: multi.close,
      );
      multi.onCancel = sub.cancel;
    }, isBroadcast: true);
  }

  @override
  Future<void> signInWithGoogle() async {
    _currentUser = defaultUser;
    if (!_controller.isClosed) {
      _controller.add(_currentUser);
    }
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
    if (!_controller.isClosed) {
      _controller.add(null);
    }
  }

  void dispose() {
    _controller.close();
  }
}

/// Shared Riverpod overrides running the full app against fast in-memory mocks
/// with no network or SQLite dependency.
List<Override> buildMockAppOverrides(
  DateTime refDate, {
  AuthService? authService,
  bool signedInByDefault = true,
  DateTime Function()? clock,
  DateTime Function()? now,
  List<Income> incomes = const [],
  List<Account> accounts = const [],
  List<Transfer> transfers = const [],
  List<FundLot> lots = const [],
  List<FundPrice> prices = const [],
  FundPriceSource? priceSource,
  ExpenseRepository? expenseRepository,
  SubscriptionRepository? subscriptionRepository,
  BudgetRepository? budgetRepository,
  AccountRepository? accountRepository,
  IncomeRepository? incomeRepository,
  StatementRepository? statementRepository,
  BrandLogoRemoteDataSource? logoRemote,
  MerchantLogoRepository? logoRepository,
}) {
  return [
    if (now == null)
      nowProvider.overrideWithValue(refDate)
    else
      nowProvider.overrideWith((ref) => now()),
    clockProvider.overrideWithValue(clock ?? () => refDate),
    appDatabaseProvider.overrideWithValue(null),
    remoteDataSourceProvider.overrideWithValue(null),
    syncServiceProvider.overrideWithValue(null),
    authServiceProvider.overrideWith((ref) {
      if (authService != null) {
        return authService;
      }
      final fake = FakeAuthService(
        initialUser: signedInByDefault ? FakeAuthService.defaultUser : null,
      );
      ref.onDispose(fake.dispose);
      return fake;
    }),
    expenseRepositoryProvider.overrideWith((ref) {
      final repo =
          expenseRepository ??
          InMemoryExpenseRepository(
            initialExpenses: TestFixtures.expenses(refDate),
            clock: () => refDate,
          );
      ref.onDispose(repo.dispose);
      return repo;
    }),
    incomeRepositoryProvider.overrideWith((ref) {
      final repo =
          incomeRepository ?? InMemoryIncomeRepository(initialIncomes: incomes);
      ref.onDispose(repo.dispose);
      return repo;
    }),
    accountRepositoryProvider.overrideWith((ref) {
      final repo =
          accountRepository ??
          InMemoryAccountRepository(initialAccounts: accounts);
      ref.onDispose(repo.dispose);
      return repo;
    }),
    statementRepositoryProvider.overrideWith(
      (ref) =>
          statementRepository ??
          InMemoryStatementRepository(
            ref.watch(expenseRepositoryProvider),
            ref.watch(incomeRepositoryProvider),
            ref.watch(accountRepositoryProvider),
          ),
    ),
    transferRepositoryProvider.overrideWith((ref) {
      final repo = InMemoryTransferRepository(initialTransfers: transfers);
      ref.onDispose(repo.dispose);
      return repo;
    }),
    fundLotRepositoryProvider.overrideWith((ref) {
      final repo = InMemoryFundLotRepository(initialLots: lots);
      ref.onDispose(repo.dispose);
      return repo;
    }),
    fundPriceRepositoryProvider.overrideWith((ref) {
      final repo = InMemoryFundPriceRepository(initialPrices: prices);
      ref.onDispose(repo.dispose);
      return repo;
    }),
    fundPriceSourceProvider.overrideWithValue(
      priceSource ?? FakeFundPriceSource(),
    ),
    subscriptionRepositoryProvider.overrideWith((ref) {
      final repo =
          subscriptionRepository ??
          InMemorySubscriptionRepository(
            initialSubscriptions: TestFixtures.subscriptions(refDate),
            clock: () => refDate,
          );
      ref.onDispose(repo.dispose);
      return repo;
    }),
    cpiRepositoryProvider.overrideWith((ref) {
      final repo = InMemoryCpiRepository(
        initialIndices: TestFixtures.cpiIndices(refDate),
      );
      ref.onDispose(repo.dispose);
      return repo;
    }),
    budgetRepositoryProvider.overrideWith((ref) {
      final repo =
          budgetRepository ??
          InMemoryBudgetRepository(
            initialBudgets: TestFixtures.budgets(refDate),
            clock: () => refDate,
          );
      ref.onDispose(repo.dispose);
      return repo;
    }),
    brandfetchClientIdProvider.overrideWithValue(
      logoRemote == null ? '' : 'test-client-id',
    ),
    brandLogoNetworkImagesEnabledProvider.overrideWithValue(false),
    brandLogoRemoteDataSourceProvider.overrideWithValue(
      logoRemote ?? const NoopBrandLogoRemoteDataSource(),
    ),
    merchantLogoRepositoryProvider.overrideWith(
      (_) => logoRepository ?? InMemoryMerchantLogoRepository(),
    ),
  ];
}

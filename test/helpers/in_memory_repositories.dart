import 'dart:async';

import 'package:flutter_finance_tracker/data/remote/fund_price_source.dart';
import 'package:flutter_finance_tracker/domain/models/fund_lot.dart';
import 'package:flutter_finance_tracker/domain/models/fund_price.dart';
import 'package:flutter_finance_tracker/domain/repositories/fund_lot_repository.dart';
import 'package:flutter_finance_tracker/domain/repositories/fund_price_repository.dart';
import 'package:flutter_finance_tracker/domain/models/account.dart';
import 'package:flutter_finance_tracker/domain/models/budget.dart';
import 'package:flutter_finance_tracker/domain/models/cpi_index.dart';
import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/income.dart';
import 'package:flutter_finance_tracker/domain/models/merchant_logo.dart';
import 'package:flutter_finance_tracker/domain/models/subscription.dart';
import 'package:flutter_finance_tracker/domain/models/transfer.dart';
import 'package:flutter_finance_tracker/domain/repositories/account_repository.dart';
import 'package:flutter_finance_tracker/domain/repositories/budget_repository.dart';
import 'package:flutter_finance_tracker/domain/repositories/cpi_repository.dart';
import 'package:flutter_finance_tracker/domain/repositories/expense_repository.dart';
import 'package:flutter_finance_tracker/domain/repositories/income_repository.dart';
import 'package:flutter_finance_tracker/domain/repositories/merchant_logo_repository.dart';
import 'package:flutter_finance_tracker/domain/repositories/statement_repository.dart';
import 'package:flutter_finance_tracker/domain/repositories/subscription_repository.dart';
import 'package:flutter_finance_tracker/domain/repositories/transfer_repository.dart';

/// Reactive in-memory implementation of [ExpenseRepository] for tests.
class InMemoryExpenseRepository implements ExpenseRepository {
  InMemoryExpenseRepository({
    required List<Expense> initialExpenses,
    DateTime Function()? clock,
  }) : _items = List<Expense>.from(initialExpenses),
       _clock = clock ?? DateTime.now;

  final List<Expense> _items;
  final DateTime Function() _clock;
  final StreamController<List<Expense>> _controller =
      StreamController<List<Expense>>.broadcast();

  List<Expense> _activeSnapshot() {
    final active = _items.where((expense) => !expense.isDeleted).toList()
      ..sort((a, b) {
        final byDate = b.date.compareTo(a.date);
        if (byDate != 0) {
          return byDate;
        }
        return b.createdAt.compareTo(a.createdAt);
      });
    return List<Expense>.unmodifiable(active);
  }

  void _emit() {
    if (!_controller.isClosed) {
      _controller.add(_activeSnapshot());
    }
  }

  @override
  Stream<List<Expense>> watchExpenses() {
    return Stream<List<Expense>>.multi((multi) {
      multi.add(_activeSnapshot());
      final subscription = _controller.stream.listen(
        multi.add,
        onError: multi.addError,
        onDone: multi.close,
      );
      multi.onCancel = subscription.cancel;
    }, isBroadcast: true);
  }

  @override
  Future<List<Expense>> getExpenses() async => _activeSnapshot();

  @override
  Future<Expense?> getExpenseById(String id) async {
    for (final expense in _items) {
      if (expense.id == id && !expense.isDeleted) {
        return expense;
      }
    }
    return null;
  }

  @override
  Future<void> addExpense(Expense expense) async {
    final now = _clock();
    final created = expense.copyWith(
      createdAt: expense.createdAt,
      updatedAt: now,
      clearDeletedAt: true,
      isSynced: false,
    );
    final existingIndex = _items.indexWhere((item) => item.id == expense.id);
    if (existingIndex == -1) {
      _items.add(created);
    } else {
      _items[existingIndex] = created;
    }
    _emit();
  }

  @override
  Future<void> updateExpense(Expense expense) async {
    final index = _items.indexWhere((item) => item.id == expense.id);
    if (index == -1) {
      return;
    }
    _items[index] = expense.copyWith(updatedAt: _clock(), isSynced: false);
    _emit();
  }

  @override
  Future<void> softDeleteExpense(String id) async {
    final index = _items.indexWhere((item) => item.id == id);
    if (index == -1) {
      return;
    }
    final now = _clock();
    _items[index] = _items[index].copyWith(
      deletedAt: now,
      updatedAt: now,
      isSynced: false,
    );
    _emit();
  }

  @override
  void dispose() {
    _controller.close();
  }
}

/// Reactive in-memory implementation of [SubscriptionRepository] for tests.
class InMemorySubscriptionRepository implements SubscriptionRepository {
  InMemorySubscriptionRepository({
    required List<Subscription> initialSubscriptions,
    DateTime Function()? clock,
  }) : _items = List<Subscription>.from(initialSubscriptions),
       _clock = clock ?? DateTime.now;

  final List<Subscription> _items;
  final DateTime Function() _clock;
  final StreamController<List<Subscription>> _controller =
      StreamController<List<Subscription>>.broadcast();

  List<Subscription> _activeSnapshot() {
    final active = _items.where((sub) => !sub.isDeleted).toList()
      ..sort((a, b) => a.renewalDate.compareTo(b.renewalDate));
    return List<Subscription>.unmodifiable(active);
  }

  void _emit() {
    if (!_controller.isClosed) {
      _controller.add(_activeSnapshot());
    }
  }

  @override
  Stream<List<Subscription>> watchSubscriptions() {
    return Stream<List<Subscription>>.multi((multi) {
      multi.add(_activeSnapshot());
      final subscription = _controller.stream.listen(
        multi.add,
        onError: multi.addError,
        onDone: multi.close,
      );
      multi.onCancel = subscription.cancel;
    }, isBroadcast: true);
  }

  @override
  Future<List<Subscription>> getSubscriptions() async => _activeSnapshot();

  @override
  Future<Subscription?> getSubscriptionById(String id) async {
    for (final sub in _items) {
      if (sub.id == id && !sub.isDeleted) {
        return sub;
      }
    }
    return null;
  }

  @override
  Future<void> addSubscription(Subscription subscription) async {
    final now = _clock();
    _items.add(
      subscription.copyWith(
        updatedAt: now,
        clearDeletedAt: true,
        isSynced: false,
      ),
    );
    _emit();
  }

  @override
  Future<void> updateSubscription(Subscription subscription) async {
    final index = _items.indexWhere((item) => item.id == subscription.id);
    if (index == -1) {
      return;
    }
    _items[index] = subscription.copyWith(updatedAt: _clock(), isSynced: false);
    _emit();
  }

  @override
  Future<void> markAsPaid(String id) async {
    final index = _items.indexWhere((item) => item.id == id);
    if (index == -1) {
      return;
    }
    final current = _items[index];
    _items[index] = current.renewingOn(current.nextRenewalDate()).copyWith(
      updatedAt: _clock(),
      isSynced: false,
    );
    _emit();
  }

  @override
  Future<void> reactivateSubscription(String id) async {
    final index = _items.indexWhere((item) => item.id == id);
    if (index == -1) {
      return;
    }
    final current = _items[index];
    final now = _clock();
    final today = DateTime(now.year, now.month, now.day);
    var renewal = DateTime(
      current.renewalDate.year,
      current.renewalDate.month,
      current.renewalDate.day,
    );
    while (renewal.isBefore(today)) {
      renewal = current.nextRenewalDate(fromDate: renewal);
    }

    _items[index] = current.renewingOn(renewal).copyWith(
      status: SubscriptionStatus.active,
      autoRenew: true,
      updatedAt: now,
      isSynced: false,
    );
    _emit();
  }

  @override
  Future<void> softDeleteSubscription(String id) async {
    final index = _items.indexWhere((item) => item.id == id);
    if (index == -1) {
      return;
    }
    final now = _clock();
    _items[index] = _items[index].copyWith(
      deletedAt: now,
      updatedAt: now,
      isSynced: false,
    );
    _emit();
  }

  @override
  void dispose() {
    _controller.close();
  }
}

/// Reactive in-memory implementation of [BudgetRepository] for tests.
class InMemoryBudgetRepository implements BudgetRepository {
  InMemoryBudgetRepository({
    required List<Budget> initialBudgets,
    DateTime Function()? clock,
  }) : _items = List<Budget>.from(initialBudgets),
       _clock = clock ?? DateTime.now;

  final List<Budget> _items;
  final DateTime Function() _clock;
  final StreamController<List<Budget>> _controller =
      StreamController<List<Budget>>.broadcast();

  List<Budget> _activeSnapshot() {
    final active = _items.where((budget) => !budget.isDeleted).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return List<Budget>.unmodifiable(active);
  }

  void _emit() {
    if (!_controller.isClosed) {
      _controller.add(_activeSnapshot());
    }
  }

  @override
  Stream<List<Budget>> watchBudgets() {
    return Stream<List<Budget>>.multi((multi) {
      multi.add(_activeSnapshot());
      final subscription = _controller.stream.listen(
        multi.add,
        onError: multi.addError,
        onDone: multi.close,
      );
      multi.onCancel = subscription.cancel;
    }, isBroadcast: true);
  }

  @override
  Future<List<Budget>> getBudgets() async => _activeSnapshot();

  @override
  Future<void> addBudget(Budget budget) async {
    final now = _clock();
    _items.add(
      budget.copyWith(updatedAt: now, clearDeletedAt: true, isSynced: false),
    );
    _emit();
  }

  @override
  Future<void> updateBudget(Budget budget) async {
    final index = _items.indexWhere((item) => item.id == budget.id);
    if (index == -1) {
      return;
    }
    _items[index] = budget.copyWith(updatedAt: _clock(), isSynced: false);
    _emit();
  }

  @override
  Future<void> softDeleteBudget(String id) async {
    final index = _items.indexWhere((item) => item.id == id);
    if (index == -1) {
      return;
    }
    final now = _clock();
    _items[index] = _items[index].copyWith(
      deletedAt: now,
      updatedAt: now,
      isSynced: false,
    );
    _emit();
  }

  @override
  void dispose() {
    _controller.close();
  }
}

/// Reactive in-memory implementation of [CpiRepository] for tests.
class InMemoryCpiRepository implements CpiRepository {
  InMemoryCpiRepository({required List<CpiIndex> initialIndices})
    : _items = List<CpiIndex>.from(initialIndices)
        ..sort((a, b) => a.period.compareTo(b.period));

  final List<CpiIndex> _items;
  final StreamController<List<CpiIndex>> _controller =
      StreamController<List<CpiIndex>>.broadcast();

  List<CpiIndex> _snapshot() => List<CpiIndex>.unmodifiable(_items);

  @override
  Stream<List<CpiIndex>> watchCpiIndices() {
    return Stream<List<CpiIndex>>.multi((multi) {
      multi.add(_snapshot());
      final subscription = _controller.stream.listen(
        multi.add,
        onError: multi.addError,
        onDone: multi.close,
      );
      multi.onCancel = subscription.cancel;
    }, isBroadcast: true);
  }

  @override
  Future<List<CpiIndex>> getCpiIndices() async => _snapshot();

  @override
  void dispose() {
    _controller.close();
  }
}

/// In-memory implementation of [MerchantLogoRepository] for tests.
class InMemoryMerchantLogoRepository implements MerchantLogoRepository {
  final Map<String, MerchantLogo> _items = {};

  @override
  Future<MerchantLogo?> getByKey(String normalizedKey) async {
    return _items[normalizedKey];
  }

  @override
  Future<List<MerchantLogo>> searchCached(
    String foldedQuery, {
    int limit = 6,
  }) async {
    final needle = foldedQuery.trim().toLowerCase();
    if (needle.isEmpty) return const [];
    final matches = _items.values.where((logo) {
      if (logo.notFound || logo.domain == null) return false;
      final inKey = logo.normalizedKey.contains(needle);
      final inName = logo.displayName?.toLowerCase().contains(needle) ?? false;
      return inKey || inName;
    }).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return matches.take(limit).toList();
  }

  @override
  Future<void> upsert(MerchantLogo logo) async {
    _items[logo.normalizedKey] = logo;
  }

  @override
  Future<void> upsertAll(List<MerchantLogo> logos) async {
    for (final logo in logos) {
      _items[logo.normalizedKey] = logo;
    }
  }
}

/// Reactive in-memory implementation of [IncomeRepository] for tests.
class InMemoryIncomeRepository implements IncomeRepository {
  InMemoryIncomeRepository({List<Income> initialIncomes = const []})
    : _items = {for (final income in initialIncomes) income.id: income};

  final Map<String, Income> _items;
  final StreamController<List<Income>> _controller =
      StreamController<List<Income>>.broadcast();

  List<Income> _snapshot() =>
      _items.values.toList()..sort((a, b) => b.date.compareTo(a.date));

  @override
  Stream<List<Income>> watchIncomes() {
    return Stream<List<Income>>.multi((multi) {
      multi.add(_snapshot());
      final subscription = _controller.stream.listen(
        multi.add,
        onDone: multi.close,
      );
      multi.onCancel = subscription.cancel;
    }, isBroadcast: true);
  }

  @override
  Future<List<Income>> getIncomes() async => _snapshot();

  @override
  Future<void> saveIncome(Income income) async {
    _items[income.id] = income;
    _controller.add(_snapshot());
  }

  @override
  Future<void> saveIncomes(
    List<Income> incomes, {
    bool isAutomatic = false,
  }) async {
    for (final income in incomes) {
      await saveIncome(income);
    }
  }

  @override
  Future<void> softDeleteIncome(String id) async {
    _items.remove(id);
    _controller.add(_snapshot());
  }

  @override
  void dispose() {
    _controller.close();
  }
}

/// Reactive in-memory implementation of [AccountRepository] for tests.
class InMemoryAccountRepository implements AccountRepository {
  InMemoryAccountRepository({List<Account> initialAccounts = const []})
    : _items = {for (final account in initialAccounts) account.id: account};

  final Map<String, Account> _items;
  final StreamController<List<Account>> _controller =
      StreamController<List<Account>>.broadcast();

  @override
  Stream<List<Account>> watchAccounts() {
    return Stream<List<Account>>.multi((multi) {
      multi.add(_items.values.toList());
      final subscription = _controller.stream.listen(
        multi.add,
        onDone: multi.close,
      );
      multi.onCancel = subscription.cancel;
    }, isBroadcast: true);
  }

  @override
  Future<List<Account>> getAccounts() async => _items.values.toList();

  @override
  Future<void> saveAccounts(List<Account> accounts) async {
    for (final account in accounts) {
      _items[account.id] = account;
    }
    _controller.add(_items.values.toList());
  }

  @override
  Future<void> softDeleteAccount(String id) async {
    _items.remove(id);
    _controller.add(_items.values.toList());
  }

  @override
  void dispose() {
    _controller.close();
  }
}

class InMemoryTransferRepository implements TransferRepository {
  InMemoryTransferRepository({List<Transfer> initialTransfers = const []})
    : _items = {for (final transfer in initialTransfers) transfer.id: transfer};

  final Map<String, Transfer> _items;
  final StreamController<List<Transfer>> _controller =
      StreamController<List<Transfer>>.broadcast();

  List<Transfer> _snapshot() =>
      _items.values.toList()..sort((a, b) => b.date.compareTo(a.date));

  @override
  Stream<List<Transfer>> watchTransfers() {
    return Stream<List<Transfer>>.multi((multi) {
      multi.add(_snapshot());
      final subscription = _controller.stream.listen(
        multi.add,
        onDone: multi.close,
      );
      multi.onCancel = subscription.cancel;
    }, isBroadcast: true);
  }

  @override
  Future<List<Transfer>> getTransfers() async => _snapshot();

  @override
  Future<void> saveTransfer(Transfer transfer) async {
    _items[transfer.id] = transfer;
    _controller.add(_snapshot());
  }

  @override
  Future<void> softDeleteTransfer(String id) async {
    _items.remove(id);
    _controller.add(_snapshot());
  }

  @override
  void dispose() {
    _controller.close();
  }
}

class InMemoryFundLotRepository implements FundLotRepository {
  InMemoryFundLotRepository({List<FundLot> initialLots = const []})
    : _items = {for (final lot in initialLots) lot.id: lot};

  final Map<String, FundLot> _items;
  final StreamController<List<FundLot>> _controller =
      StreamController<List<FundLot>>.broadcast();

  @override
  Stream<List<FundLot>> watchLots() {
    return Stream<List<FundLot>>.multi((multi) {
      multi.add(_items.values.toList());
      final subscription = _controller.stream.listen(
        multi.add,
        onDone: multi.close,
      );
      multi.onCancel = subscription.cancel;
    }, isBroadcast: true);
  }

  @override
  Future<List<FundLot>> getLots() async => _items.values.toList();

  @override
  Future<void> saveLot(FundLot lot) async {
    _items[lot.id] = lot;
    _controller.add(_items.values.toList());
  }

  @override
  Future<void> softDeleteLot(String id) async {
    _items.remove(id);
    _controller.add(_items.values.toList());
  }

  @override
  void dispose() => _controller.close();
}

class InMemoryFundPriceRepository implements FundPriceRepository {
  InMemoryFundPriceRepository({List<FundPrice> initialPrices = const []})
    : _prices = {for (final price in initialPrices) price.code: price};

  final Map<String, FundPrice> _prices;
  final Map<String, FundPriceCheck> _checks = {};
  final StreamController<Map<String, FundPrice>> _controller =
      StreamController<Map<String, FundPrice>>.broadcast();

  @override
  Stream<Map<String, FundPrice>> watchPrices() {
    return Stream<Map<String, FundPrice>>.multi((multi) {
      multi.add({..._prices});
      final subscription = _controller.stream.listen(
        multi.add,
        onDone: multi.close,
      );
      multi.onCancel = subscription.cancel;
    }, isBroadcast: true);
  }

  @override
  Future<Map<String, FundPrice>> getPrices() async => {..._prices};

  @override
  Future<Map<String, FundPriceCheck>> getChecks() async => {..._checks};

  @override
  Future<void> savePrice(FundPrice price, {required DateTime fetchedAt}) async {
    _prices[price.code] = price;
    _checks[price.code] = (attemptedAt: fetchedAt, fetchedAt: fetchedAt);
    if (!_controller.isClosed) _controller.add({..._prices});
  }

  @override
  Future<void> noteFailure(String code, {required DateTime attemptedAt}) async {
    _checks[code] = (
      attemptedAt: attemptedAt,
      fetchedAt: _checks[code]?.fetchedAt,
    );
  }

  @override
  void dispose() => _controller.close();
}

/// Answers with [prices], or fails while [isOffline].
class FakeFundPriceSource implements FundPriceSource {
  FakeFundPriceSource([this.prices = const []]);

  List<FundPrice> prices;
  bool isOffline = false;
  final List<String> requests = [];

  @override
  Future<List<FundPrice>> fetchPrices(
    String code, {
    required DateTime since,
  }) async {
    requests.add(code);
    if (isOffline) throw Exception('SocketException: offline');
    return [
      for (final price in prices)
        if (price.code == code) price,
    ];
  }
}

/// Passes everything on to the other repositories.
class InMemoryStatementRepository implements StatementRepository {
  InMemoryStatementRepository(this._expenses, this._incomes, this._accounts);

  final ExpenseRepository _expenses;
  final IncomeRepository _incomes;
  final AccountRepository _accounts;

  @override
  Future<void> saveStatement({
    required List<Expense> expenses,
    required List<Income> incomes,
    required List<Account> accounts,
  }) async {
    for (final expense in expenses) {
      await _expenses.addExpense(expense);
    }
    await _incomes.saveIncomes(incomes);
    await _accounts.saveAccounts(accounts);
  }
}

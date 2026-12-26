import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/models/account.dart';
import '../../domain/models/budget.dart';
import '../../domain/models/cpi_index.dart';
import '../../domain/models/expense.dart';
import '../../domain/models/income.dart';
import '../../domain/models/subscription.dart';
import 'keyset_pager.dart';

/// Remote contract matching the live PostgreSQL tables in Supabase.
abstract class RemoteDataSource {
  Future<List<Expense>> fetchExpenses();
  Future<void> upsertExpense(Expense expense);
  Future<void> deleteExpense(String id);

  Future<List<Income>> fetchIncomes();
  Future<void> upsertIncome(Income income);
  Future<void> deleteIncome(String id);

  Future<List<Account>> fetchAccounts();
  Future<void> upsertAccount(Account account);
  Future<void> deleteAccount(String id);

  Future<List<Subscription>> fetchSubscriptions();
  Future<void> upsertSubscription(Subscription subscription);
  Future<void> deleteSubscription(String id);

  Future<List<Budget>> fetchBudgets();
  Future<void> upsertBudget(Budget budget);

  Future<List<CpiIndex>> fetchCpiIndices();
}

/// Supabase PostgREST implementation sending only columns present in the live
/// PostgreSQL schema.
///
/// Rows are never filtered by user here: row level security returns only the
/// signed-in user's records, and `user_id` defaults to `auth.uid()` on insert.
class SupabaseRemoteDataSource implements RemoteDataSource {
  SupabaseRemoteDataSource(this._client);

  final SupabaseClient _client;

  static const int _pageSize = 1000;

  Future<List<Map<String, dynamic>>> _fetchAll(
    String table,
    String columns, {
    String key = 'id',
  }) {
    return fetchAllPages(
      key: key,
      fetchPage: (after) async {
        var query = _client.from(table).select(columns);
        if (after != null) {
          query = query.gt(key, after);
        }
        return query.order(key, ascending: true).limit(_pageSize);
      },
    );
  }

  static String _formatDateOnly(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  @override
  Future<List<Expense>> fetchExpenses() async {
    final rows = await _fetchAll(
      'expenses',
      'id, date, description, amount, currency, category, subcategory, bank_description, installment, subscription_id, account_id, created_at',
    );
    return [
      for (final row in rows)
        Expense.fromJson(row).copyWith(
          isSynced: true,
        ),
    ];
  }

  @override
  Future<void> upsertExpense(Expense expense) async {
    await _client.from('expenses').upsert({
      'id': expense.id,
      'date': _formatDateOnly(expense.date),
      'description': expense.description,
      'amount': expense.amount,
      'currency': expense.currency,
      'category': expense.category,
      'subcategory': expense.subcategory,
      'bank_description': expense.bankDescription,
      'installment': expense.installment,
      'subscription_id': expense.subscriptionId,
      'account_id': expense.accountId,
      'created_at': expense.createdAt.toUtc().toIso8601String(),
    });
  }

  @override
  Future<void> deleteExpense(String id) async {
    await _client.from('expenses').delete().eq('id', id);
  }

  @override
  Future<List<Income>> fetchIncomes() async {
    final rows = await _fetchAll(
      'incomes',
      'id, date, description, amount, currency, category, bank_description, repeat_day, account_id, created_at',
    );
    return [
      for (final row in rows) Income.fromJson(row).copyWith(isSynced: true),
    ];
  }

  @override
  Future<void> upsertIncome(Income income) async {
    await _client.from('incomes').upsert({
      'id': income.id,
      'date': _formatDateOnly(income.date),
      'description': income.description,
      'amount': income.amount,
      'currency': income.currency,
      'category': income.category,
      'bank_description': income.bankDescription,
      'repeat_day': income.repeatDay,
      'account_id': income.accountId,
      'created_at': income.createdAt.toUtc().toIso8601String(),
    });
  }

  @override
  Future<void> deleteIncome(String id) async {
    await _client.from('incomes').delete().eq('id', id);
  }

  @override
  Future<List<Account>> fetchAccounts() async {
    final rows = await _fetchAll(
      'accounts',
      'id, name, kind, bank, iban_last4, balance, balance_date, balance_set_at, is_from_statement, counted_day_moves, created_at',
    );
    return [
      for (final row in rows) Account.fromJson(row).copyWith(isSynced: true),
    ];
  }

  @override
  Future<void> upsertAccount(Account account) async {
    await _client.from('accounts').upsert({
      'id': account.id,
      'name': account.name,
      'kind': account.kind.dbValue,
      'bank': account.bank,
      'iban_last4': account.ibanLast4,
      'balance': account.balance,
      'balance_date': _formatDateOnly(account.balanceDate),
      'balance_set_at': account.balanceSetAt.toUtc().toIso8601String(),
      'is_from_statement': account.isFromStatement,
      'counted_day_moves': account.countedDayMoves,
      'created_at': account.createdAt.toUtc().toIso8601String(),
    });
  }

  @override
  Future<void> deleteAccount(String id) async {
    await _client.from('accounts').delete().eq('id', id);
  }

  @override
  Future<List<Subscription>> fetchSubscriptions() async {
    final rows = await _fetchAll(
      'subscriptions',
      'id, name, category, price, currency, billing_cycle, renewal_date, status, payment_method, auto_renew, url, notes, created_at, updated_at',
    );
    return [
      for (final row in rows)
        Subscription.fromJson(row).copyWith(
          isSynced: true,
        ),
    ];
  }

  @override
  Future<void> upsertSubscription(Subscription subscription) async {
    await _client.from('subscriptions').upsert({
      'id': subscription.id,
      'name': subscription.name,
      'category': subscription.category,
      'price': subscription.price,
      'currency': subscription.currency,
      'billing_cycle': subscription.billingCycle.dbValue,
      'renewal_date': _formatDateOnly(subscription.renewalDate),
      'status': subscription.status.dbValue,
      'payment_method': subscription.paymentMethod,
      'auto_renew': subscription.autoRenew,
      'url': subscription.url,
      'notes': subscription.notes,
      'created_at': subscription.createdAt.toUtc().toIso8601String(),
      'updated_at': subscription.updatedAt.toUtc().toIso8601String(),
    });
  }

  @override
  Future<void> deleteSubscription(String id) async {
    await _client.from('subscriptions').delete().eq('id', id);
  }

  @override
  Future<List<Budget>> fetchBudgets() async {
    final rows = await _fetchAll(
      'budgets',
      'id, name, budget_type, amount_limit, currency, period_type, start_date, end_date, category_filter_mode, categories, color_hex, created_at, updated_at, deleted_at',
    );
    return [
      for (final row in rows)
        Budget.fromJson(row).copyWith(
          isSynced: true,
        ),
    ];
  }

  @override
  Future<void> upsertBudget(Budget budget) async {
    await _client.from('budgets').upsert(budget.toRemoteJson());
  }

  @override
  Future<List<CpiIndex>> fetchCpiIndices() async {
    final rows = await _fetchAll(
      'cpi_indices',
      'period, index_value',
      key: 'period',
    );
    return [
      for (final row in rows) CpiIndex.fromJson(row),
    ];
  }
}

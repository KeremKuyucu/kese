import '../../domain/models/account.dart';
import '../../domain/models/budget.dart';
import '../../domain/models/expense.dart';
import '../../domain/models/fund_lot.dart';
import '../../domain/models/income.dart';
import '../../domain/models/subscription.dart';
import '../../domain/models/sync_record.dart';
import '../../domain/models/transfer.dart';

/// How records of type [T] are read from and written to a Supabase table.
class RemoteTable<T extends SyncRecord> {
  const RemoteTable({
    required this.name,
    required this.columns,
    required this.fromJson,
    required this.toJson,
    required this.labelOf,
  });

  final String name;
  final String columns;

  /// Returns the record marked as synced.
  final T Function(Map<String, dynamic> json) fromJson;

  /// Everything the user can change plus `deleted_at`. `updated_at` is left
  /// out: the server sets it, so a wrong phone clock cannot hide a change.
  final Map<String, dynamic> Function(T record) toJson;

  /// What the user knows the record by.
  final String Function(T record) labelOf;
}

abstract final class RemoteTables {
  static final expenses = RemoteTable<Expense>(
    name: 'expenses',
    columns: 'id, date, description, amount, currency, category, subcategory, bank_description, installment, subscription_id, account_id, created_at, updated_at, deleted_at',
    fromJson: (json) => Expense.fromJson(json).copyWith(isSynced: true),
    toJson: (expense) => {
      'id': expense.id,
      'date': _dateOnly(expense.date),
      'description': expense.description,
      'amount': expense.amount,
      'currency': expense.currency,
      'category': expense.category,
      'subcategory': expense.subcategory,
      'bank_description': expense.bankDescription,
      'installment': expense.installment,
      'subscription_id': expense.subscriptionId,
      'account_id': expense.accountId,
      'created_at': _timestamp(expense.createdAt),
      'deleted_at': _timestamp(expense.deletedAt),
    },
    labelOf: (expense) => expense.description,
  );

  static final incomes = RemoteTable<Income>(
    name: 'incomes',
    columns: 'id, date, description, amount, currency, category, bank_description, repeat_day, account_id, created_at, updated_at, deleted_at',
    fromJson: (json) => Income.fromJson(json).copyWith(isSynced: true),
    toJson: (income) => {
      'id': income.id,
      'date': _dateOnly(income.date),
      'description': income.description,
      'amount': income.amount,
      'currency': income.currency,
      'category': income.category,
      'bank_description': income.bankDescription,
      'repeat_day': income.repeatDay,
      'account_id': income.accountId,
      'created_at': _timestamp(income.createdAt),
      'deleted_at': _timestamp(income.deletedAt),
    },
    labelOf: (income) => income.description,
  );

  static final accounts = RemoteTable<Account>(
    name: 'accounts',
    columns: 'id, name, kind, bank, iban_last4, balance, balance_date, balance_set_at, is_from_statement, counted_day_moves, created_at, updated_at, deleted_at',
    fromJson: (json) => Account.fromJson(json).copyWith(isSynced: true),
    toJson: (account) => {
      'id': account.id,
      'name': account.name,
      'kind': account.kind.dbValue,
      'bank': account.bank,
      'iban_last4': account.ibanLast4,
      'balance': account.balance,
      'balance_date': _dateOnly(account.balanceDate),
      'balance_set_at': _timestamp(account.balanceSetAt),
      'is_from_statement': account.isFromStatement,
      'counted_day_moves': account.countedDayMoves,
      'created_at': _timestamp(account.createdAt),
      'deleted_at': _timestamp(account.deletedAt),
    },
    labelOf: (account) => account.name,
  );

  static final transfers = RemoteTable<Transfer>(
    name: 'transfers',
    columns: 'id, date, amount, from_account_id, to_account_id, note, created_at, updated_at, deleted_at',
    fromJson: (json) => Transfer.fromJson(json).copyWith(isSynced: true),
    toJson: (transfer) => {
      'id': transfer.id,
      'date': _dateOnly(transfer.date),
      'amount': transfer.amount,
      'from_account_id': transfer.fromAccountId,
      'to_account_id': transfer.toAccountId,
      'note': transfer.note,
      'created_at': _timestamp(transfer.createdAt),
      'deleted_at': _timestamp(transfer.deletedAt),
    },
    labelOf: (transfer) => transfer.note ?? 'Aktarma',
  );

  static final fundLots = RemoteTable<FundLot>(
    name: 'fund_lots',
    columns: 'id, account_id, kind, fund_code, units, cost, bought_on, paid_from_balance, created_at, updated_at, deleted_at',
    fromJson: (json) => FundLot.fromJson(json).copyWith(isSynced: true),
    toJson: (lot) => {
      'id': lot.id,
      'account_id': lot.accountId,
      'kind': lot.kind.dbValue,
      'fund_code': lot.fundCode,
      'units': lot.units,
      'cost': lot.cost,
      'bought_on': _dateOnly(lot.boughtOn),
      'paid_from_balance': lot.paidFromBalance,
      'created_at': _timestamp(lot.createdAt),
      'deleted_at': _timestamp(lot.deletedAt),
    },
    labelOf: (lot) => '${lot.fundCode} alışı',
  );

  static final subscriptions = RemoteTable<Subscription>(
    name: 'subscriptions',
    columns: 'id, name, category, price, currency, billing_cycle, renewal_date, renewal_day, status, payment_method, auto_renew, url, notes, created_at, updated_at, deleted_at',
    fromJson: (json) => Subscription.fromJson(json).copyWith(isSynced: true),
    toJson: (subscription) => {
      'id': subscription.id,
      'name': subscription.name,
      'category': subscription.category,
      'price': subscription.price,
      'currency': subscription.currency,
      'billing_cycle': subscription.billingCycle.dbValue,
      'renewal_date': _dateOnly(subscription.renewalDate),
      'renewal_day': subscription.renewalDay,
      'status': subscription.status.dbValue,
      'payment_method': subscription.paymentMethod,
      'auto_renew': subscription.autoRenew,
      'url': subscription.url,
      'notes': subscription.notes,
      'created_at': _timestamp(subscription.createdAt),
      'deleted_at': _timestamp(subscription.deletedAt),
    },
    labelOf: (subscription) => subscription.name,
  );

  static final budgets = RemoteTable<Budget>(
    name: 'budgets',
    columns: 'id, name, budget_type, amount_limit, currency, period_type, start_date, end_date, category_filter_mode, categories, color_hex, created_at, updated_at, deleted_at',
    fromJson: (json) => Budget.fromJson(json).copyWith(isSynced: true),
    toJson: (budget) => budget.toRemoteJson()..remove('updated_at'),
    labelOf: (budget) => budget.name,
  );

  static String _dateOnly(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  static String? _timestamp(DateTime? time) => time?.toUtc().toIso8601String();
}

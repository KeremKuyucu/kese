import 'package:drift/drift.dart';

import '../../../domain/models/expense.dart';
import '../../../domain/repositories/expense_repository.dart';
import '../app_database.dart';
import '../synced_table.dart';

/// Offline-first Drift implementation of [ExpenseRepository].
class DriftExpenseRepository implements ExpenseRepository {
  DriftExpenseRepository({
    required this._db,
    DateTime Function()? clock,
    this._onLocalMutation,
  }) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;
  final void Function()? _onLocalMutation;

  /// The same records as the sync engine sees them.
  late final synced = SyncedTable<$ExpenseEntriesTable, ExpenseEntry, Expense>(
    db: _db,
    table: _db.expenseEntries,
    toDomain: _toDomain,
    toCompanion: _toCompanion,
  );

  Expense _toDomain(ExpenseEntry row) {
    return Expense(
      id: row.id,
      date: DateTime(row.date.year, row.date.month, row.date.day),
      description: row.description,
      amount: row.amount,
      currency: row.currency,
      category: row.category,
      subcategory: row.subcategory,
      bankDescription: row.bankDescription,
      installment: row.installment,
      subscriptionId: row.subscriptionId,
      accountId: row.accountId,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      deletedAt: row.deletedAt,
      isSynced: row.isSynced,
    );
  }

  ExpenseEntriesCompanion _toCompanion(Expense expense) {
    return ExpenseEntriesCompanion(
      id: Value(expense.id),
      date: Value(
        DateTime(expense.date.year, expense.date.month, expense.date.day),
      ),
      description: Value(expense.description),
      amount: Value(expense.amount),
      currency: Value(expense.currency),
      category: Value(expense.category),
      subcategory: Value(expense.subcategory),
      bankDescription: Value(expense.bankDescription),
      installment: Value(expense.installment),
      subscriptionId: Value(expense.subscriptionId),
      accountId: Value(expense.accountId),
      createdAt: Value(expense.createdAt),
      updatedAt: Value(expense.updatedAt),
      deletedAt: Value(expense.deletedAt),
      isSynced: Value(expense.isSynced),
    );
  }

  SimpleSelectStatement<$ExpenseEntriesTable, ExpenseEntry> _activeQuery() {
    return _db.select(_db.expenseEntries)
      ..where((t) => t.deletedAt.isNull())
      ..orderBy([
        (t) => OrderingTerm.desc(t.date),
        (t) => OrderingTerm.desc(t.createdAt),
      ]);
  }

  @override
  Stream<List<Expense>> watchExpenses() {
    return _activeQuery().watch().map(
      (rows) => List<Expense>.unmodifiable(rows.map(_toDomain)),
    );
  }

  @override
  Future<List<Expense>> getExpenses() async {
    final rows = await _activeQuery().get();
    return List<Expense>.unmodifiable(rows.map(_toDomain));
  }

  @override
  Future<Expense?> getExpenseById(String id) async {
    final query = _db.select(_db.expenseEntries)
      ..where((t) => t.id.equals(id) & t.deletedAt.isNull());
    final row = await query.getSingleOrNull();
    return row == null ? null : _toDomain(row);
  }

  @override
  Future<void> addExpense(Expense expense) async {
    final now = _clock();
    final record = expense.copyWith(
      updatedAt: now,
      clearDeletedAt: true,
      isSynced: false,
    );
    await _db
        .into(_db.expenseEntries)
        .insertOnConflictUpdate(_toCompanion(record));
    _onLocalMutation?.call();
  }

  @override
  Future<void> updateExpense(Expense expense) async {
    final record = expense.copyWith(updatedAt: _clock(), isSynced: false);
    await _db
        .into(_db.expenseEntries)
        .insertOnConflictUpdate(_toCompanion(record));
    _onLocalMutation?.call();
  }

  @override
  Future<void> softDeleteExpense(String id) async {
    final now = _clock();
    await (_db.update(_db.expenseEntries)..where((t) => t.id.equals(id))).write(
      ExpenseEntriesCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
        isSynced: const Value(false),
      ),
    );
    _onLocalMutation?.call();
  }

  @override
  void dispose() {
    // AppDatabase lifecycle is managed by Riverpod provider.
  }
}

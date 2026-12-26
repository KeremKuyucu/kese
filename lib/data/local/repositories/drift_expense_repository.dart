import 'package:drift/drift.dart';

import '../../../domain/models/expense.dart';
import '../../../domain/repositories/expense_repository.dart';
import '../app_database.dart';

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

  /// Returns all local rows (including tombstones) waiting to be pushed.
  Future<List<Expense>> getUnsyncedExpenses() async {
    final rows = await (_db.select(
      _db.expenseEntries,
    )..where((t) => t.isSynced.equals(false))).get();
    return rows.map(_toDomain).toList();
  }

  Future<void> markSynced(String id) async {
    await (_db.update(_db.expenseEntries)..where((t) => t.id.equals(id))).write(
      const ExpenseEntriesCompanion(isSynced: Value(true)),
    );
  }

  Future<void> purgeDeleted(String id) async {
    await (_db.delete(_db.expenseEntries)..where((t) => t.id.equals(id))).go();
  }

  /// Merges remote rows into SQLite without overwriting locally unsynced edits,
  /// and removes locally synced rows that no longer exist remotely.
  Future<void> reconcileFromRemote(List<Expense> remoteExpenses) async {
    await _db.transaction(() async {
      final localRows = await _db.select(_db.expenseEntries).get();
      final unsyncedIds = {
        for (final row in localRows)
          if (!row.isSynced) row.id,
      };
      final remoteIds = {for (final item in remoteExpenses) item.id};

      for (final remote in remoteExpenses) {
        if (unsyncedIds.contains(remote.id)) {
          continue;
        }
        final synced = remote.copyWith(
          updatedAt: remote.updatedAt,
          clearDeletedAt: true,
          isSynced: true,
        );
        await _db
            .into(_db.expenseEntries)
            .insertOnConflictUpdate(_toCompanion(synced));
      }

      for (final local in localRows) {
        if (local.isSynced && !remoteIds.contains(local.id)) {
          await (_db.delete(
            _db.expenseEntries,
          )..where((t) => t.id.equals(local.id))).go();
        }
      }
    });
  }

  @override
  void dispose() {
    // AppDatabase lifecycle is managed by Riverpod provider.
  }
}

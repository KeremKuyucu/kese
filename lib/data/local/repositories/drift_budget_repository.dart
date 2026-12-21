import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../domain/models/budget.dart';
import '../../../domain/repositories/budget_repository.dart';
import '../app_database.dart';

/// Offline-first Drift implementation of [BudgetRepository] synced 1:1 with
/// `public.budgets` (including `deleted_at` soft-delete tombstones).
class DriftBudgetRepository implements BudgetRepository {
  DriftBudgetRepository({
    required this._db,
    DateTime Function()? clock,
    this._onLocalMutation,
  }) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;
  final void Function()? _onLocalMutation;

  List<String> _decodeList(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is List) {
      return decoded.map((e) => e.toString()).toList();
    }
    return const [];
  }

  Budget _toDomain(BudgetEntry row) {
    final end = row.endDate;
    return Budget(
      id: row.id,
      name: row.name,
      budgetType: BudgetType.fromDbValue(row.budgetType),
      amountLimit: row.amountLimit,
      currency: row.currency,
      periodType: BudgetPeriodType.fromDbValue(row.periodType),
      startDate: DateTime(
        row.startDate.year,
        row.startDate.month,
        row.startDate.day,
      ),
      endDate: end != null ? DateTime(end.year, end.month, end.day) : null,
      categoryFilterMode: CategoryFilterMode.fromDbValue(
        row.categoryFilterMode,
      ),
      categories: _decodeList(row.categoriesJson),
      colorHex: row.colorHex,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      deletedAt: row.deletedAt,
      isSynced: row.isSynced,
    );
  }

  BudgetEntriesCompanion _toCompanion(Budget budget) {
    final end = budget.endDate;
    return BudgetEntriesCompanion(
      id: Value(budget.id),
      name: Value(budget.name),
      budgetType: Value(budget.budgetType.dbValue),
      amountLimit: Value(budget.amountLimit),
      currency: Value(budget.currency),
      periodType: Value(budget.periodType.dbValue),
      startDate: Value(
        DateTime(
          budget.startDate.year,
          budget.startDate.month,
          budget.startDate.day,
        ),
      ),
      endDate: Value(
        end != null ? DateTime(end.year, end.month, end.day) : null,
      ),
      categoryFilterMode: Value(budget.categoryFilterMode.dbValue),
      categoriesJson: Value(jsonEncode(budget.categories)),
      colorHex: Value(budget.colorHex),
      createdAt: Value(budget.createdAt),
      updatedAt: Value(budget.updatedAt),
      deletedAt: Value(budget.deletedAt),
      isSynced: Value(budget.isSynced),
    );
  }

  SimpleSelectStatement<$BudgetEntriesTable, BudgetEntry> _activeQuery() {
    return _db.select(_db.budgetEntries)
      ..where((t) => t.deletedAt.isNull())
      ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]);
  }

  @override
  Stream<List<Budget>> watchBudgets() {
    return _activeQuery().watch().map(
      (rows) => List<Budget>.unmodifiable(rows.map(_toDomain)),
    );
  }

  @override
  Future<List<Budget>> getBudgets() async {
    final rows = await _activeQuery().get();
    return List<Budget>.unmodifiable(rows.map(_toDomain));
  }

  @override
  Future<void> addBudget(Budget budget) async {
    final record = budget.copyWith(
      updatedAt: _clock(),
      clearDeletedAt: true,
      isSynced: false,
    );
    await _db
        .into(_db.budgetEntries)
        .insertOnConflictUpdate(_toCompanion(record));
    _onLocalMutation?.call();
  }

  @override
  Future<void> updateBudget(Budget budget) async {
    final record = budget.copyWith(updatedAt: _clock(), isSynced: false);
    await _db
        .into(_db.budgetEntries)
        .insertOnConflictUpdate(_toCompanion(record));
    _onLocalMutation?.call();
  }

  @override
  Future<void> softDeleteBudget(String id) async {
    final now = _clock();
    await (_db.update(_db.budgetEntries)..where((t) => t.id.equals(id))).write(
      BudgetEntriesCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
        isSynced: const Value(false),
      ),
    );
    _onLocalMutation?.call();
  }

  Future<List<Budget>> getUnsyncedBudgets() async {
    final rows = await (_db.select(
      _db.budgetEntries,
    )..where((t) => t.isSynced.equals(false))).get();
    return rows.map(_toDomain).toList();
  }

  Future<void> markSynced(String id) async {
    await (_db.update(_db.budgetEntries)..where((t) => t.id.equals(id))).write(
      const BudgetEntriesCompanion(isSynced: Value(true)),
    );
  }

  /// Merges remote budgets (including soft-delete tombstones) into SQLite
  /// without overwriting locally unsynced edits, and removes synced rows no
  /// longer present remotely.
  Future<void> reconcileFromRemote(List<Budget> remoteBudgets) async {
    await _db.transaction(() async {
      final localRows = await _db.select(_db.budgetEntries).get();
      final unsyncedIds = {
        for (final row in localRows)
          if (!row.isSynced) row.id,
      };
      final remoteIds = {for (final item in remoteBudgets) item.id};

      for (final remote in remoteBudgets) {
        if (unsyncedIds.contains(remote.id)) {
          continue;
        }
        final synced = remote.copyWith(isSynced: true);
        await _db
            .into(_db.budgetEntries)
            .insertOnConflictUpdate(_toCompanion(synced));
      }

      for (final local in localRows) {
        if (local.isSynced && !remoteIds.contains(local.id)) {
          await (_db.delete(
            _db.budgetEntries,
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

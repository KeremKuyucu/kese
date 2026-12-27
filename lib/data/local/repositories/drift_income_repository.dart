import 'package:drift/drift.dart';

import '../../../domain/models/income.dart';
import '../../../domain/repositories/income_repository.dart';
import '../app_database.dart';
import '../synced_table.dart';

/// Offline-first Drift implementation of [IncomeRepository].
class DriftIncomeRepository implements IncomeRepository {
  DriftIncomeRepository({
    required this._db,
    DateTime Function()? clock,
    this._onLocalMutation,
  }) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;
  final void Function()? _onLocalMutation;

  /// The same records as the sync engine sees them.
  late final synced = SyncedTable<$IncomeEntriesTable, IncomeEntry, Income>(
    db: _db,
    table: _db.incomeEntries,
    toDomain: _toDomain,
    toCompanion: _toCompanion,
  );

  Income _toDomain(IncomeEntry row) {
    return Income(
      id: row.id,
      date: DateTime(row.date.year, row.date.month, row.date.day),
      description: row.description,
      amount: row.amount,
      currency: row.currency,
      category: row.category,
      bankDescription: row.bankDescription,
      repeatDay: row.repeatDay,
      accountId: row.accountId,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      deletedAt: row.deletedAt,
      isSynced: row.isSynced,
    );
  }

  IncomeEntriesCompanion _toCompanion(Income income) {
    return IncomeEntriesCompanion(
      id: Value(income.id),
      date: Value(
        DateTime(income.date.year, income.date.month, income.date.day),
      ),
      description: Value(income.description),
      amount: Value(income.amount),
      currency: Value(income.currency),
      category: Value(income.category),
      bankDescription: Value(income.bankDescription),
      repeatDay: Value(income.repeatDay),
      accountId: Value(income.accountId),
      createdAt: Value(income.createdAt),
      updatedAt: Value(income.updatedAt),
      deletedAt: Value(income.deletedAt),
      isSynced: Value(income.isSynced),
    );
  }

  SimpleSelectStatement<$IncomeEntriesTable, IncomeEntry> _activeQuery() {
    return _db.select(_db.incomeEntries)
      ..where((t) => t.deletedAt.isNull())
      ..orderBy([
        (t) => OrderingTerm.desc(t.date),
        (t) => OrderingTerm.desc(t.createdAt),
      ]);
  }

  @override
  Stream<List<Income>> watchIncomes() {
    return _activeQuery().watch().map(
      (rows) => List<Income>.unmodifiable(rows.map(_toDomain)),
    );
  }

  @override
  Future<List<Income>> getIncomes() async {
    final rows = await _activeQuery().get();
    return List<Income>.unmodifiable(rows.map(_toDomain));
  }

  @override
  Future<void> saveIncome(Income income) => saveIncomes([income]);

  @override
  Future<void> saveIncomes(
    List<Income> incomes, {
    bool isAutomatic = false,
  }) async {
    await _db.transaction(() async {
      for (final income in incomes) {
        final record = income.copyWith(
          updatedAt: isAutomatic ? null : _clock(),
          clearDeletedAt: true,

          isSynced: false,
        );
        await _db
            .into(_db.incomeEntries)
            .insertOnConflictUpdate(_toCompanion(record));
      }
    });
    _onLocalMutation?.call();
  }

  @override
  Future<void> softDeleteIncome(String id) async {
    final now = _clock();
    await (_db.update(_db.incomeEntries)..where((t) => t.id.equals(id))).write(
      IncomeEntriesCompanion(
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

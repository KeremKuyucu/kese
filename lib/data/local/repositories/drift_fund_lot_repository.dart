import 'package:drift/drift.dart';

import '../../../domain/models/fund_lot.dart';
import '../../../domain/repositories/fund_lot_repository.dart';
import '../app_database.dart';
import '../calendar_day.dart';
import '../synced_table.dart';

/// Offline-first Drift implementation of [FundLotRepository].
class DriftFundLotRepository implements FundLotRepository {
  DriftFundLotRepository({
    required this._db,
    DateTime Function()? clock,
    this._onLocalMutation,
  }) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;
  final void Function()? _onLocalMutation;

  /// The same records as the sync engine sees them.
  late final synced = SyncedTable<$FundLotEntriesTable, FundLotEntry, FundLot>(
    db: _db,
    table: _db.fundLotEntries,
    toDomain: _toDomain,
    toCompanion: _toCompanion,
  );

  FundLot _toDomain(FundLotEntry row) {
    return FundLot(
      id: row.id,
      accountId: row.accountId,
      kind: FundKind.fromDbValue(row.kind),
      fundCode: row.fundCode,
      units: row.units,
      cost: row.cost,
      boughtOn: calendarDay(row.boughtOn),
      paidFromBalance: row.paidFromBalance,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      deletedAt: row.deletedAt,
      isSynced: row.isSynced,
    );
  }

  FundLotEntriesCompanion _toCompanion(FundLot lot) {
    return FundLotEntriesCompanion(
      id: Value(lot.id),
      accountId: Value(lot.accountId),
      kind: Value(lot.kind.dbValue),
      fundCode: Value(lot.fundCode),
      units: Value(lot.units),
      cost: Value(lot.cost),
      boughtOn: Value(
        DateTime(lot.boughtOn.year, lot.boughtOn.month, lot.boughtOn.day),
      ),
      paidFromBalance: Value(lot.paidFromBalance),
      createdAt: Value(lot.createdAt),
      updatedAt: Value(lot.updatedAt),
      deletedAt: Value(lot.deletedAt),
      isSynced: Value(lot.isSynced),
    );
  }

  SimpleSelectStatement<$FundLotEntriesTable, FundLotEntry> _activeQuery() {
    return _db.select(_db.fundLotEntries)
      ..where((t) => t.deletedAt.isNull())
      ..orderBy([
        (t) => OrderingTerm.asc(t.boughtOn),
        (t) => OrderingTerm.asc(t.createdAt),
      ]);
  }

  @override
  Stream<List<FundLot>> watchLots() {
    return _activeQuery().watch().map(
      (rows) => List<FundLot>.unmodifiable(rows.map(_toDomain)),
    );
  }

  @override
  Future<List<FundLot>> getLots() async {
    final rows = await _activeQuery().get();
    return List<FundLot>.unmodifiable(rows.map(_toDomain));
  }

  @override
  Future<void> saveLot(FundLot lot) async {
    final record = lot.copyWith(
      updatedAt: _clock(),
      clearDeletedAt: true,
      isSynced: false,
    );
    await _db
        .into(_db.fundLotEntries)
        .insertOnConflictUpdate(_toCompanion(record));
    _onLocalMutation?.call();
  }

  @override
  Future<void> softDeleteLot(String id) async {
    final now = _clock();
    await (_db.update(_db.fundLotEntries)..where((t) => t.id.equals(id))).write(
      FundLotEntriesCompanion(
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

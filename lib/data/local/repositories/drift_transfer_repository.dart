import 'package:drift/drift.dart';

import '../../../domain/models/transfer.dart';
import '../../../domain/repositories/transfer_repository.dart';
import '../app_database.dart';
import '../calendar_day.dart';
import '../synced_table.dart';

/// Offline-first Drift implementation of [TransferRepository].
class DriftTransferRepository implements TransferRepository {
  DriftTransferRepository({
    required this._db,
    DateTime Function()? clock,
    this._onLocalMutation,
  }) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;
  final void Function()? _onLocalMutation;

  /// The same records as the sync engine sees them.
  late final synced =
      SyncedTable<$TransferEntriesTable, TransferEntry, Transfer>(
        db: _db,
        table: _db.transferEntries,
        toDomain: _toDomain,
        toCompanion: _toCompanion,
      );

  Transfer _toDomain(TransferEntry row) {
    return Transfer(
      id: row.id,
      date: calendarDay(row.date),
      amount: row.amount,
      fromAccountId: row.fromAccountId,
      toAccountId: row.toAccountId,
      note: row.note,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      deletedAt: row.deletedAt,
      isSynced: row.isSynced,
    );
  }

  TransferEntriesCompanion _toCompanion(Transfer transfer) {
    return TransferEntriesCompanion(
      id: Value(transfer.id),
      date: Value(
        DateTime(transfer.date.year, transfer.date.month, transfer.date.day),
      ),
      amount: Value(transfer.amount),
      fromAccountId: Value(transfer.fromAccountId),
      toAccountId: Value(transfer.toAccountId),
      note: Value(transfer.note),
      createdAt: Value(transfer.createdAt),
      updatedAt: Value(transfer.updatedAt),
      deletedAt: Value(transfer.deletedAt),
      isSynced: Value(transfer.isSynced),
    );
  }

  SimpleSelectStatement<$TransferEntriesTable, TransferEntry> _activeQuery() {
    return _db.select(_db.transferEntries)
      ..where((t) => t.deletedAt.isNull())
      ..orderBy([
        (t) => OrderingTerm.desc(t.date),
        (t) => OrderingTerm.desc(t.createdAt),
      ]);
  }

  @override
  Stream<List<Transfer>> watchTransfers() {
    return _activeQuery().watch().map(
      (rows) => List<Transfer>.unmodifiable(rows.map(_toDomain)),
    );
  }

  @override
  Future<List<Transfer>> getTransfers() async {
    final rows = await _activeQuery().get();
    return List<Transfer>.unmodifiable(rows.map(_toDomain));
  }

  @override
  Future<void> saveTransfer(Transfer transfer) async {
    final record = transfer.copyWith(
      updatedAt: _clock(),
      clearDeletedAt: true,
      isSynced: false,
    );
    await _db
        .into(_db.transferEntries)
        .insertOnConflictUpdate(_toCompanion(record));
    _onLocalMutation?.call();
  }

  @override
  Future<void> softDeleteTransfer(String id) async {
    final now = _clock();
    await (_db.update(
      _db.transferEntries,
    )..where((t) => t.id.equals(id))).write(
      TransferEntriesCompanion(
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

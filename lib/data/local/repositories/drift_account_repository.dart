import 'package:drift/drift.dart';

import '../../../domain/models/account.dart';
import '../../../domain/repositories/account_repository.dart';
import '../app_database.dart';

/// Offline-first Drift implementation of [AccountRepository].
class DriftAccountRepository implements AccountRepository {
  DriftAccountRepository({
    required this._db,
    DateTime Function()? clock,
    this._onLocalMutation,
  }) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;
  final void Function()? _onLocalMutation;

  Account _toDomain(AccountEntry row) {
    return Account(
      id: row.id,
      name: row.name,
      kind: AccountKind.fromDbValue(row.kind),
      bank: row.bank,
      ibanLast4: row.ibanLast4,
      balance: row.balance,
      balanceDate: row.balanceDate,
      balanceSetAt: row.balanceSetAt,
      isFromStatement: row.isFromStatement,
      countedDayMoves: row.countedDayMoves,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      deletedAt: row.deletedAt,
      isSynced: row.isSynced,
    );
  }

  AccountEntriesCompanion _toCompanion(Account account) {
    return AccountEntriesCompanion(
      id: Value(account.id),
      name: Value(account.name),
      kind: Value(account.kind.dbValue),
      bank: Value(account.bank),
      ibanLast4: Value(account.ibanLast4),
      balance: Value(account.balance),
      balanceDate: Value(account.balanceDate),
      balanceSetAt: Value(account.balanceSetAt),
      isFromStatement: Value(account.isFromStatement),
      countedDayMoves: Value(account.countedDayMoves),
      createdAt: Value(account.createdAt),
      updatedAt: Value(account.updatedAt),
      deletedAt: Value(account.deletedAt),
      isSynced: Value(account.isSynced),
    );
  }

  SimpleSelectStatement<$AccountEntriesTable, AccountEntry> _activeQuery() {
    return _db.select(_db.accountEntries)
      ..where((t) => t.deletedAt.isNull())
      ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]);
  }

  @override
  Stream<List<Account>> watchAccounts() {
    return _activeQuery().watch().map(
      (rows) => List<Account>.unmodifiable(rows.map(_toDomain)),
    );
  }

  @override
  Future<List<Account>> getAccounts() async {
    final rows = await _activeQuery().get();
    return List<Account>.unmodifiable(rows.map(_toDomain));
  }

  @override
  Future<void> saveAccounts(List<Account> accounts) async {
    await _db.transaction(() async {
      for (final account in accounts) {
        final record = account.copyWith(
          updatedAt: _clock(),
          clearDeletedAt: true,
          isSynced: false,
        );
        await _db
            .into(_db.accountEntries)
            .insertOnConflictUpdate(_toCompanion(record));
      }
    });
    _onLocalMutation?.call();
  }

  @override
  Future<void> softDeleteAccount(String id) async {
    final now = _clock();
    await (_db.update(_db.accountEntries)..where((t) => t.id.equals(id))).write(
      AccountEntriesCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
        isSynced: const Value(false),
      ),
    );
    _onLocalMutation?.call();
  }

  /// Returns all local rows (including tombstones) waiting to be pushed.
  Future<List<Account>> getUnsyncedAccounts() async {
    final rows = await (_db.select(
      _db.accountEntries,
    )..where((t) => t.isSynced.equals(false))).get();
    return rows.map(_toDomain).toList();
  }

  Future<void> markSynced(String id) async {
    await (_db.update(_db.accountEntries)..where((t) => t.id.equals(id))).write(
      const AccountEntriesCompanion(isSynced: Value(true)),
    );
  }

  Future<void> purgeDeleted(String id) async {
    await (_db.delete(_db.accountEntries)..where((t) => t.id.equals(id))).go();
  }

  /// Merges remote rows into SQLite without overwriting locally unsynced edits,
  /// and removes locally synced rows that no longer exist remotely.
  Future<void> reconcileFromRemote(List<Account> remoteAccounts) async {
    await _db.transaction(() async {
      final localRows = await _db.select(_db.accountEntries).get();
      final unsyncedIds = {
        for (final row in localRows)
          if (!row.isSynced) row.id,
      };
      final remoteIds = {for (final item in remoteAccounts) item.id};

      for (final remote in remoteAccounts) {
        if (unsyncedIds.contains(remote.id)) {
          continue;
        }
        await _db
            .into(_db.accountEntries)
            .insertOnConflictUpdate(
              _toCompanion(remote.copyWith(isSynced: true)),
            );
      }

      for (final local in localRows) {
        if (local.isSynced && !remoteIds.contains(local.id)) {
          await purgeDeleted(local.id);
        }
      }
    });
  }

  @override
  void dispose() {
    // AppDatabase lifecycle is managed by Riverpod provider.
  }
}

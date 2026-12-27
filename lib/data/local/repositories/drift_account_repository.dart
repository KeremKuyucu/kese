import 'package:drift/drift.dart';

import '../../../domain/models/account.dart';
import '../../../domain/repositories/account_repository.dart';
import '../app_database.dart';
import '../calendar_day.dart';
import '../synced_table.dart';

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

  /// The same records as the sync engine sees them.
  late final synced = SyncedTable<$AccountEntriesTable, AccountEntry, Account>(
    db: _db,
    table: _db.accountEntries,
    toDomain: _toDomain,
    toCompanion: _toCompanion,
  );

  Account _toDomain(AccountEntry row) {
    return Account(
      id: row.id,
      name: row.name,
      kind: AccountKind.fromDbValue(row.kind),
      bank: row.bank,
      ibanLast4: row.ibanLast4,
      balance: row.balance,
      balanceDate: calendarDay(row.balanceDate),
      balanceSetAt: row.balanceSetAt,
      isFromStatement: row.isFromStatement,
      countedDayMoves: row.countedDayMoves,
      countedStatements: switch (row.countedStatements) {
        final text? => CountedStatements.decode(text),
        null => null,
      },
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
      balanceDate: Value(
        DateTime(
          account.balanceDate.year,
          account.balanceDate.month,
          account.balanceDate.day,
        ),
      ),
      balanceSetAt: Value(account.balanceSetAt),
      isFromStatement: Value(account.isFromStatement),
      countedDayMoves: Value(account.countedDayMoves),
      // The server does not know it, so its records leave it as it is.
      countedStatements: Value.absentIfNull(
        account.countedStatements?.encode(),
      ),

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

  @override
  void dispose() {
    // AppDatabase lifecycle is managed by Riverpod provider.
  }
}

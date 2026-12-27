import 'package:collection/collection.dart';
import 'package:drift/drift.dart';

import '../../domain/models/sync_record.dart';
import 'app_database.dart';

/// The sync engine's view of one local table: what still has to be sent, and
/// how received records are stored.
class SyncedTable<Tbl extends Table, Row, T extends SyncRecord> {
  SyncedTable({
    required this._db,
    required this._table,
    required this._toDomain,
    required this._toCompanion,
  });

  final AppDatabase _db;
  final TableInfo<Tbl, Row> _table;
  final T Function(Row row) _toDomain;
  final Insertable<Row> Function(T record) _toCompanion;

  /// Keeps statements below SQLite's limit on bound values.
  static const int _chunkSize = 500;

  GeneratedColumn<String> get _id =>
      _table.columnsByName['id']! as GeneratedColumn<String>;
  GeneratedColumn<bool> get _isSynced =>
      _table.columnsByName['is_synced']! as GeneratedColumn<bool>;

  /// Adds or overwrites [records] changed on this device.
  Future<void> saveLocal(List<T> records) => _db.batch((batch) {
    batch.insertAllOnConflictUpdate(_table, records.map(_toCompanion).toList());
  });

  /// Records, including deleted ones, whose latest change was not sent yet.
  Future<List<T>> getUnsynced() async {
    final rows = await (_db.select(
      _table,
    )..where((_) => _isSynced.equals(false))).get();
    return rows.map(_toDomain).toList();
  }

  /// Marks [pushed] as sent, except those changed again in the meantime.
  Future<void> confirmPushed(List<T> pushed) async {
    await _db.transaction(() async {
      for (final chunk in pushed.slices(_chunkSize)) {
        final rows = await (_db.select(
          _table,
        )..where((_) => _id.isIn([for (final r in chunk) r.id]))).get();
        final current = {for (final r in rows.map(_toDomain)) r.id: r};
        final unchanged = chunk.where((r) => current[r.id] == r);
        await _delete([
          for (final r in unchanged)
            if (r.deletedAt != null) r.id,
        ]);
        await (_db.update(_table)..where(
              (_) => _id.isIn([
                for (final r in unchanged)
                  if (r.deletedAt == null) r.id,
              ]),
            ))
            .write(RawValuesInsertable({_isSynced.name: const Constant(true)}));
      }
    });
  }

  /// Stores what the server sent; [remote] records count as synced.
  ///
  /// Local changes that were not sent yet are kept. With [isComplete], [remote]
  /// is everything the server has, so other synced records are removed.
  Future<void> applyRemote(
    List<T> remote, {
    required bool isComplete,
    required DateTime pulledAt,
  }) async {
    await _db.transaction(() async {
      final local = await (_db.selectOnly(
        _table,
      )..addColumns([_id, _isSynced])).get();
      final unsynced = {
        for (final row in local)
          if (!row.read(_isSynced)!) row.read(_id)!,
      };
      final accepted = [
        for (final record in remote)
          if (!unsynced.contains(record.id)) record,
      ];
      await _db.batch((batch) {
        batch.insertAllOnConflictUpdate(_table, [
          for (final record in accepted)
            if (record.deletedAt == null) _toCompanion(record),
        ]);
      });

      final known = {for (final record in remote) record.id};
      await _delete([
        for (final record in accepted)
          if (record.deletedAt != null) record.id,
        if (isComplete)
          for (final row in local)
            if (row.read(_isSynced)! && !known.contains(row.read(_id)))
              row.read(_id)!,
      ]);

      final previous = isComplete ? null : (await readCheckpoint())?.cursor;
      final newest = [?previous, for (final record in remote) record.updatedAt]
          .fold<DateTime?>(
            null,
            (max, time) => max == null || time.isAfter(max) ? time : max,
          );
      await _db
          .into(_db.syncCheckpoints)
          .insertOnConflictUpdate(
            SyncCheckpointsCompanion.insert(
              name: _table.actualTableName,
              cursor: Value(newest),
              pulledAt: pulledAt,
            ),
          );
    });
  }

  /// Where the last download stopped, or null when nothing was downloaded yet.
  Future<SyncCheckpoint?> readCheckpoint() => (_db.select(
    _db.syncCheckpoints,
  )..where((t) => t.name.equals(_table.actualTableName))).getSingleOrNull();

  Future<void> _delete(List<String> ids) async {
    for (final chunk in ids.slices(_chunkSize)) {
      await (_db.delete(_table)..where((_) => _id.isIn(chunk))).go();
    }
  }
}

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

  String get _name => _table.actualTableName;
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

  Future<Map<String, T>> _read(Iterable<String> ids) async {
    final rows = await (_db.select(_table)..where((_) => _id.isIn(ids))).get();
    return {for (final record in rows.map(_toDomain)) record.id: record};
  }

  /// When the server last changed each of these records, as far as this device
  /// knows. Local edits are based on that state.
  Future<Map<String, DateTime>> readVersions(List<String> ids) async {
    final rows = await (_db.select(
      _db.syncVersions,
    )..where((t) => t.name.equals(_name) & t.id.isIn(ids))).get();
    return {
      for (final row in rows)
        row.id: DateTime.fromMicrosecondsSinceEpoch(row.changedAt, isUtc: true),
    };
  }

  Future<void> _saveVersions(Map<String, DateTime> versions) =>
      _db.batch((batch) {
        batch.insertAllOnConflictUpdate(_db.syncVersions, [
          for (final MapEntry(key: id, value: time) in versions.entries)
            SyncVersionsCompanion.insert(
              name: _name,
              id: id,
              changedAt: time.microsecondsSinceEpoch,
            ),
        ]);
      });

  /// Marks [pushed] as sent, except those changed again in the meantime.
  /// [versions] are the times the server gave them.
  Future<void> confirmPushed(
    List<T> pushed,
    Map<String, DateTime> versions,
  ) async {
    await _db.transaction(() async {
      await _saveVersions(versions);
      for (final chunk in pushed.slices(_chunkSize)) {
        final current = await _read([for (final r in chunk) r.id]);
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

  /// Settles local changes that met others on the server, except those changed
  /// again in the meantime: [outdated] ones are replaced by the server's,
  /// [merged] ones are still to be sent and [dropped] ones never existed there.

  Future<void> settle({
    required List<({T local, T remote})> outdated,
    required List<({T local, T merged})> merged,
    required List<T> dropped,
  }) async {
    await _db.transaction(() async {
      final current = await _read([
        for (final (:local, remote: _) in outdated) local.id,
        for (final (:local, merged: _) in merged) local.id,
        for (final record in dropped) record.id,
      ]);
      bool isUnchanged(T record) => current[record.id] == record;
      await _store([
        for (final (:local, :remote) in outdated)
          if (isUnchanged(local)) remote,
      ]);
      await saveLocal([
        for (final (:local, :merged) in merged)
          if (isUnchanged(local)) merged,
      ]);
      await _delete([
        for (final record in dropped)
          if (isUnchanged(record)) record.id,
      ]);
    });
  }

  /// Writes [records] of the server and removes those deleted there.
  Future<void> _store(List<T> records) async {
    await _db.batch((batch) {
      batch.insertAllOnConflictUpdate(_table, [
        for (final record in records)
          if (record.deletedAt == null) _toCompanion(record),
      ]);
    });
    await _saveVersions({
      for (final record in records)
        if (record.deletedAt == null) record.id: record.updatedAt,
    });
    await _delete([
      for (final record in records)
        if (record.deletedAt != null) record.id,
    ]);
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
      await _store([
        for (final record in remote)
          if (!unsynced.contains(record.id)) record,
      ]);

      final known = {for (final record in remote) record.id};
      await _delete([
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
              name: _name,
              cursor: Value(newest),
              pulledAt: pulledAt,
            ),
          );
    });
  }

  /// Where the last download stopped, or null when nothing was downloaded yet.
  Future<SyncCheckpoint?> readCheckpoint() => (_db.select(
    _db.syncCheckpoints,
  )..where((t) => t.name.equals(_name))).getSingleOrNull();

  Future<void> _delete(List<String> ids) async {
    for (final chunk in ids.slices(_chunkSize)) {
      await (_db.delete(_table)..where((_) => _id.isIn(chunk))).go();
      await (_db.delete(
        _db.syncVersions,
      )..where((t) => t.name.equals(_name) & t.id.isIn(chunk))).go();
    }
  }
}

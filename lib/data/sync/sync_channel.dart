import 'package:collection/collection.dart';
import 'package:drift/drift.dart' show Table;

import '../../domain/models/sync_record.dart';
import '../local/synced_table.dart';
import '../remote/remote_table.dart';
import '../remote/supabase_remote_datasource.dart';

/// Keeps one local table and its counterpart on the server in step.
class SyncChannel<T extends SyncRecord> {
  SyncChannel(this._local, this._table, this._remote);

  final SyncedTable<Table, dynamic, T> _local;
  final RemoteTable<T> _table;
  final RemoteDataSource _remote;

  /// Records the server refused, by id. They wait until they are changed or the
  /// user syncs by hand, so that they do not hold up the others.
  final Map<String, T> _rejected = {};

  static const int _batchSize = 200;

  /// Ids are sent in the address of a request, which must not get too long.
  static const int _maxIds = 100;

  /// The server's times come from its own clock and local ones from the phone.
  /// Changes closer together than this cannot be put in order.
  static const Duration _clockTolerance = Duration(minutes: 5);

  /// Changes are asked for from a little before the last one seen, since a write
  /// that was still running then may carry an earlier time.
  static const Duration _overlap = Duration(minutes: 2);

  /// The server forgets deletions after 90 days. A device away for longer has to
  /// compare everything to notice them.
  static const Duration _maxAbsence = Duration(days: 80);

  /// Names of the records the server refused.
  List<String> get rejectedLabels =>
      _rejected.values.map(_table.labelOf).toList();

  Future<int> countPending() async => (await _local.getUnsynced()).length;

  /// [checkActive] throws once the account this sync is for has gone.
  Future<void> push({
    required bool retryRejected,
    required void Function() checkActive,
  }) async {
    final unsynced = await _local.getUnsynced();
    final ids = {for (final record in unsynced) record.id};
    _rejected.removeWhere((id, _) => retryRejected || !ids.contains(id));
    final pending = [
      for (final record in unsynced)
        if (_rejected[record.id] != record) record,
    ];
    for (final batch in pending.slices(_batchSize)) {
      final current = [
        for (final part in batch.slices(_maxIds))
          ...await _withoutOutdated(part, checkActive),
      ];
      if (current.isNotEmpty) await _pushBatch(current, checkActive);
    }
  }

  /// The [records] that are still the latest change. The others were changed or
  /// deleted elsewhere after they were edited here offline, so this device takes
  /// over the server's state instead.
  Future<List<T>> _withoutOutdated(
    List<T> records,
    void Function() checkActive,
  ) async {
    checkActive();
    final ids = [for (final record in records) record.id];
    final remote = {
      for (final record in await _remote.fetchByIds(_table, ids))
        record.id: record,
    };
    checkActive();
    if (remote.isEmpty) return records;

    final versions = await _local.readVersions(ids);
    final cursor = (await _local.readCheckpoint())?.cursor;
    final outdated = [
      for (final local in records)
        if (remote[local.id] case final current?
            when _isOutdated(local, current, versions[local.id], cursor))
          (local: local, remote: current),
    ];
    if (outdated.isEmpty) return records;
    checkActive();
    await _local.discard(outdated);
    final discarded = {for (final (:local, remote: _) in outdated) local.id};
    return [
      for (final record in records)
        if (!discarded.contains(record.id)) record,
    ];
  }

  /// Whether [remote] was changed after [local]. When in doubt it was not:
  /// that way a record is kept rather than deleted.
  ///
  /// [version] is the state of the server that [local] was edited from.
  static bool _isOutdated(
    SyncRecord local,
    SyncRecord remote,
    DateTime? version,
    DateTime? cursor,
  ) {
    final sentAt = remote.updatedAt;
    // Nobody else changed it, whatever the clocks say. Without a version, all
    // that is known is how far this device has downloaded, in whole seconds.
    if (version != null
        ? sentAt.isAtSameMomentAs(version)
        : cursor != null &&
              !sentAt.isAfter(cursor.add(const Duration(seconds: 1)))) {
      return false;
    }
    // Another device may have been offline too when it deleted the record.
    final deletedAt = remote.deletedAt;
    final changedAt = deletedAt != null && deletedAt.isBefore(sentAt)
        ? deletedAt
        : sentAt;
    // It cannot have been edited before it came from the server.
    final editedAt = version != null && local.updatedAt.isBefore(version)
        ? version
        : local.updatedAt;
    return changedAt.isAfter(editedAt.add(_clockTolerance));
  }

  /// Sends [batch] in one request, halving it to find the records at fault when
  /// the server refuses it.
  Future<void> _pushBatch(List<T> batch, void Function() checkActive) async {
    // The next account must not receive the records of this one.
    checkActive();
    var versions = const <String, DateTime>{};
    try {
      versions = await _remote.upsert(_table, batch);
    } on RecordRejectedException {
      if (batch.length > 1) {
        final middle = batch.length ~/ 2;
        await _pushBatch(batch.sublist(0, middle), checkActive);
        await _pushBatch(batch.sublist(middle), checkActive);
        return;
      }
      checkActive();
      if (!await _pushDeletion(batch.single)) {
        _rejected[batch.single.id] = batch.single;
        return;
      }
    }
    for (final record in batch) {
      _rejected.remove(record.id);
    }
    await _local.confirmPushed(batch, versions);
  }

  /// Deleting must work even when the rest of the record is not acceptable.
  Future<bool> _pushDeletion(T record) async {
    if (record.deletedAt == null) {
      return false;
    }
    try {
      await _remote.markDeleted(_table, record);
      return true;
    } on RecordRejectedException {
      return false;
    }
  }

  Future<void> pull({
    required bool isFull,
    required DateTime now,
    required void Function() checkActive,
  }) async {
    final checkpoint = isFull ? null : await _local.readCheckpoint();
    final isRecent =
        checkpoint != null &&
        now.difference(checkpoint.pulledAt).abs() < _maxAbsence;
    final since = isRecent ? checkpoint.cursor?.subtract(_overlap) : null;
    final records = await _remote.fetch(_table, changedSince: since);
    checkActive();
    await _local.applyRemote(records, isComplete: since == null, pulledAt: now);
  }
}

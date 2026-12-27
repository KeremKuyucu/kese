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
      await _pushBatch(batch, checkActive);
    }
  }

  /// Sends [batch] in one request, halving it to find the records at fault when
  /// the server refuses it.
  Future<void> _pushBatch(List<T> batch, void Function() checkActive) async {
    // The next account must not receive the records of this one.
    checkActive();
    try {
      await _remote.upsert(_table, batch);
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
    await _local.confirmPushed(batch);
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

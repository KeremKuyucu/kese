import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/models/cpi_index.dart';
import '../../domain/models/sync_record.dart';
import 'keyset_pager.dart';
import 'remote_table.dart';

/// The server refused the content of a record. Sending it again cannot help,
/// unlike a missing connection.
class RecordRejectedException implements Exception {
  const RecordRejectedException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Remote contract matching the live PostgreSQL tables in Supabase.
abstract class RemoteDataSource {
  /// Records changed at or after [changedSince], including deleted ones, or
  /// every record that is not deleted when it is null.
  Future<List<T>> fetch<T extends SyncRecord>(
    RemoteTable<T> table, {
    DateTime? changedSince,
  });

  /// Writes all [records] or none of them.
  ///
  /// Throws [RecordRejectedException] when the server refuses one of them.
  Future<void> upsert<T extends SyncRecord>(
    RemoteTable<T> table,
    List<T> records,
  );

  /// Marks a record deleted without sending the rest of it.
  Future<void> markDeleted<T extends SyncRecord>(
    RemoteTable<T> table,
    T record,
  );

  /// Removes records that were marked deleted long ago.
  Future<void> purgeOldDeletions();

  Future<List<CpiIndex>> fetchCpiIndices();
}

/// Supabase PostgREST implementation sending only columns present in the live
/// PostgreSQL schema.
///
/// Rows are never filtered by user here: row level security returns only the
/// signed-in user's records, and `user_id` defaults to `auth.uid()` on insert.
class SupabaseRemoteDataSource implements RemoteDataSource {
  SupabaseRemoteDataSource(this._client);

  final SupabaseClient _client;

  static const int _pageSize = 1000;

  @override
  Future<List<T>> fetch<T extends SyncRecord>(
    RemoteTable<T> table, {
    DateTime? changedSince,
  }) async {
    final rows = await fetchAllPages(
      key: 'id',
      fetchPage: (after) async {
        final all = _client.from(table.name).select(table.columns);
        var query = changedSince == null
            ? all.isFilter('deleted_at', null)
            : all.gte('updated_at', changedSince.toUtc().toIso8601String());
        if (after != null) {
          query = query.gt('id', after);
        }
        return query.order('id', ascending: true).limit(_pageSize);
      },
    );
    return rows.map(table.fromJson).toList();
  }

  @override
  Future<void> upsert<T extends SyncRecord>(
    RemoteTable<T> table,
    List<T> records,
  ) => _write(
    () => _client.from(table.name).upsert(records.map(table.toJson).toList()),
  );

  @override
  Future<void> markDeleted<T extends SyncRecord>(
    RemoteTable<T> table,
    T record,
  ) => _write(
    () => _client
        .from(table.name)
        .update({'deleted_at': table.toJson(record)['deleted_at']})
        .eq('id', record.id),
  );

  Future<void> _write(Future<void> Function() request) async {
    try {
      await request();
    } on PostgrestException catch (error) {
      if (isRecordRejection(error)) {
        throw RecordRejectedException(error.message);
      }
      rethrow;
    } on JsonUnsupportedObjectError catch (error) {
      throw RecordRejectedException('$error');
    }
  }

  @override
  Future<void> purgeOldDeletions() async {
    await _client.rpc<void>('purge_deleted_finance_records');
  }

  @override
  Future<List<CpiIndex>> fetchCpiIndices() async {
    final rows = await fetchAllPages(
      key: 'period',
      fetchPage: (after) async {
        var query = _client.from('cpi_indices').select('period, index_value');
        if (after != null) {
          query = query.gt('period', after);
        }
        return query.order('period', ascending: true).limit(_pageSize);
      },
    );
    return rows.map(CpiIndex.fromJson).toList();
  }
}

/// Whether [error] is about the sent values: bad data (class 22), a broken
/// constraint (class 23) or a row that belongs to someone else.
bool isRecordRejection(PostgrestException error) {
  final code = error.code ?? '';
  return RegExp(r'^2[23][0-9A-Z]{3}$').hasMatch(code) ||
      (code == '42501' && error.message.contains('row-level security'));
}

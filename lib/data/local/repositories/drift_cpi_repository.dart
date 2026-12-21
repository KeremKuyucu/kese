import 'package:drift/drift.dart';

import '../../../domain/models/cpi_index.dart';
import '../../../domain/repositories/cpi_repository.dart';
import '../app_database.dart';

/// Offline-first Drift implementation of [CpiRepository].
class DriftCpiRepository implements CpiRepository {
  DriftCpiRepository({required this._db});

  final AppDatabase _db;

  CpiIndex _toDomain(CpiIndexEntry row) {
    return CpiIndex(period: row.period, indexValue: row.indexValue);
  }

  SimpleSelectStatement<$CpiIndexEntriesTable, CpiIndexEntry> _orderedQuery() {
    return _db.select(_db.cpiIndexEntries)
      ..orderBy([(t) => OrderingTerm.asc(t.period)]);
  }

  @override
  Stream<List<CpiIndex>> watchCpiIndices() {
    return _orderedQuery().watch().map(
      (rows) => List<CpiIndex>.unmodifiable(rows.map(_toDomain)),
    );
  }

  @override
  Future<List<CpiIndex>> getCpiIndices() async {
    final rows = await _orderedQuery().get();
    return List<CpiIndex>.unmodifiable(rows.map(_toDomain));
  }

  Future<void> replaceAllFromRemote(List<CpiIndex> remoteIndices) async {
    await _db.transaction(() async {
      await _db.delete(_db.cpiIndexEntries).go();
      await _db.batch((batch) {
        batch.insertAll(
          _db.cpiIndexEntries,
          [
            for (final item in remoteIndices)
              CpiIndexEntriesCompanion.insert(
                period: item.period,
                indexValue: item.indexValue,
              ),
          ],
          mode: InsertMode.insertOrReplace,
        );
      });
    });
  }

  @override
  void dispose() {
    // AppDatabase lifecycle is managed by Riverpod provider.
  }
}

import 'package:drift/drift.dart';

import '../../../domain/models/merchant_logo.dart';
import '../../../domain/repositories/merchant_logo_repository.dart';
import '../app_database.dart';

/// Drift (SQLite) implementation of [MerchantLogoRepository].
class DriftMerchantLogoRepository implements MerchantLogoRepository {
  DriftMerchantLogoRepository({required this._db});

  final AppDatabase _db;

  MerchantLogo _toDomain(MerchantLogoCacheEntry row) {
    return MerchantLogo(
      normalizedKey: row.normalizedKey,
      displayName: row.displayName,
      domain: row.domain,
      logoUrl: row.logoUrl,
      fallbackLogoUrl: row.fallbackLogoUrl,
      source: MerchantLogoSource.fromDbValue(row.source),
      notFound: row.notFound,
      updatedAt: row.updatedAt,
    );
  }

  MerchantLogoCacheEntriesCompanion _toCompanion(MerchantLogo logo) {
    return MerchantLogoCacheEntriesCompanion(
      normalizedKey: Value(logo.normalizedKey),
      displayName: Value(logo.displayName),
      domain: Value(logo.domain),
      logoUrl: Value(logo.logoUrl),
      fallbackLogoUrl: Value(logo.fallbackLogoUrl),
      source: Value(logo.source.dbValue),
      notFound: Value(logo.notFound),
      updatedAt: Value(logo.updatedAt),
    );
  }

  @override
  Future<MerchantLogo?> getByKey(String normalizedKey) async {
    final query = _db.select(_db.merchantLogoCacheEntries)
      ..where((t) => t.normalizedKey.equals(normalizedKey));
    final row = await query.getSingleOrNull();
    return row == null ? null : _toDomain(row);
  }

  @override
  Future<List<MerchantLogo>> searchCached(
    String foldedQuery, {
    int limit = 6,
  }) async {
    final pattern = '%${foldedQuery.trim().toLowerCase()}%';
    if (pattern == '%%') {
      return const [];
    }
    final query = _db.select(_db.merchantLogoCacheEntries)
      ..where(
        (t) =>
            t.notFound.equals(false) &
            t.domain.isNotNull() &
            (t.normalizedKey.like(pattern) |
                t.displayName.lower().like(pattern)),
      )
      ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)])
      ..limit(limit);
    final rows = await query.get();
    return [for (final row in rows) _toDomain(row)];
  }

  @override
  Future<void> upsert(MerchantLogo logo) async {
    await _db
        .into(_db.merchantLogoCacheEntries)
        .insertOnConflictUpdate(_toCompanion(logo));
  }

  @override
  Future<void> upsertAll(List<MerchantLogo> logos) async {
    if (logos.isEmpty) return;
    await _db.batch((batch) {
      for (final logo in logos) {
        batch.insert(
          _db.merchantLogoCacheEntries,
          _toCompanion(logo),
          mode: InsertMode.insertOrReplace,
        );
      }
    });
  }
}

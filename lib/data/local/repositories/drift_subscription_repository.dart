import 'package:drift/drift.dart';

import '../../../domain/models/subscription.dart';
import '../../../domain/repositories/subscription_repository.dart';
import '../app_database.dart';

/// Offline-first Drift implementation of [SubscriptionRepository].
class DriftSubscriptionRepository implements SubscriptionRepository {
  DriftSubscriptionRepository({
    required this._db,
    DateTime Function()? clock,
    this._onLocalMutation,
  }) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;
  final void Function()? _onLocalMutation;

  Subscription _toDomain(SubscriptionEntry row) {
    return Subscription(
      id: row.id,
      name: row.name,
      category: row.category,
      price: row.price,
      currency: row.currency,
      billingCycle: BillingCycle.fromDbValue(row.billingCycle),
      renewalDate: DateTime(
        row.renewalDate.year,
        row.renewalDate.month,
        row.renewalDate.day,
      ),
      status: SubscriptionStatus.fromDbValue(row.status),
      paymentMethod: row.paymentMethod,
      autoRenew: row.autoRenew,
      url: row.url,
      notes: row.notes,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      deletedAt: row.deletedAt,
      isSynced: row.isSynced,
    );
  }

  SubscriptionEntriesCompanion _toCompanion(Subscription sub) {
    return SubscriptionEntriesCompanion(
      id: Value(sub.id),
      name: Value(sub.name),
      category: Value(sub.category),
      price: Value(sub.price),
      currency: Value(sub.currency),
      billingCycle: Value(sub.billingCycle.dbValue),
      renewalDate: Value(
        DateTime(sub.renewalDate.year, sub.renewalDate.month, sub.renewalDate.day),
      ),
      status: Value(sub.status.dbValue),
      paymentMethod: Value(sub.paymentMethod),
      autoRenew: Value(sub.autoRenew),
      url: Value(sub.url),
      notes: Value(sub.notes),
      createdAt: Value(sub.createdAt),
      updatedAt: Value(sub.updatedAt),
      deletedAt: Value(sub.deletedAt),
      isSynced: Value(sub.isSynced),
    );
  }

  SimpleSelectStatement<$SubscriptionEntriesTable, SubscriptionEntry>
  _activeQuery() {
    return _db.select(_db.subscriptionEntries)
      ..where((t) => t.deletedAt.isNull())
      ..orderBy([(t) => OrderingTerm.asc(t.renewalDate)]);
  }

  @override
  Stream<List<Subscription>> watchSubscriptions() {
    return _activeQuery().watch().map(
      (rows) => List<Subscription>.unmodifiable(rows.map(_toDomain)),
    );
  }

  @override
  Future<List<Subscription>> getSubscriptions() async {
    final rows = await _activeQuery().get();
    return List<Subscription>.unmodifiable(rows.map(_toDomain));
  }

  @override
  Future<Subscription?> getSubscriptionById(String id) async {
    final query = _db.select(_db.subscriptionEntries)
      ..where((t) => t.id.equals(id) & t.deletedAt.isNull());
    final row = await query.getSingleOrNull();
    return row == null ? null : _toDomain(row);
  }

  @override
  Future<void> addSubscription(Subscription subscription) async {
    final record = subscription.copyWith(
      updatedAt: _clock(),
      clearDeletedAt: true,
      isSynced: false,
    );
    await _db
        .into(_db.subscriptionEntries)
        .insertOnConflictUpdate(_toCompanion(record));
    _onLocalMutation?.call();
  }

  @override
  Future<void> updateSubscription(Subscription subscription) async {
    final record = subscription.copyWith(updatedAt: _clock(), isSynced: false);
    await _db
        .into(_db.subscriptionEntries)
        .insertOnConflictUpdate(_toCompanion(record));
    _onLocalMutation?.call();
  }

  @override
  Future<void> markAsPaid(String id) async {
    final current = await getSubscriptionById(id);
    if (current == null) {
      return;
    }
    final updated = current.copyWith(
      renewalDate: current.nextRenewalDate(),
      updatedAt: _clock(),
      isSynced: false,
    );
    await _db
        .into(_db.subscriptionEntries)
        .insertOnConflictUpdate(_toCompanion(updated));
    _onLocalMutation?.call();
  }

  @override
  Future<void> reactivateSubscription(String id) async {
    final current = await getSubscriptionById(id);
    if (current == null) {
      return;
    }
    final now = _clock();
    final today = DateTime(now.year, now.month, now.day);
    var renewal = DateTime(
      current.renewalDate.year,
      current.renewalDate.month,
      current.renewalDate.day,
    );
    while (renewal.isBefore(today)) {
      renewal = current.nextRenewalDate(fromDate: renewal);
    }

    final updated = current.copyWith(
      status: SubscriptionStatus.active,
      renewalDate: renewal,
      autoRenew: true,
      updatedAt: now,
      isSynced: false,
    );
    await _db
        .into(_db.subscriptionEntries)
        .insertOnConflictUpdate(_toCompanion(updated));
    _onLocalMutation?.call();
  }

  @override
  Future<void> softDeleteSubscription(String id) async {
    final now = _clock();
    await (_db.update(
      _db.subscriptionEntries,
    )..where((t) => t.id.equals(id))).write(
      SubscriptionEntriesCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
        isSynced: const Value(false),
      ),
    );
    _onLocalMutation?.call();
  }

  Future<List<Subscription>> getUnsyncedSubscriptions() async {
    final rows = await (_db.select(
      _db.subscriptionEntries,
    )..where((t) => t.isSynced.equals(false))).get();
    return rows.map(_toDomain).toList();
  }

  Future<void> markSynced(String id) async {
    await (_db.update(
      _db.subscriptionEntries,
    )..where((t) => t.id.equals(id))).write(
      const SubscriptionEntriesCompanion(isSynced: Value(true)),
    );
  }

  Future<void> purgeDeleted(String id) async {
    await (_db.delete(
      _db.subscriptionEntries,
    )..where((t) => t.id.equals(id))).go();
  }

  /// Merges remote rows into SQLite without overwriting locally unsynced edits,
  /// and removes locally synced rows deleted on the server.
  Future<void> reconcileFromRemote(List<Subscription> remoteSubs) async {
    await _db.transaction(() async {
      final localRows = await _db.select(_db.subscriptionEntries).get();
      final unsyncedIds = {
        for (final row in localRows)
          if (!row.isSynced) row.id,
      };
      final remoteIds = {for (final item in remoteSubs) item.id};

      for (final remote in remoteSubs) {
        if (unsyncedIds.contains(remote.id)) {
          continue;
        }
        final synced = remote.copyWith(clearDeletedAt: true, isSynced: true);
        await _db
            .into(_db.subscriptionEntries)
            .insertOnConflictUpdate(_toCompanion(synced));
      }

      for (final local in localRows) {
        if (local.isSynced && !remoteIds.contains(local.id)) {
          await (_db.delete(
            _db.subscriptionEntries,
          )..where((t) => t.id.equals(local.id))).go();
        }
      }
    });
  }

  @override
  void dispose() {
    // AppDatabase lifecycle is managed by Riverpod provider.
  }
}

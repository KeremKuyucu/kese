import 'package:drift/drift.dart';

import '../../../domain/models/fund_price.dart';
import '../../../domain/repositories/fund_price_repository.dart';
import '../app_database.dart';
import '../calendar_day.dart';

/// Keeps the last known fund prices in the local database.
class DriftFundPriceRepository implements FundPriceRepository {
  DriftFundPriceRepository({required this._db});

  final AppDatabase _db;

  static Map<String, FundPrice> _toPrices(List<FundPriceEntry> rows) => {
    for (final row in rows)
      if ((row.price, row.priceDate) case (final price?, final date?))
        row.code: FundPrice(
          code: row.code,
          date: calendarDay(date),
          price: price,
        ),
  };

  @override
  Stream<Map<String, FundPrice>> watchPrices() =>
      _db.select(_db.fundPriceEntries).watch().map(_toPrices);

  @override
  Future<Map<String, FundPrice>> getPrices() async =>
      _toPrices(await _db.select(_db.fundPriceEntries).get());

  @override
  Future<Map<String, FundPriceCheck>> getChecks() async => {
    for (final row in await _db.select(_db.fundPriceEntries).get())
      row.code: (attemptedAt: row.attemptedAt, fetchedAt: row.fetchedAt),
  };

  @override
  Future<void> savePrice(FundPrice price, {required DateTime fetchedAt}) {
    return _db.transaction(() async {
      final known = (await getPrices())[price.code];
      final isOlder = known != null && price.date.isBefore(known.date);
      await _db
          .into(_db.fundPriceEntries)
          .insertOnConflictUpdate(
            FundPriceEntriesCompanion(
              code: Value(price.code),
              price: isOlder ? const Value.absent() : Value(price.price),
              priceDate: isOlder ? const Value.absent() : Value(price.date),
              fetchedAt: Value(fetchedAt),
              attemptedAt: Value(fetchedAt),
            ),
          );
    });
  }

  @override
  Future<void> noteFailure(String code, {required DateTime attemptedAt}) async {
    await _db
        .into(_db.fundPriceEntries)
        .insertOnConflictUpdate(
          FundPriceEntriesCompanion(
            code: Value(code),
            attemptedAt: Value(attemptedAt),
          ),
        );
  }

  @override
  void dispose() {
    // AppDatabase lifecycle is managed by Riverpod provider.
  }
}

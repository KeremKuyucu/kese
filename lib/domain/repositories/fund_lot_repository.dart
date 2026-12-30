import '../models/fund_lot.dart';

/// Abstract repository contract for fund purchases.
abstract class FundLotRepository {
  /// Emits all non-deleted purchases (oldest first) whenever records change.
  Stream<List<FundLot>> watchLots();

  Future<List<FundLot>> getLots();

  /// Inserts [lot], or restores/overwrites the record with the same id.
  Future<void> saveLot(FundLot lot);

  Future<void> softDeleteLot(String id);

  void dispose();
}

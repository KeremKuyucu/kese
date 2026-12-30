import '../models/fund_price.dart';

/// When a fund's price was asked for on this device.
typedef FundPriceCheck = ({DateTime attemptedAt, DateTime? fetchedAt});

/// The last known price of each fund, kept on this device.
abstract class FundPriceRepository {
  /// Emits the last known prices by fund code whenever one changes.
  Stream<Map<String, FundPrice>> watchPrices();

  Future<Map<String, FundPrice>> getPrices();

  Future<Map<String, FundPriceCheck>> getChecks();

  /// Stores [price] unless a newer one is known already.
  Future<void> savePrice(FundPrice price, {required DateTime fetchedAt});

  /// Notes that no price could be had. The last known one stays as it is.
  Future<void> noteFailure(String code, {required DateTime attemptedAt});

  void dispose();
}

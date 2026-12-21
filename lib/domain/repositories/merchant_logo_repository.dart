import '../models/merchant_logo.dart';

/// Local cache repository for resolved merchant logos.
abstract class MerchantLogoRepository {
  Future<MerchantLogo?> getByKey(String normalizedKey);

  Future<List<MerchantLogo>> searchCached(String foldedQuery, {int limit = 6});

  Future<void> upsert(MerchantLogo logo);

  Future<void> upsertAll(List<MerchantLogo> logos);
}

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/brand_logo_config.dart';
import '../../data/local/repositories/drift_merchant_logo_repository.dart';
import '../../data/providers/repository_providers.dart';
import '../../data/remote/brand_logo_remote_datasource.dart';
import '../../domain/models/merchant_logo.dart';
import '../../domain/repositories/merchant_logo_repository.dart';
import 'merchant_logo_service.dart';

/// Public Brandfetch Client ID (overridable in tests).
final brandfetchClientIdProvider = Provider<String>(
  (ref) => BrandLogoConfig.brandfetchClientId,
);

/// Controls whether network logo images are fetched via `CachedNetworkImage`.
/// Overridden to `false` in headless widget tests.
final brandLogoNetworkImagesEnabledProvider = Provider<bool>((ref) => true);

final merchantLogoRepositoryProvider = Provider<MerchantLogoRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  if (db == null) {
    throw StateError(
      'appDatabaseProvider overridden without merchantLogoRepositoryProvider',
    );
  }
  return DriftMerchantLogoRepository(db: db);
});

final brandLogoRemoteDataSourceProvider = Provider<BrandLogoRemoteDataSource>((
  ref,
) {
  final clientId = ref.watch(brandfetchClientIdProvider);
  return BrandfetchRemoteDataSource(clientId: clientId);
});

final merchantLogoServiceProvider = Provider<MerchantLogoService>((ref) {
  return MerchantLogoService(
    repository: ref.watch(merchantLogoRepositoryProvider),
    remote: ref.watch(brandLogoRemoteDataSourceProvider),
    clientId: ref.watch(brandfetchClientIdProvider),
    clock: () => ref.read(nowProvider),
  );
});

/// Immutable value key for [merchantLogoProvider].
@immutable
class MerchantLookupKey {
  const MerchantLookupKey({
    required this.description,
    this.merchantNameHint,
    this.domainHint,
  });

  final String description;
  final String? merchantNameHint;
  final String? domainHint;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is MerchantLookupKey &&
            other.description == description &&
            other.merchantNameHint == merchantNameHint &&
            other.domainHint == domainHint);
  }

  @override
  int get hashCode => Object.hash(description, merchantNameHint, domainHint);
}

final merchantLogoProvider = FutureProvider.autoDispose
    .family<MerchantLogo, MerchantLookupKey>((ref, key) {
      return ref
          .watch(merchantLogoServiceProvider)
          .resolve(
            key.description,
            aiMerchantName: key.merchantNameHint,
            aiDomainHint: key.domainHint,
          );
    });
